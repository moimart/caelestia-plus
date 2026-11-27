pragma Singleton

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Services
import qs.utils

// This computer as a device in Home Assistant: CPU load and temperature, GPU
// load, temperature and power, memory, and each disk's space, as sensors.
// It goes in through Home Assistant's Mobile App integration, as its
// companion apps do, so nothing needs installing there.
//
// In home-assistant.json's "device": { enabled, instance, name, interval }.
// The instance is the one chosen, else the first (the only one, usually).
// The device's webhook is kept in ~/.local/state/caelestia/ha-device/<instance>.json.
// Settings → Home Assistant.
Singleton {
    id: root

    readonly property var config: HomeAssistant.device
    readonly property bool enabled: !!config.enabled && instanceId !== ""
    // The chosen instance while it exists, else the default
    readonly property string instanceId: HomeAssistant.instances.some(i => i.id === config.instance) ? config.instance : HomeAssistant.defaultId
    readonly property var conn: HomeAssistant.connection(instanceId)
    readonly property bool online: enabled && !!conn?.connected
    readonly property string name: config.name || SysInfo.hostname || "Caelestia"
    readonly property int interval: Math.max(10, config.interval ?? 30)

    // Registered with the instance (this run of its bridge)
    property bool registered
    property string error
    property real lastSent
    property int sensorCount
    // Seen drawing power once: from then on it's a sensor (0 at idle is a value)
    property bool gpuHasPower

    // Turns a mount into an id: "/" is root, "/home" home
    function diskId(mount: string): string {
        return mount === "/" ? "root" : mount.replace(/^\/+/, "").replace(/[^A-Za-z0-9]+/g, "_").toLowerCase();
    }

    function round(v: real, digits: int): real {
        const f = Math.pow(10, digits);
        return Math.round(v * f) / f;
    }

    function gib(kib: real): real {
        return round(kib / 1048576, 1);
    }

    // What goes to Home Assistant now
    function sensors(): var {
        const out = [];
        const add = (id, name, state, unit, deviceClass, icon, attributes) => out.push({
                unique_id: id,
                name: name,
                state: state,
                unit: unit,
                device_class: deviceClass,
                icon: icon,
                attributes: attributes
            });

        add("cpu_load", Tr.tr("CPU load"), round(Cpu.percentage * 100, 1), "%", "", "mdi:cpu-64-bit", Cpu.name ? {
            model: Cpu.name
        } : null);
        if (HostSensors.cpuTemperature > 0)
            add("cpu_temperature", Tr.tr("CPU temperature"), round(HostSensors.cpuTemperature, 1), "°C", "temperature", "", null);

        if (Gpu.type !== GpuType.None) {
            const model = Gpu.name ? {
                model: Gpu.name
            } : null;
            add("gpu_load", Tr.tr("GPU load"), round(Gpu.percentage * 100, 1), "%", "", "mdi:expansion-card", model);
            if (Gpu.temperature > 0)
                add("gpu_temperature", Tr.tr("GPU temperature"), round(Gpu.temperature, 1), "°C", "temperature", "", null);
            if (gpuHasPower)
                add("gpu_power", Tr.tr("GPU power"), round(Gpu.power, 1), "W", "power", "", null);
        }

        if (Memory.total > 0) {
            add("memory_used", Tr.tr("Memory used"), round(Memory.percentage * 100, 1), "%", "", "mdi:memory", {
                used_gib: gib(Memory.used),
                total_gib: gib(Memory.total)
            });
            add("memory_free", Tr.tr("Memory free"), gib(Memory.total - Memory.used), "GiB", "data_size", "mdi:memory", null);
        }

        for (const d of Storage.disks) {
            if (!(d.total > 0))
                continue;
            const id = diskId(d.mount);
            const label = d.mount === "/" ? Tr.tr("Disk") : Tr.tr("Disk %1").arg(d.mount);
            add(`disk_${id}_used`, Tr.tr("%1 used").arg(label), round(d.perc * 100, 1), "%", "", "mdi:harddisk", {
                mount: d.mount,
                used_gib: gib(d.used),
                total_gib: gib(d.total)
            });
            add(`disk_${id}_free`, Tr.tr("%1 free").arg(label), gib(d.free), "GiB", "data_size", "mdi:harddisk", {
                mount: d.mount
            });
        }
        return out;
    }

    function register(): void {
        if (!online)
            return;
        conn.request("device", {
            state: `${Paths.state}/ha-device/${instanceId}.json`,
            name: name,
            version: "1",
            manufacturer: SysInfo.boardVendor,
            model: SysInfo.boardName || SysInfo.device
        }, msg => {
            registered = !!msg.ok;
            error = msg.ok ? "" : (msg.error ?? "");
            // After the readings have had a moment to start
            if (msg.ok)
                firstSend.restart();
        });
    }

    function send(): void {
        if (!online || !registered)
            return;
        const list = sensors();
        conn.request("sensors", {
            sensors: list
        }, msg => {
            if (msg.ok) {
                error = "";
                lastSent = Date.now();
                sensorCount = list.length;
            } else {
                error = msg.error ?? "";
                if (error === "no device yet")
                    registered = false;
            }
        });
    }

    // Each (re)connection is a new bridge, or a new instance: register again
    onOnlineChanged: {
        registered = false;
        if (online)
            register();
    }
    onInstanceIdChanged: {
        registered = false;
        Qt.callLater(register);
    }
    onNameChanged: if (registered)
        register()

    Connections {
        function onPowerChanged(): void {
            if (Gpu.power > 0)
                root.gpuHasPower = true;
        }

        target: Gpu
    }

    // The readings only update while something holds them
    ServiceRef {
        service: root.enabled ? Cpu : null
    }

    ServiceRef {
        service: root.enabled ? Gpu : null
    }

    ServiceRef {
        service: root.enabled ? Memory : null
    }

    ServiceRef {
        service: root.enabled ? Storage : null
    }

    Timer {
        running: root.online && root.registered
        repeat: true
        interval: root.interval * 1000
        onTriggered: root.send()
    }

    Timer {
        id: firstSend

        interval: 4000
        onTriggered: root.send()
    }

    // When registering failed (Home Assistant down, a refused token), again
    Timer {
        running: root.online && !root.registered && root.error !== ""
        repeat: true
        interval: 60000
        onTriggered: root.register()
    }
}
