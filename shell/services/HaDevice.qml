pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Services
import qs.utils

// This computer as a device in Home Assistant: CPU load and temperature, GPU
// load, temperature and power, memory and each disk's space as sensors, and
// its volume and brightness as sliders Home Assistant can set. It goes in
// through Home Assistant's MQTT integration (assets/ha-mqtt.py), so it needs
// the broker's login, usually the Mosquitto add-on's.
//
// Each screen can be a camera too, a screenshot every so often (off unless
// turned on).
//
// In home-assistant.json's "device": { enabled, instance, name, interval,
// mqtt: { host, port, tls, username }, screenshots: { enabled, interval } }. The instance is the one chosen, else
// the first (the only one, usually); the broker is on its host unless "host"
// says otherwise. The password is kept in ~/.config/caelestia/ha/<instance>.mqtt.
// Settings → Home Assistant.
Singleton {
    id: root

    readonly property var config: HomeAssistant.device
    readonly property var mqtt: config.mqtt ?? ({})
    readonly property bool enabled: !!config.enabled && instanceId !== ""
    // The chosen instance while it exists, else the default
    readonly property string instanceId: HomeAssistant.instances.some(i => i.id === config.instance) ? config.instance : HomeAssistant.defaultId
    readonly property var instance: HomeAssistant.instances.find(i => i.id === instanceId) ?? null
    // Home Assistant's own host, without scheme, port or path
    readonly property string instanceHost: (instance?.url ?? "").replace(/^\w+:\/\//, "").replace(/[:/].*$/, "")
    readonly property string host: mqtt.host || instanceHost
    readonly property string passwordFile: `${HomeAssistant.tokenDir}/${instanceId}.mqtt`
    readonly property string name: config.name || SysInfo.hostname || "Caelestia"
    readonly property int interval: Math.max(10, config.interval ?? 30)
    readonly property var screenshots: config.screenshots ?? ({})
    readonly property int screenshotInterval: Math.max(10, screenshots.interval ?? 60)
    // Every screen, as a camera: at most 1920 pixels wide
    readonly property var outputs: Quickshell.screens.map(s => ({
                key: `screen_${s.name.toLowerCase().replace(/[^a-z0-9]+/g, "_")}`,
                name: Tr.tr("Screen %1").arg(s.name),
                output: s.name,
                scale: Math.min(1, round(1920 / Math.max(1, s.width), 3))
            }))

    property bool online
    property string error
    property real lastSent
    property int sensorCount
    // Seen drawing power once: from then on it's a sensor (0 at idle is a value)
    property bool gpuHasPower

    // The monitors the brightness slider turns: those the shell is on that
    // can be set
    readonly property var brightnessMonitors: Brightness.monitors.filter(m => m.controllable && Screens.screens.includes(m.modelData))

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

    // The sensors' readings now
    function sensors(): var {
        const out = [];
        const add = (key, name, state, unit, deviceClass, icon, attributes) => out.push({
                key: key,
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

    // The audio outputs by name, made unique: [{ name, node }]
    function sinkOptions(): var {
        const out = [];
        for (const node of Audio.sinks) {
            const base = Audio.deviceName(node);
            let name = base, n = 2;
            while (out.some(o => o.name === name))
                name = `${base} (${n++})`;
            out.push({
                name: name,
                node: node
            });
        }
        return out;
    }

    // The sliders and the output list, and where they are now
    function controls(): var {
        const out = [];
        const sinks = sinkOptions();
        const current = sinks.find(o => o.node === Audio.sink);
        if (sinks.length > 0 && current)
            out.push({
                key: "audio_output",
                name: Tr.tr("Audio output"),
                value: current.name,
                options: sinks.map(o => o.name),
                icon: "mdi:speaker"
            });
        if (Audio.sink)
            out.push({
                key: "volume",
                name: Tr.tr("Volume"),
                value: Math.min(100, Math.round(Audio.volume * 100)),
                unit: "%",
                icon: Audio.muted ? "mdi:volume-off" : "mdi:volume-high"
            });
        if (Audio.sink)
            out.push({
                key: "mute",
                name: Tr.tr("Mute"),
                value: Audio.muted,
                switch: true,
                icon: Audio.muted ? "mdi:volume-off" : "mdi:volume-high"
            });
        if (brightnessMonitors.length > 0)
            out.push({
                key: "brightness",
                name: Tr.tr("Brightness"),
                value: Math.round(brightnessMonitors[0].brightness * 100),
                unit: "%",
                icon: "mdi:brightness-6"
            });
        return out;
    }

    function connect(): void {
        if (!enabled || !host) {
            online = false;
            return;
        }
        proc.send({
            op: "connect",
            host: host,
            port: mqtt.port || 0,
            tls: !!mqtt.tls,
            username: mqtt.username ?? "",
            passwordFile: passwordFile,
            device: {
                name: name,
                manufacturer: SysInfo.boardVendor,
                model: SysInfo.boardName || SysInfo.device,
                sw: `${SysInfo.osPrettyName} (${SysInfo.kernel})`
            }
        });
    }

    function sendScreens(): void {
        proc.send({
            op: "screens",
            enabled: !!screenshots.enabled,
            interval: screenshotInterval,
            outputs: outputs
        });
    }

    function setScreenshots(changes: var): void {
        HomeAssistant.setDevice({
            screenshots: Object.assign({}, screenshots, changes)
        });
    }

    function send(): void {
        if (!online)
            return;
        const list = sensors();
        proc.send({
            op: "update",
            sensors: list,
            controls: controls()
        });
        lastSent = Date.now();
        sensorCount = list.length;
    }

    function sendControls(): void {
        if (online)
            proc.send({
                op: "update",
                controls: controls()
            });
    }

    // Home Assistant moved a slider or picked an output
    function set(key: string, value: var): void {
        if (key === "audio_output") {
            const o = sinkOptions().find(o => o.name === value);
            if (o)
                Audio.setAudioSink(o.node);
            return;
        }
        if (key === "mute") {
            if (Audio.sink?.audio)
                Audio.sink.audio.muted = !!value;
            return;
        }
        const v = Math.max(0, Math.min(100, Number(value))) / 100;
        if (key === "volume")
            Audio.setVolume(v);
        else if (key === "brightness")
            for (const m of brightnessMonitors)
                m.setBrightness(v);
    }

    // The password, saved like the tokens; then connecting again with it
    function setPassword(password: string): void {
        HomeAssistant.writeToken(passwordFile, password);
        reconnect.restart();
    }

    function setMqtt(changes: var): void {
        HomeAssistant.setDevice({
            mqtt: Object.assign({}, mqtt, changes)
        });
    }

    onEnabledChanged: reconnect.restart()
    onInstanceIdChanged: reconnect.restart()
    onHostChanged: reconnect.restart()
    onNameChanged: reconnect.restart()
    onMqttChanged: reconnect.restart()
    onScreenshotsChanged: sendScreens()
    onOutputsChanged: sendScreens()

    Connections {
        function onPowerChanged(): void {
            if (Gpu.power > 0)
                root.gpuHasPower = true;
        }

        target: Gpu
    }

    // The sliders follow the computer at once, not every interval
    Connections {
        function onVolumeChanged(): void {
            controlsDebounce.restart();
        }

        function onMutedChanged(): void {
            controlsDebounce.restart();
        }

        function onSinkChanged(): void {
            controlsDebounce.restart();
        }

        function onSinksChanged(): void {
            controlsDebounce.restart();
        }

        target: Audio
        enabled: root.online
    }

    Instantiator {
        model: root.online ? root.brightnessMonitors : []

        Connections {
            required property var modelData

            function onBrightnessChanged(): void {
                controlsDebounce.restart();
            }

            target: modelData
        }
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

    Process {
        id: proc

        function send(obj: var): void {
            if (running)
                write(JSON.stringify(obj) + "\n");
        }

        running: root.enabled
        command: ["python3", "-I", `${Quickshell.shellDir}/assets/ha-mqtt.py`]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                let msg;
                try {
                    msg = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (msg.type === "status") {
                    root.online = msg.connected;
                    root.error = msg.error ?? "";
                    // After the readings have had a moment to start
                    if (msg.connected)
                        firstSend.restart();
                } else if (msg.type === "set") {
                    root.set(msg.key, msg.value);
                }
            }
        }
        stderr: SplitParser {
            onRead: line => console.warn("ha-mqtt:", line)
        }
        onStarted: {
            root.sendScreens();
            root.connect();
        }
        onExited: root.online = false
    }

    // Settings changes come in bursts (typing a host): once, after
    Timer {
        id: reconnect

        interval: 500
        onTriggered: root.connect()
    }

    Timer {
        running: root.online
        repeat: true
        interval: root.interval * 1000
        onTriggered: root.send()
    }

    Timer {
        id: firstSend

        interval: 4000
        onTriggered: root.send()
    }

    Timer {
        id: controlsDebounce

        interval: 300
        onTriggered: root.sendControls()
    }
}
