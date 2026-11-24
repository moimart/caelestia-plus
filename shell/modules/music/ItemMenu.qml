pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.effects
import qs.services

// What can be done with an item: play it now, next or last, a radio from it,
// its heart, its album or artist, or into a playlist. Covers the window while
// open; a click anywhere else closes it.
Item {
    id: root

    property var item: null
    property point at
    // Picking a playlist to add the item to
    property bool choosing
    property var playlists: []
    readonly property var actions: {
        const it = item;
        if (!it)
            return [];
        const out = [];
        {
            out.push({
                icon: "play_arrow",
                text: Tr.tr("Play now"),
                run: () => Music.play(it, "play")
            });
            out.push({
                icon: "queue_play_next",
                text: Tr.tr("Play next"),
                run: () => Music.play(it, "next")
            });
            out.push({
                icon: "add_to_queue",
                text: Tr.tr("Add to queue"),
                run: () => Music.play(it, "add")
            });
        }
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
            out.push({
                icon: "playlist_add",
                text: Tr.tr("Add to playlist…"),
                keep: true,
                run: () => root.choosePlaylist()
            });
        return out;
    }

    function open(item: var, x: real, y: real): void {
        choosing = false;
        root.item = item;
        at = Qt.point(x, y);
    }

    function close(): void {
        item = null;
    }

    function choosePlaylist(): void {
        choosing = true;
        playlists = [];
        Music.call("music/playlists/library_items", {
            limit: 200,
            offset: 0,
            order_by: "name"
        }, (result, error) => {
            root.playlists = (result ?? []).filter(p => p.is_editable !== false);
        });
    }

    visible: item !== null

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
        implicitWidth: Math.max(240, list.implicitWidth + Tokens.padding.small * 2)
        implicitHeight: list.implicitHeight + Tokens.padding.small * 2
        radius: Tokens.rounding.large
        color: Colours.palette.m3surfaceContainer

        MouseArea {
            anchors.fill: parent
        }

        ColumnLayout {
            id: list

            anchors.fill: parent
            anchors.margins: Tokens.padding.small
            spacing: 0

            StyledText {
                Layout.fillWidth: true
                Layout.maximumWidth: 320
                Layout.margins: Tokens.padding.small
                text: root.choosing ? Tr.tr("Add to playlist") : (root.item?.name ?? "")
                elide: Text.ElideRight
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.label.large
            }

            Repeater {
                model: root.choosing ? root.playlists.map(p => ({
                            icon: "queue_music",
                            text: p.name,
                            run: () => Music.call("music/playlists/add_playlist_tracks", {
                                    db_playlist_id: p.item_id,
                                    uris: [root.item.uri]
                                })
                        })) : root.actions

                Item {
                    id: row

                    required property var modelData

                    Layout.fillWidth: true
                    implicitWidth: rowLayout.implicitWidth + Tokens.padding.medium * 2
                    implicitHeight: 44

                    StateLayer {
                        radius: Tokens.rounding.medium
                        color: Colours.palette.m3onSurface
                        onClicked: {
                            const keep = row.modelData.keep;
                            row.modelData.run();
                            if (!keep)
                                root.close();
                        }
                    }

                    RowLayout {
                        id: rowLayout

                        anchors.fill: parent
                        anchors.leftMargin: Tokens.padding.medium
                        anchors.rightMargin: Tokens.padding.medium
                        spacing: Tokens.spacing.medium

                        MaterialIcon {
                            text: row.modelData.icon
                            fill: row.modelData.fill ?? 0
                            color: Colours.palette.m3onSurfaceVariant
                        }

                        StyledText {
                            Layout.fillWidth: true
                            Layout.maximumWidth: 280
                            text: row.modelData.text
                            elide: Text.ElideRight
                        }
                    }
                }
            }

            StyledText {
                Layout.margins: Tokens.padding.medium
                visible: root.choosing && root.playlists.length === 0
                text: Tr.tr("No playlists you can add to")
                color: Colours.palette.m3onSurfaceVariant
            }
        }
    }
}
