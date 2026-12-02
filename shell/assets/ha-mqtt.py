#!/usr/bin/env python3
"""This computer as a device in Home Assistant, through its MQTT integration.

    ha-mqtt.py

A small MQTT 3.1.1 client (nothing to install) that publishes the device with
MQTT discovery: its sensors, and controls Home Assistant can set. Talks JSON
lines with the shell:

  in (stdin), one object per line:
    {"op": "connect", "host", "port", "tls", "username", "passwordFile", "node",
     "device": {"name", "manufacturer", "model", "sw"}}
                                            (re)connects with these
    {"op": "update", "sensors"?: [{key, name, state, unit?, device_class?,
                                   icon?, attributes?}],
                     "controls"?: [{key, name, value, min, max, step, unit?, icon?}
                                   or {key, name, value, options, icon?} for a list,
                                   or {key, name, value: bool, switch: true, icon?}]}
                                            the values now; a list left out
                                            stays as it was
    {"op": "screens", "enabled": bool, "interval": seconds,
     "outputs": [{key, name, output, scale}]}
                                            each screen as a camera, a grim
                                            screenshot (JPEG) every interval
  out (stdout):
    {"type": "status", "connected": bool, "error"?: str}
    {"type": "set", "key": str, "value": number, str (a list's option) or bool}
                                            Home Assistant set a control

Entities are named after the device, so "CPU load" on "cachyos" is
sensor.cachyos_cpu_load. They show unavailable while this isn't running.
It reconnects on its own, with a growing pause, and exits when stdin closes.
"""

import asyncio
import hashlib
import json
import os
import socket
import ssl
import struct
import sys

DISCOVERY = "homeassistant"

config: dict = {}
sensors: list = []
controls: list = []
screens: dict = {}
# What the broker has: the components and attributes published
published: dict = {}
writer = None
wake = None  # set when connect asks for a new connection
dirty = None  # set when there's something to publish
reshoot = None  # set when the screens' settings change


def emit(obj) -> None:
    sys.stdout.write(json.dumps(obj, separators=(",", ":")) + "\n")
    sys.stdout.flush()


def base() -> str:
    return f"caelestia/{config['node']}"


def node_id() -> str:
    """This machine's id for the broker, the same every time, without giving
    out the machine id itself."""
    try:
        with open("/etc/machine-id") as f:
            machine = f.read().strip()
    except OSError:
        machine = socket.gethostname()
    return "caelestia_" + hashlib.sha256(f"caelestia-plus:{machine}".encode()).hexdigest()[:12]


# MQTT packets


def varint(n: int) -> bytes:
    out = bytearray()
    while True:
        b, n = n % 128, n // 128
        out.append(b | (0x80 if n else 0))
        if not n:
            return bytes(out)


def string(s) -> bytes:
    b = s.encode() if isinstance(s, str) else s
    return struct.pack("!H", len(b)) + b


def packet(kind: int, body: bytes) -> bytes:
    return bytes([kind]) + varint(len(body)) + body


async def read_packet(reader) -> tuple:
    head = (await reader.readexactly(1))[0]
    length, mult = 0, 1
    while True:
        b = (await reader.readexactly(1))[0]
        length += (b & 0x7F) * mult
        mult *= 128
        if not b & 0x80:
            break
    return head, await reader.readexactly(length)


def publish(topic: str, payload, retain: bool = True) -> None:
    if writer is None:
        return
    if not isinstance(payload, (bytes, str)):
        payload = json.dumps(payload, separators=(",", ":"))
    if isinstance(payload, str):
        payload = payload.encode()
    writer.write(packet(0x30 | (1 if retain else 0), string(topic) + payload))


def subscribe(pid: int, *topics: str) -> None:
    writer.write(packet(0x82, struct.pack("!H", pid) + b"".join(string(t) + b"\x00" for t in topics)))


# Home Assistant discovery


def components() -> dict:
    node, b = config["node"], base()
    out = {}
    for s in sensors:
        c = {"p": "sensor", "name": s["name"], "unique_id": f"{node}_{s['key']}",
             "value_template": f"{{{{ value_json.{s['key']} }}}}", "state_class": "measurement"}
        for key, field in (("unit", "unit_of_measurement"), ("device_class", "device_class"), ("icon", "icon")):
            if s.get(key):
                c[field] = s[key]
        if s.get("attributes"):
            c["json_attributes_topic"] = f"{b}/attributes/{s['key']}"
        out[s["key"]] = c
    for k in controls:
        if k.get("switch"):
            c = {"p": "switch", "name": k["name"], "unique_id": f"{node}_{k['key']}",
                 "value_template": f"{{{{ 'ON' if value_json.{k['key']} else 'OFF' }}}}",
                 "command_topic": f"{b}/set/{k['key']}"}
            if k.get("icon"):
                c["icon"] = k["icon"]
            out[k["key"]] = c
            continue
        if "options" in k:
            c = {"p": "select", "name": k["name"], "unique_id": f"{node}_{k['key']}",
                 "value_template": f"{{{{ value_json.{k['key']} }}}}", "command_topic": f"{b}/set/{k['key']}",
                 "options": k["options"]}
            if k.get("icon"):
                c["icon"] = k["icon"]
            out[k["key"]] = c
            continue
        c = {"p": "number", "name": k["name"], "unique_id": f"{node}_{k['key']}",
             "value_template": f"{{{{ value_json.{k['key']} }}}}", "command_topic": f"{b}/set/{k['key']}",
             "min": k.get("min", 0), "max": k.get("max", 100), "step": k.get("step", 1), "mode": "slider"}
        for key, field in (("unit", "unit_of_measurement"), ("icon", "icon")):
            if k.get(key):
                c[field] = k[key]
        out[k["key"]] = c
    if screens.get("enabled"):
        for o in screens.get("outputs") or []:
            out[o["key"]] = {"p": "camera", "name": o["name"], "unique_id": f"{node}_{o['key']}",
                             "topic": f"{b}/screen/{o['key']}", "icon": "mdi:monitor-screenshot"}
    return out


def publish_discovery(force: bool) -> None:
    comps = components()
    if not force and comps == published.get("components"):
        return
    # Gone since last time: a component with only its platform removes it
    gone = {key: {"p": c["p"]} for key, c in (published.get("components") or {}).items() if key not in comps}
    d = config.get("device") or {}
    publish(f"{DISCOVERY}/device/{config['node']}/config", {
        "dev": {"ids": [config["node"]], "name": d.get("name") or "Caelestia",
                "mf": d.get("manufacturer") or "PC", "mdl": d.get("model") or "Linux",
                "sw": d.get("sw") or ""},
        "o": {"name": "Caelestia Plus", "url": "https://github.com/moimart/caelestia-plus"},
        "state_topic": f"{base()}/state",
        "availability_topic": f"{base()}/availability",
        "cmps": {**gone, **comps},
    })
    published["components"] = comps


def publish_state(force: bool) -> None:
    state = {s["key"]: s.get("state") for s in sensors}
    state.update({k["key"]: k.get("value") for k in controls})
    if force or state != published.get("state"):
        publish(f"{base()}/state", state)
        published["state"] = state
    attrs = published.setdefault("attributes", {})
    for s in sensors:
        a = s.get("attributes")
        if a and (force or attrs.get(s["key"]) != a):
            publish(f"{base()}/attributes/{s['key']}", a)
            attrs[s["key"]] = a


async def screenshot(o: dict) -> bytes:
    proc = await asyncio.create_subprocess_exec(
        "grim", "-o", o["output"], "-t", "jpeg", "-q", "80", "-s", str(o.get("scale") or 1), "-",
        stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.DEVNULL)
    data, _ = await proc.communicate()
    return data if proc.returncode == 0 else b""


async def shoot_forever(w) -> None:
    """Every screen, every interval, while they're on."""
    # Pictures a session before may have left: cleared unless shot again
    shot = {f"{base()}/screen/{o['key']}" for o in screens.get("outputs") or []}
    while True:
        reshoot.clear()
        topics = set()
        if screens.get("enabled"):
            for o in screens.get("outputs") or []:
                topic = f"{base()}/screen/{o['key']}"
                topics.add(topic)
                try:
                    data = await screenshot(o)
                except OSError:
                    data = b""  # no grim
                if data:
                    publish(topic, data)
                    shot.add(topic)
                    await w.drain()
        # Turned off, or a screen gone: its last picture leaves the broker
        for topic in shot - topics:
            publish(topic, b"")
            shot.discard(topic)
        await w.drain()
        try:
            await asyncio.wait_for(reshoot.wait(), max(10, screens.get("interval") or 60) if screens.get("enabled") else None)
        except asyncio.TimeoutError:
            pass


def publish_all(force: bool) -> None:
    if writer is None or not config:
        return
    publish_discovery(force)
    publish_state(force)


# Connection


async def session() -> None:
    """One connection, until it drops or connect asks for another."""
    global writer
    password = ""
    try:
        with open(os.path.expanduser(config.get("passwordFile") or "")) as f:
            password = f.read().strip()
    except OSError:
        pass  # none saved: a broker that takes anonymous clients
    tls = ssl.create_default_context() if config.get("tls") else None
    reader, w = await asyncio.wait_for(asyncio.open_connection(
        config["host"], int(config.get("port") or (8883 if tls else 1883)), ssl=tls), 10)
    try:
        flags = 0x02 | 0x04 | 0x20  # clean session, a will, retained
        payload = string(f"caelestia-{config['node']}") + string(f"{base()}/availability") + string("offline")
        if config.get("username"):
            flags |= 0x80
            payload += string(config["username"])
            if password:
                flags |= 0x40
                payload += string(password)
        w.write(packet(0x10, string("MQTT") + bytes([4, flags]) + struct.pack("!H", 60) + payload))
        await w.drain()
        head, body = await asyncio.wait_for(read_packet(reader), 10)
        if head >> 4 != 2 or len(body) < 2:
            raise ConnectionError("not an MQTT broker")
        if body[1]:
            raise PermissionError({1: "the broker refused MQTT 3.1.1", 2: "the broker refused the client id",
                                   3: "the broker is unavailable", 4: "the broker refused the username or password",
                                   5: "the broker refused the login"}.get(body[1], f"the broker refused ({body[1]})"))
        writer = w
        subscribe(1, f"{base()}/set/+", f"{DISCOVERY}/status")
        publish(f"{base()}/availability", "online")
        published.clear()
        publish_all(True)
        await w.drain()
        emit({"type": "status", "connected": True})

        async def pings():
            while True:
                await asyncio.sleep(30)
                w.write(b"\xc0\x00")
                await w.drain()

        async def flushes():
            while True:
                await dirty.wait()
                dirty.clear()
                publish_all(False)
                await w.drain()

        async def reads():
            while True:
                head, body = await asyncio.wait_for(read_packet(reader), 90)
                if head >> 4 != 3:
                    continue
                n = struct.unpack("!H", body[:2])[0]
                topic, rest = body[2:2 + n].decode(), body[2 + n:]
                if (head >> 1) & 3:
                    rest = rest[2:]  # a packet id, for QoS 1 and 2
                text = rest.decode(errors="replace").strip()
                if topic == f"{DISCOVERY}/status":
                    # Home Assistant restarted: everything again
                    if text == "online":
                        publish_all(True)
                        await w.drain()
                elif topic.startswith(f"{base()}/set/"):
                    key = topic.rsplit("/", 1)[1]
                    if any(k["key"] == key and k.get("switch") for k in controls):
                        emit({"type": "set", "key": key, "value": text.upper() == "ON"})
                    elif any(k["key"] == key and "options" in k for k in controls):
                        emit({"type": "set", "key": key, "value": text})
                    else:
                        try:
                            emit({"type": "set", "key": key, "value": float(text)})
                        except ValueError:
                            pass

        tasks = [asyncio.create_task(t) for t in (pings(), flushes(), reads(), shoot_forever(w), wake.wait())]
        done, rest = await asyncio.wait(tasks, return_when=asyncio.FIRST_COMPLETED)
        for t in rest:
            t.cancel()
        for t in done:
            if t.exception():
                raise t.exception()
        # Asked for a new connection: leave this one cleanly
        publish(f"{base()}/availability", "offline")
        w.write(b"\xe0\x00")
        await w.drain()
    finally:
        writer = None
        w.close()


async def connect_forever() -> None:
    pause = 1
    while True:
        if not config:
            await wake.wait()
        wake.clear()
        try:
            await session()
            pause = 1
            continue  # connect asked for this
        except PermissionError as e:
            emit({"type": "status", "connected": False, "error": str(e)})
            pause = 60
        except (OSError, asyncio.TimeoutError, asyncio.IncompleteReadError, ConnectionError) as e:
            emit({"type": "status", "connected": False, "error": f"can't reach the broker: {e}" if str(e) else "can't reach the broker"})
        except Exception as e:
            emit({"type": "status", "connected": False, "error": str(e) or type(e).__name__})
        try:
            await asyncio.wait_for(wake.wait(), pause)
        except asyncio.TimeoutError:
            pass
        pause = min(pause * 2, 60)


async def read_stdin() -> None:
    global sensors, controls
    loop = asyncio.get_running_loop()
    reader = asyncio.StreamReader()
    await loop.connect_read_pipe(lambda: asyncio.StreamReaderProtocol(reader), sys.stdin)
    while line := await reader.readline():
        try:
            cmd = json.loads(line)
        except json.JSONDecodeError:
            continue
        if cmd.get("op") == "connect":
            config.clear()
            config.update(cmd)
            if not config.get("node"):
                config["node"] = node_id()
            wake.set()
        elif cmd.get("op") == "update":
            if "sensors" in cmd:
                sensors = cmd["sensors"] or []
            if "controls" in cmd:
                controls = cmd["controls"] or []
            dirty.set()
        elif cmd.get("op") == "screens":
            screens.clear()
            screens.update(cmd)
            dirty.set()
            reshoot.set()
    # The shell went away: offline now, not when the broker notices
    if writer is not None:
        publish(f"{base()}/availability", "offline")
        writer.write(b"\xe0\x00")
        try:
            await asyncio.wait_for(writer.drain(), 2)
        except Exception:
            pass
    os._exit(0)


async def main() -> None:
    global wake, dirty, reshoot
    wake, dirty, reshoot = asyncio.Event(), asyncio.Event(), asyncio.Event()
    await asyncio.gather(read_stdin(), connect_forever())


if __name__ == "__main__":
    asyncio.run(main())
