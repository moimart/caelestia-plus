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
    // The server's providers (music sources, plugins): [ProviderInstance]
    property var providers: []
    // AI Radio (an optional plugin): its hosts by id, and the DJ on each queue
    property var djHosts: ({})
    property var djMap: ({})
    // When the sleep timer stops the player in view (seconds since the epoch), or 0
    property real sleepAt
    // Sounds to lay over the music (Music Assistant's sound effects)
    property var soundEffects: []
    readonly property bool aiAvailable: providers.some(p => p.domain === "ai_radio" && p.available !== false)
    readonly property var dj: djFor(queueId)
    // The stream as it reaches the player: { label: "HR" | codec, detail }, or null
    readonly property var quality: {
        const sd = current?.streamdetails;
        const fmt = sd?.audio_format;
        if (!fmt?.sample_rate)
            return null;
        const codec = String(fmt.content_type ?? "").toUpperCase();
        const q = sd.audio_processing?.input_fidelity?.quality ?? "";
        const hires = q && q !== "unknown" ? q === "hi_res" : (fmt.bit_depth ?? 16) > 16 || fmt.sample_rate > 48000;
        return {
            label: hires ? "HR" : codec || "?",
            hires: hires,
            detail: `${codec} · ${fmt.sample_rate / 1000} kHz · ${fmt.bit_depth}-bit`
        };
    }

    readonly property bool ready: linked && !!status.authenticated
    readonly property string serverUrl: status.server?.url ?? ""
    readonly property int schema: status.server?.schema ?? 0

    // This computer's player: the Sendspin one, or the player Music Assistant
    // shows in its place (one that plays through it)
    readonly property string ownPlayerId: {
        const id = speaker.playerId ?? "";
        if (!id)
            return "";
        const wrap = Object.values(players).find(p => !p.hide_in_ui && (p.output_protocols ?? []).some(o => o.output_protocol_id === id));
        return wrap?.player_id ?? id;
    }

    // Players to show: not the hidden ones (members of a group a provider made)
    readonly property var playerList: Object.values(players).filter(p => !p.hide_in_ui && p.enabled !== false).sort((a, b) => {
        const rank = p => p.player_id === ownPlayerId ? 0 : p.playback_state === "playing" ? 1 : p.available === false ? 3 : 2;
        return rank(a) - rank(b) || (a.display_name ?? a.name ?? "").replace(/^\W+/, "").localeCompare((b.display_name ?? b.name ?? "").replace(/^\W+/, ""));
    })

    // The player in view: the chosen one, or this computer's while it plays,
    // or whichever is playing, or this computer
    readonly property var player: {
        const chosen = players[focus];
        if (chosen)
            return chosen;
        const own = players[ownPlayerId];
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

    // A player's volume; a group's is its members' together
    function volumeOf(p: var): real {
        return isGroupVolume(p) ? p.group_volume : (p?.volume_level ?? 0);
    }

    function mutedOf(p: var): bool {
        return isGroupVolume(p) ? !!p.group_volume_muted : !!p?.volume_muted;
    }

    function isGroupVolume(p: var): bool {
        return (p?.volume_level === null || p?.volume_level === undefined) && p?.group_volume !== null && p?.group_volume !== undefined;
    }

    function setVolume(playerId: string, level: real): void {
        call(isGroupVolume(players[playerId]) ? "players/cmd/group_volume" : "players/cmd/volume_set", {
            player_id: playerId,
            volume_level: Math.round(Math.max(0, Math.min(100, level)))
        });
    }

    function setMuted(playerId: string, muted: bool): void {
        call(isGroupVolume(players[playerId]) ? "players/cmd/group_volume_mute" : "players/cmd/volume_mute", {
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

    // --- the queue's options ---

    function setAutoplay(on: bool): void {
        queueCmd("autoplay", {
            autoplay_enabled: on
        });
    }

    function setCrossfade(on: bool): void {
        queueCmd("crossfade", {
            crossfade_enabled: on
        });
    }

    // A sound effect's uri over the music, or "" for none
    function setOverlay(source: string): void {
        if (source)
            queueCmd("overlay", {
                enabled: true,
                source: source
            });
        else
            queueCmd("overlay", {
                enabled: false
            });
    }

    function stop(): void {
        queueCmd("stop");
    }

    function clearQueue(): void {
        queueCmd("clear");
    }

    function saveQueue(name: string): void {
        queueCmd("save_as_playlist", {
            name: name
        });
    }

    function announce(message: string): void {
        if (playerId && message)
            call("players/cmd/play_announcement", {
                player_id: playerId,
                message: message
            });
    }

    // Moves a queue item to play right after the current one
    function playNext(item: var, index: int, currentIndex: int): void {
        const shift = currentIndex + 1 - index;
        if (shift !== 0)
            moveQueueItem(item, shift);
    }

    function refreshSleep(): void {
        const id = playerId;
        if (!id || !ready) {
            sleepAt = 0;
            return;
        }
        call("players/sleep_timer/get", {
            player_id: id
        }, (r, error) => {
            if (id === root.playerId)
                root.sleepAt = !error && r > Date.now() / 1000 ? r : 0;
        });
    }

    // Minutes from now, or 0 to turn it off
    function setSleep(minutes: int): void {
        if (!playerId)
            return;
        const done = () => root.refreshSleep();
        if (minutes > 0) {
            sleepAt = Date.now() / 1000 + minutes * 60;
            call("players/sleep_timer/set", {
                player_id: playerId,
                seconds: minutes * 60
            }, done);
        } else {
            sleepAt = 0;
            call("players/sleep_timer/clear", {
                player_id: playerId
            }, done);
        }
    }

    function loadSoundEffects(): void {
        if (!soundEffects.length)
            call("music/sound_effects", {}, r => root.soundEffects = r ?? []);
    }

    // --- AI Radio ---

    function refreshProviders(): void {
        call("providers", {}, r => {
            root.providers = r ?? [];
            root.refreshAi();
        });
    }

    function refreshAi(): void {
        if (!aiAvailable) {
            djHosts = {};
            djMap = {};
            return;
        }
        call("ai_radio/hosts/list", {}, r => {
            const hosts = {};
            for (const h of r ?? [])
                hosts[h.id] = h;
            root.djHosts = hosts;
        });
        call("ai_radio/queue_dj/status", {}, r => root.djMap = r ?? {});
    }

    function djFor(id: string): var {
        const v = djMap[id ?? ""];
        const host = typeof v === "object" && v ? v.host_id : v;
        return host ? (djHosts[host] ?? null) : null;
    }

    // A host's id, or "" to turn the DJ off
    function setDj(hostId: string): void {
        if (queueId)
            call("ai_radio/queue_dj/set", {
                queue_id: queueId,
                host_id: hostId || null
            }, () => root.refreshAi());
    }

    function hostName(id: string): string {
        return djHosts[id]?.name ?? (id ? id.replace(/_/g, " ").replace(/\b\w/g, c => c.toUpperCase()) : "AI DJ");
    }

    // A queue item's DJ break: { name, host, text }, or null for music
    function djSegment(item: var): var {
        const extra = item?.extra_attributes ?? {};
        if (!("ai_radio_host_id" in extra) && item?.media_item?.provider !== "ai_radio")
            return null;
        return {
            name: item.media_item?.name ?? item.name ?? "",
            host: extra.ai_radio_host_id ?? "",
            text: extra.ai_radio_rendered_text ?? ""
        };
    }

    // The provider's name, for a provider instance id or domain
    function providerName(id: string): string {
        if (!id)
            return "";
        const p = providers.find(x => x.instance_id === id) ?? providers.find(x => x.domain === id);
        return p?.name ?? id.split("--")[0].replace(/_/g, " ").replace(/\b\w/g, c => c.toUpperCase());
    }

    function webApp(route: string): void {
        if (serverUrl)
            Qt.openUrlExternally(`${serverUrl}/#/${route ?? ""}`);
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
        case "providers_updated":
            refreshProviders();
            break;
        case "provider_event":
            if (id === "ai_radio" || data?.event === "queue_dj_updated" || data?.event === "hosts_updated")
                refreshAi();
            break;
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
    onPlayerIdChanged: refreshSleep()
    onReadyChanged: {
        if (ready) {
            refreshProviders();
            refreshSleep();
        }
    }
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
