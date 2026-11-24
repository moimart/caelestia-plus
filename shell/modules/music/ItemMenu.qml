pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.effects
import qs.services

// A menu over the window: what can be done with an item (play it now, next or
// last, a radio from it, its heart, its album or artist, into a playlist), or
// a list of actions handed over (Now Playing's ⋮, the sleep timer). Actions
// can open a list of their own. A click anywhere else closes it.
//
// An action: { icon?, text, run?, sub?: [action] | () => [action], checked?,
// keep?, disabled?, hint?, separator? }. sub: "playlist" with items: [track]
// is "Add to playlist…" for them.
Item {
    id: root

    property point at
    // The lists open, the first at the bottom: [{ title, actions }]
    property var levels: []
    readonly property var level: levels[levels.length - 1] ?? null

    function itemActions(it: var): var {
        const out = [
            {
                icon: "play_arrow",
                text: Tr.tr("Play now"),
                run: () => Music.play(it, "play")
            },
            {
                icon: "queue_play_next",
                text: Tr.tr("Play next"),
                run: () => Music.play(it, "next")
            },
            {
                icon: "add_to_queue",
                text: Tr.tr("Add to queue"),
                run: () => Music.play(it, "add")
            }
        ];
        if (["track", "artist", "album", "playlist"].includes(it.media_type))
            out.push({
                icon: "radio",
                text: Tr.tr("Start radio"),
                run: () => Music.play(it, "replace", true)
            });
        out.push({
            icon: "favorite",
            fill: it.favorite ? 1 : 0,
            text: it.favorite ? Tr.tr("Remove from favourites") : Tr.tr("Add to favourites"),
            run: () => Music.setFavorite(it, !it.favorite)
        });
        if (it.album?.uri && it.media_type === "track")
            out.push({
                icon: "album",
                text: Tr.tr("Go to album"),
                run: () => Nav.open(it.album)
            });
        const artist = it.artists?.[0];
        if (artist?.uri && it.media_type !== "artist")
            out.push({
                icon: "person",
                text: Tr.tr("Go to artist"),
                run: () => Nav.open(artist)
            });
        if (it.media_type === "track")
            out.push(playlistAction([it]));
        return out;
    }

    // "Add to playlist…": the playlists that take tracks, and a new one
    function playlistAction(items: var): var {
        const uris = items.map(i => i.uri);
        return {
            icon: "playlist_add",
            text: Tr.tr("Add to playlist…"),
            sub: () => {
                const list = [
                    {
                        icon: "add",
                        text: Tr.tr("New playlist…"),
                        run: () => Nav.ask(Tr.tr("New playlist"), Tr.tr("Name"), Tr.tr("Create"), "", name => Music.call("music/playlists/create_playlist", {
                                    name: name
                                }, p => {
                                    if (p)
                                        Music.call("music/playlists/add_playlist_tracks", {
                                            db_playlist_id: p.item_id,
                                            uris: uris
                                        });
                                }))
                    }
                ];
                Music.call("music/playlists/library_items", {
                    limit: 200,
                    offset: 0,
                    order_by: "name"
                }, r => {
                    if (root.level?.pending)
                        root.replaceTop(list.concat((r ?? []).filter(p => p.is_editable !== false).map(p => ({
                                    icon: "queue_music",
                                    text: p.name,
                                    run: () => Music.call("music/playlists/add_playlist_tracks", {
                                            db_playlist_id: p.item_id,
                                            uris: uris
                                        })
                                }))));
                });
                return {
                    pending: true,
                    actions: list
                };
            }
        };
    }

    function open(item: var, x: real, y: real): void {
        openActions(item?.name ?? "", itemActions(item), x, y);
    }

    function openActions(title: string, actions: var, x: real, y: real): void {
        at = Qt.point(x, y);
        levels = [
            {
                title: title,
                actions: actions
            }
        ];
    }

    function enter(action: var): void {
        if (action.sub === "playlist")
            action = playlistAction(action.items);
        let sub = typeof action.sub === "function" ? action.sub() : action.sub;
        if (Array.isArray(sub))
            sub = {
                actions: sub
            };
        levels = [...levels, Object.assign({
                title: action.text.replace(/…$/, "")
            }, sub)];
    }

    function replaceTop(actions: var): void {
        const top = Object.assign({}, level, {
            actions: actions,
            pending: false
        });
        levels = [...levels.slice(0, -1), top];
    }

    function close(): void {
        levels = [];
    }

    visible: level !== null

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: root.close()
        onWheel: root.close()
    }

    Elevation {
        anchors.fill: card
        radius: card.radius
        level: 2
    }

    StyledRect {
        id: card

        x: Math.max(Tokens.padding.small, Math.min(root.width - width - Tokens.padding.small, root.at.x))
        y: root.at.y + height + Tokens.padding.small > root.height ? Math.max(Tokens.padding.small, root.at.y - height) : root.at.y
        implicitWidth: Math.max(260, list.implicitWidth + Tokens.padding.small * 2)
        implicitHeight: Math.min(root.height - Tokens.padding.small * 2, list.implicitHeight + Tokens.padding.small * 2)
        radius: Tokens.rounding.large
        color: Colours.palette.m3surfaceContainer
        clip: true

        MouseArea {
            anchors.fill: parent
        }

        Flickable {
            anchors.fill: parent
            anchors.margins: Tokens.padding.small
            contentHeight: list.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: list

                width: parent.width
                spacing: 0

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    MaterialIcon {
                        Layout.leftMargin: Tokens.padding.small
                        visible: root.levels.length > 1
                        text: "arrow_back"
                        color: Colours.palette.m3onSurfaceVariant

                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -Tokens.padding.small
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.levels = root.levels.slice(0, -1)
                        }
                    }

                    StyledText {
                        Layout.fillWidth: true
                        Layout.maximumWidth: 320
                        Layout.margins: Tokens.padding.small
                        visible: text !== ""
                        text: root.level?.title ?? ""
                        elide: Text.ElideRight
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.label.large
                    }
                }

                Repeater {
                    model: root.level?.actions ?? []

                    Item {
                        id: row

                        required property var modelData
                        readonly property bool header: !modelData.run && !modelData.sub

                        Layout.fillWidth: true
                        implicitWidth: rowLayout.implicitWidth + Tokens.padding.medium * 2
                        implicitHeight: modelData.separator ? 9 : 44
                        opacity: modelData.disabled ? 0.5 : 1

                        StyledRect {
                            anchors.centerIn: parent
                            visible: !!row.modelData.separator
                            width: parent.width - Tokens.padding.medium * 2
                            height: 1
                            color: Colours.palette.m3outlineVariant
                        }

                        StateLayer {
                            visible: !row.header && !row.modelData.disabled && !row.modelData.separator
                            radius: Tokens.rounding.medium
                            color: Colours.palette.m3onSurface
                            onClicked: {
                                const a = row.modelData;
                                if (a.sub) {
                                    root.enter(a);
                                    return;
                                }
                                a.run();
                                if (!a.keep)
                                    root.close();
                            }
                        }

                        RowLayout {
                            id: rowLayout

                            anchors.fill: parent
                            anchors.leftMargin: Tokens.padding.medium
                            anchors.rightMargin: Tokens.padding.medium
                            visible: !row.modelData.separator
                            spacing: Tokens.spacing.medium

                            MaterialIcon {
                                visible: !!row.modelData.icon || row.modelData.checked !== undefined
                                text: row.modelData.checked ? "check" : (row.modelData.icon ?? "")
                                fill: row.modelData.fill ?? (row.modelData.checked ? 1 : 0)
                                color: row.modelData.checked ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                StyledText {
                                    Layout.fillWidth: true
                                    Layout.maximumWidth: 300
                                    text: row.modelData.text ?? ""
                                    elide: Text.ElideRight
                                    color: row.modelData.checked ? Colours.palette.m3primary : row.header ? Colours.palette.m3onSurfaceVariant : Colours.palette.m3onSurface
                                }

                                StyledText {
                                    Layout.fillWidth: true
                                    Layout.maximumWidth: 300
                                    visible: !!row.modelData.hint
                                    text: row.modelData.hint ?? ""
                                    elide: Text.ElideRight
                                    color: Colours.palette.m3onSurfaceVariant
                                    font: Tokens.font.body.small
                                }
                            }

                            MaterialIcon {
                                visible: !!row.modelData.sub
                                text: "chevron_right"
                                color: Colours.palette.m3onSurfaceVariant
                            }
                        }
                    }
                }

                StyledText {
                    Layout.margins: Tokens.padding.medium
                    visible: (root.level?.actions ?? []).length === 0
                    text: root.level?.pending ? Tr.tr("Loading…") : Tr.tr("Nothing here")
                    color: Colours.palette.m3onSurfaceVariant
                }
            }
        }
    }
}
