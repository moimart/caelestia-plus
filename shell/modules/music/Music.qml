pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// The music window's link to caelestia-musicd (extras/musicd): Music
// Assistant's players and queues as it knows them, its commands, and this
// computer as a speaker. The daemon runs on its own (a user service), so the
// music keeps playing with the window closed; if it isn't running, the window
// starts it.
Singleton {
    id: root

    readonly property string socketPath: `${Quickshell.env("XDG_RUNTIME_DIR")}/caelestia/music.sock`

    // { connected, authenticated, needsLogin, error?, server?: { url, name, version, schema } }
    property var status: ({})
    property bool linked
    // player_id -> Player, queue_id -> PlayerQueue
    property var players: ({})
    property var queues: ({})
    // This computer as a speaker: { enabled, name, state, playerId?, volume, muted, error? }
    property var speaker: ({})
    // The player the window controls (and MPRIS shows); "" to follow what's playing
    property string focus
    // The queue's items, for the player in view: [QueueItem]
    property var queueItems: []
    property bool loginPending
    property string loginError

    readonly property bool ready: linked && !!status.authenticated
    readonly property string serverUrl: status.server?.url ?? ""
    readonly property int schema: status.server?.schema ?? 0

    // Players to show: not the hidden ones (members of a group a provider made)
    readonly property var playerList: Object.values(players).filter(p => !p.hide_in_ui && p.enabled !== false).sort((a, b) => {
        const rank = p => p.player_id === speaker.playerId ? 0 : 1;
        return rank(a) - rank(b) || (a.name ?? "").localeCompare(b.name ?? "");
    })

    // The player in view: the chosen one, or this computer's while it plays,
    // or whichever is playing, or this computer
    readonly property var player: {
        const chosen = players[focus];
        if (chosen)
            return chosen;
        const own = players[speaker.playerId];
        if (own?.playback_state === "playing")
            return own;
        return playerList.find(p => p.playback_state === "playing") ?? own ?? playerList[0] ?? null;
    }
    readonly property string playerId: player?.player_id ?? ""
    readonly property var queue: {
        const id = player?.active_source && queues[player.active_source] ? player.active_source : playerId;
        return queues[id] ?? null;
    }
    readonly property string queueId: queue?.queue_id ?? playerId
    readonly property var current: queue?.current_item ?? null
    readonly property var currentMedia: current?.media_item ?? null
    readonly property bool playing: player?.playback_state === "playing"
    readonly property real duration: current?.duration ?? player?.current_media?.duration ?? 0
    // Where in the track it is, in seconds, moving on while it plays
    property real elapsed

    property int nextId: 1
    property var pending: ({})

    signal event(name: string, objectId: string, data: var)
    signal loggedIn

    function updateElapsed(): void {
        const src = queue ?? player?.current_media;
        if (!src) {
            elapsed = 0;
            return;
        }
        let e = src.elapsed_time ?? 0;
        if (playing && src.elapsed_time_last_updated)
            e += Math.max(0, Date.now() / 1000 - src.elapsed_time_last_updated);
        elapsed = duration > 0 ? Math.min(e, duration) : e;
    }

    // --- requests ---

    function send(msg: var): void {
        if (!socket.connected)
            return;
        socket.write(JSON.stringify(msg) + "\n");
        socket.flush();
    }

    // A Music Assistant command; done(result, error)
    function call(command: string, args: var, done: var): void {
        const id = nextId++;
        if (done)
            pending[id] = done;
        send({
            op: "ma",
            id: id,
            command: command,
            args: args ?? {}
        });
    }

    function op(name: string, extra: var, done: var): void {
        const id = nextId++;
        if (done)
            pending[id] = done;
        send(Object.assign({
            op: name,
            id: id
        }, extra ?? {}));
    }

    function playerCmd(cmd: string, extra: var): void {
        if (playerId)
            call(`players/cmd/${cmd}`, Object.assign({
                player_id: playerId
            }, extra ?? {}));
    }

    function queueCmd(cmd: string, extra: var): void {
        if (queueId)
            call(`player_queues/${cmd}`, Object.assign({
                queue_id: queueId
            }, extra ?? {}));
    }

    function playPause(): void {
        playerCmd("play_pause");
    }

    function next(): void {
        playerCmd("next");
    }

    function previous(): void {
        playerCmd("previous");
    }

    function seek(seconds: real): void {
        elapsed = seconds;
        playerCmd("seek", {
            position: Math.round(seconds)
        });
    }

    function setVolume(playerId: string, level: real): void {
        call("players/cmd/volume_set", {
            player_id: playerId,
            volume_level: Math.round(Math.max(0, Math.min(100, level)))
        });
    }

    function setMuted(playerId: string, muted: bool): void {
        call("players/cmd/volume_mute", {
            player_id: playerId,
            muted: muted
        });
    }

    function setShuffle(on: bool): void {
        queueCmd("shuffle", {
            shuffle_enabled: on
        });
    }

    function cycleRepeat(): void {
        const order = ["off", "all", "one"];
        const now = queue?.repeat_mode ?? "off";
        queueCmd("repeat", {
            repeat_mode: order[(order.indexOf(now) + 1) % order.length]
        });
    }

    // option: "play" | "replace" | "next" | "add"; radio: start a radio from it
    function play(media: var, option: string, radio: bool): void {
        if (!queueId || !media)
            return;
        const uris = Array.isArray(media) ? media.map(m => m.uri ?? m) : [media.uri ?? media];
        call("player_queues/play_media", {
            queue_id: queueId,
            media: uris,
            option: option || "play",
            radio_mode: !!radio
        });
    }

    function playQueueIndex(item: var): void {
        queueCmd("play_index", {
            index: item.queue_item_id
        });
    }

    function removeQueueItem(item: var): void {
        queueCmd("delete_item", {
            item_id_or_index: item.queue_item_id
        });
    }

    function moveQueueItem(item: var, shift: int): void {
        queueCmd("move_item", {
            queue_item_id: item.queue_item_id,
            pos_shift: shift
        });
    }

    function setFavorite(item: var, favorite: bool, done: var): void {
        if (favorite)
            call("music/favorites/add_item", {
                item: item.uri
            }, done);
        else
            call("music/favorites/remove_item", {
                media_type: item.media_type,
                library_item_id: item.item_id
            }, done);
    }

    // Moves what's playing here onto another player
    function transferTo(targetId: string): void {
        if (!queueId || targetId === queueId)
            return;
        call("player_queues/transfer", {
            source_queue_id: queueId,
            target_queue_id: targetId,
            auto_play: true
        });
        setFocus(targetId);
    }

    function setMembers(targetId: string, add: var, remove: var): void {
        call("players/cmd/set_members", {
            target_player: targetId,
            player_ids_to_add: add?.length ? add : null,
            player_ids_to_remove: remove?.length ? remove : null
        });
    }

    function setFocus(id: string): void {
        focus = id;
        op("focus", {
            player: id || null
        });
    }

    function login(): void {
        loginError = "";
        loginPending = true;
        op("login", {}, (result, error) => {
            if (error) {
                loginPending = false;
                loginError = error;
            } else {
                Qt.openUrlExternally(result.url);
            }
        });
    }

    function logout(): void {
        op("logout");
    }

    function setServer(url: string): void {
        op("server", {
            url: url
        });
    }

    function setSpeaker(changes: var): void {
        op("speaker", changes);
    }

    function refreshQueueItems(): void {
        const id = queueId;
        if (!id || !ready) {
            queueItems = [];
            return;
        }
        call("player_queues/items", {
            queue_id: id,
            limit: 500,
            offset: 0
        }, (result, error) => {
            if (!error && id === root.queueId)
                root.queueItems = result ?? [];
        });
    }

    // --- images ---

    // An item's picture: its own, or its album's
    function imageOf(item: var): var {
        if (!item)
            return null;
        if (item.image)
            return item.image;
        const imgs = item.metadata?.images ?? [];
        return imgs.find(i => i.type === "thumb") ?? imgs[0] ?? (item.album ? imageOf(item.album) : null) ?? (item.media_item ? imageOf(item.media_item) : null);
    }

    function imageUrl(item: var, size: int): string {
        const img = typeof item === "string" ? null : imageOf(item);
        if (!img)
            return typeof item === "string" ? item : "";
        const sizes = [80, 160, 256, 512, 1024];
        const s = sizes.find(v => v >= size) ?? 1024;
        if (img.proxy_id && serverUrl)
            return `${serverUrl}/imageproxy/${img.proxy_id}?size=${s}`;
        if (img.remotely_accessible || /^https?:/.test(img.path ?? ""))
            return img.path;
        if (serverUrl)
            return `${serverUrl}/imageproxy?path=${encodeURIComponent(encodeURIComponent(img.path))}&provider=${encodeURIComponent(img.provider)}&size=${s}`;
        return "";
    }

    function artists(item: var): string {
        const a = item?.artists ?? item?.media_item?.artists ?? [];
        if (a.length)
            return a.map(x => x.name).join(", ");
        return item?.artist ?? item?.owner ?? "";
    }

    function formatTime(seconds: real): string {
        if (!(seconds >= 0))
            return "0:00";
        seconds = Math.floor(seconds);
        const h = Math.floor(seconds / 3600);
        const m = Math.floor(seconds / 60) % 60;
        const s = String(seconds % 60).padStart(2, "0");
        return h ? `${h}:${String(m).padStart(2, "0")}:${s}` : `${m}:${s}`;
    }

    // --- the daemon's messages ---

    function handle(msg: var): void {
        linked = true;
        switch (msg.type) {
        case "snapshot":
            status = msg.status ?? {};
            players = index(msg.players, "player_id");
            queues = index(msg.queues, "queue_id");
            speaker = msg.speaker ?? {};
            focus = msg.focus ?? "";
            refreshQueueItems();
            break;
        case "status":
            {
                const was = !!status.authenticated;
                status = msg.status ?? {};
                if (status.authenticated && !was) {
                    loginPending = false;
                    loggedIn();
                }
                break;
            }
        case "speaker":
            speaker = msg.speaker ?? {};
            break;
        case "focus":
            focus = msg.focus ?? "";
            break;
        case "login":
            loginPending = false;
            loginError = msg.ok ? "" : (msg.error ?? "");
            break;
        case "result":
            {
                const done = pending[msg.id];
                if (done) {
                    delete pending[msg.id];
                    // What asked may be gone (a page closed meanwhile)
                    try {
                        done(msg.ok ? msg.result : null, msg.ok ? "" : (msg.error || "Error"));
                    } catch (e) {}
                }
                break;
            }
        case "event":
            onEvent(msg.event, msg.object_id, msg.data);
            break;
        }
    }

    function index(list: var, key: string): var {
        const out = {};
        for (const v of list ?? [])
            out[v[key]] = v;
        return out;
    }

    function onEvent(name: string, id: string, data: var): void {
        switch (name) {
        case "player_added":
        case "player_updated":
            {
                const next = Object.assign({}, players);
                next[id] = data;
                players = next;
                break;
            }
        case "player_removed":
            {
                const next = Object.assign({}, players);
                delete next[id];
                players = next;
                break;
            }
        case "queue_added":
        case "queue_updated":
        case "queue_items_updated":
            {
                const next = Object.assign({}, queues);
                next[id] = data;
                queues = next;
                if (id === queueId && name !== "queue_updated")
                    refreshQueueItems();
                break;
            }
        case "queue_time_updated":
            {
                const q = queues[id];
                if (q) {
                    const next = Object.assign({}, queues);
                    next[id] = Object.assign({}, q, {
                        elapsed_time: data,
                        elapsed_time_last_updated: Date.now() / 1000
                    });
                    queues = next;
                }
                break;
            }
        }
        event(name, id, data);
    }

    // The current item changing means the queue moved on: what's next changed
    onCurrentChanged: {
        if (queueItems.length && current && !queueItems.some(i => i.queue_item_id === current.queue_item_id))
            refreshQueueItems();
    }

    onQueueIdChanged: refreshQueueItems()
    onQueueChanged: updateElapsed()
    onPlayerChanged: updateElapsed()

    Socket {
        id: socket

        path: root.socketPath

        // connected stays true after a failed connect: linked waits for the first message
        onConnectedChanged: {
            if (!connected) {
                root.linked = false;
                root.status = {};
                root.players = {};
                root.queues = {};
            }
        }

        parser: SplitParser {
            onRead: line => {
                let msg;
                try {
                    msg = JSON.parse(line);
                } catch (e) {
                    return;
                }
                root.handle(msg);
            }
        }
    }

    // (Re)connect; start the daemon if nothing answers
    Timer {
        property int tries

        running: !root.linked
        repeat: true
        triggeredOnStart: true
        interval: 1000
        onTriggered: {
            socket.connected = false;
            socket.connected = true;
            tries++;
            if (tries === 2 || tries % 15 === 0)
                starter.running = true;
        }
    }

    Process {
        id: starter

        // The user service, or the daemon itself where there's none
        command: ["sh", "-c", "systemctl --user start caelestia-musicd.service 2>/dev/null || (command -v caelestia-musicd >/dev/null && setsid -f caelestia-musicd >/dev/null 2>&1)"]
    }

    Timer {
        running: root.playing
        repeat: true
        interval: 500
        onTriggered: root.updateElapsed()
    }
}
