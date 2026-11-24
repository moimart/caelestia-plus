pragma Singleton

import QtQuick
import Quickshell
import Caelestia.I18n

// The lists behind Now Playing's menus, the way Music Assistant's own web app
// has them: the ⋮ menu, the sleep timer and the AI DJ
Singleton {
    id: root

    readonly property var sleepMinutes: [15, 30, 45, 60, 90, 120]

    function minutesLeft(): int {
        return Music.sleepAt ? Math.max(1, Math.round((Music.sleepAt - Date.now() / 1000) / 60)) : 0;
    }

    function sleep(): var {
        const out = [];
        if (Music.sleepAt) {
            out.push({
                text: Tr.tr("Stops in %1 min").arg(minutesLeft())
            });
            out.push({
                icon: "timer_off",
                text: Tr.tr("Turn off"),
                run: () => Music.setSleep(0)
            });
            out.push({
                separator: true
            });
        }
        for (const m of sleepMinutes)
            out.push({
                icon: "bedtime",
                text: m < 60 ? Tr.tr("%1 minutes").arg(m) : m === 60 ? Tr.tr("1 hour") : Tr.tr("%1 hours").arg(m / 60),
                run: () => Music.setSleep(m)
            });
        return out;
    }

    function dj(): var {
        const cur = Music.dj;
        const out = Object.values(Music.djHosts).map(h => ({
                    icon: "auto_awesome",
                    text: h.name,
                    hint: (h.instructions ?? "").replace(/\s+/g, " ").slice(0, 70),
                    checked: cur?.id === h.id,
                    run: () => Music.setDj(h.id)
                }));
        if (cur)
            out.push({
                separator: true
            }, {
                icon: "edit",
                text: Tr.tr("Edit %1 in the web app").arg(cur.name),
                run: () => Music.webApp("ai-radio")
            }, {
                icon: "close",
                text: Tr.tr("Turn DJ off"),
                run: () => Music.setDj("")
            });
        return out;
    }

    function overlay(): var {
        Music.loadSoundEffects();
        const q = Music.queue;
        const on = q?.overlay_enabled ? (q.overlay_source ?? "") : "";
        return [
            {
                text: Tr.tr("Off"),
                checked: !on,
                run: () => Music.setOverlay("")
            }
        ].concat(Music.soundEffects.map(fx => ({
                    text: fx.name ?? "?",
                    checked: on === fx.uri,
                    run: () => Music.setOverlay(fx.uri)
                })));
    }

    function more(): var {
        const out = [
            {
                icon: "stop",
                text: Tr.tr("Stop playback"),
                run: () => Music.stop()
            }
        ];
        if (Music.schema >= 35)
            out.push({
                icon: "graphic_eq",
                text: Tr.tr("Audio overlay…"),
                sub: () => root.overlay()
            });
        out.push({
            icon: "campaign",
            text: Tr.tr("Play announcement…"),
            run: () => Nav.ask(Tr.tr("Play announcement"), Tr.tr("Dinner is ready!"), Tr.tr("Announce"), "", t => Music.announce(t))
        }, {
            icon: "move_down",
            text: Tr.tr("Transfer queue…"),
            sub: () => Music.playerList.filter(p => p.player_id !== Music.playerId && p.available !== false && !p.synced_to).map(p => ({
                            icon: p.player_id === Music.ownPlayerId ? "computer" : "speaker",
                            text: p.display_name ?? p.name,
                            run: () => Music.transferTo(p.player_id)
                        }))
        });
        if (Music.currentMedia?.media_type === "track")
            out.push({
                icon: "playlist_add",
                text: Tr.tr("Add to playlist…"),
                sub: "playlist",
                items: [Music.currentMedia]
            });
        out.push({
            icon: "clear_all",
            text: Tr.tr("Clear queue"),
            run: () => Music.clearQueue()
        }, {
            icon: "playlist_add_check",
            text: Tr.tr("Save queue as playlist…"),
            run: () => Nav.ask(Tr.tr("Save queue as playlist"), Tr.tr("Name"), Tr.tr("Save"), Tr.tr("Queue %1").arg(new Date().toLocaleDateString(Qt.locale(), "MMM d")), n => Music.saveQueue(n))
        });
        if (Music.aiAvailable)
            out.push({
                icon: "auto_awesome",
                text: Tr.tr("AI Radio DJ…"),
                sub: () => root.dj()
            });
        out.push({
            icon: "settings",
            text: Tr.tr("Settings…"),
            sub: [
                {
                    icon: "speaker",
                    text: Tr.tr("Player settings in the web app"),
                    run: () => Music.webApp(`settings/editplayer/${Music.playerId}`)
                },
                {
                    icon: "equalizer",
                    text: Tr.tr("Player DSP in the web app"),
                    run: () => Music.webApp(`settings/editplayer/${Music.playerId}/dsp`)
                },
                {
                    icon: "tune",
                    text: Tr.tr("Music settings"),
                    run: () => Nav.go("settings")
                }
            ]
        }, {
            separator: true
        }, {
            icon: "waves",
            text: Tr.tr("Wavy progress bar"),
            checked: Prefs.wavy,
            run: () => Prefs.set("wavy", !Prefs.wavy)
        });
        return out;
    }
}
