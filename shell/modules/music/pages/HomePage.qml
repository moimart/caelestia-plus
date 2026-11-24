pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import M3Shapes
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.containers
import qs.components.controls
import qs.services
import qs.modules.music

// A greeting, what's playing, then rows to get back into things: recently
// played and added, playlists, favourite artists, and the server's
// recommendations
StyledFlickable {
    id: root

    property var recent: []
    property var added: []
    property var playlists: []
    property var artists: []
    property var recommendations: []

    function load(): void {
        if (!Music.ready)
            return;
        Music.call("music/recently_played_items", {
            limit: 24
        }, r => root.recent = r ?? []);
        Music.call("music/albums/library_items", {
            limit: 24,
            offset: 0,
            order_by: "timestamp_added_desc"
        }, r => root.added = r ?? []);
        Music.call("music/playlists/library_items", {
            limit: 24,
            offset: 0,
            order_by: "last_played_desc"
        }, r => root.playlists = r ?? []);
        Music.call("music/artists/library_items", {
            limit: 24,
            offset: 0,
            favorite: true,
            order_by: "random"
        }, r => root.artists = r ?? []);
        Music.call("music/recommendations", {}, (folders, error) => {
            if (error)
                return;
            root.recommendations = (folders ?? []).filter(f => f.items?.length).slice(0, 8);
            // Newer servers send the rows empty and their items on request
            for (const f of (folders ?? []).filter(f => !f.items?.length).slice(0, 6))
                Music.call("music/recommendations/items", {
                    provider: f.provider,
                    item_id: f.item_id
                }, (items, err) => {
                    if (!err && items?.length)
                        root.recommendations = [...root.recommendations, Object.assign({}, f, {
                                items: items
                            })];
                });
        });
    }

    contentHeight: column.implicitHeight + Tokens.padding.large * 2 + 96
    flickableDirection: Flickable.VerticalFlick

    Component.onCompleted: load()

    Connections {
        function onReadyChanged(): void {
            root.load();
        }

        target: Music
    }

    ColumnLayout {
        id: column

        x: Tokens.padding.large
        y: Tokens.padding.large
        width: root.width - Tokens.padding.large * 2
        spacing: Tokens.spacing.extraLarge

        ColumnLayout {
            Layout.topMargin: Tokens.padding.extraLarge
            Layout.leftMargin: Tokens.padding.small
            spacing: 0

            StyledText {
                text: {
                    const h = new Date().getHours();
                    return h < 5 ? Tr.tr("Good night") : h < 12 ? Tr.tr("Good morning") : h < 18 ? Tr.tr("Good afternoon") : Tr.tr("Good evening");
                }
                font.family: Tokens.font.headline.large.family
                font.pointSize: Tokens.font.headline.large.pointSize * 1.6
                font.weight: Font.Bold
            }

            StyledText {
                text: [(Music.status.server?.name ?? "").replace(/\s*\([0-9a-f]{8}-[^)]*\)$/, ""), Music.status.server?.version ? `v${Music.status.server.version}` : ""].filter(x => x).join(" · ")
                color: Colours.palette.m3onSurfaceVariant
                font.family: Tokens.font.title.small.family
                font.pointSize: Tokens.font.title.small.pointSize
                font.weight: Font.DemiBold
            }
        }

        // What's playing
        StyledRect {
            Layout.fillWidth: true
            visible: !!Music.current || !!Music.player?.current_media
            implicitHeight: 200
            radius: 56
            color: Colours.palette.m3primaryContainer

            StateLayer {
                radius: parent.radius
                color: Colours.palette.m3onPrimaryContainer
                onClicked: Nav.nowPlaying = true
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Tokens.padding.extraLarge
                anchors.rightMargin: Tokens.padding.extraLarge * 1.5
                spacing: Tokens.spacing.extraLarge

                Artwork {
                    implicitWidth: 160
                    implicitHeight: 160
                    item: Music.currentMedia ?? Music.current
                    size: 512
                    shape: MaterialShape.Cookie12Sided
                    spin: Music.playing
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    StyledText {
                        Layout.fillWidth: true
                        text: Tr.tr("NOW PLAYING · %1").arg(Music.player?.display_name ?? Music.player?.name ?? "").toUpperCase()
                        elide: Text.ElideRight
                        color: Colours.palette.m3onPrimaryContainer
                        font.family: Tokens.font.label.medium.family
                        font.pointSize: Tokens.font.label.medium.pointSize
                        font.weight: Font.Bold
                        font.letterSpacing: 1.5
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: Music.currentMedia?.name ?? Music.player?.current_media?.title ?? ""
                        elide: Text.ElideRight
                        color: Colours.palette.m3onPrimaryContainer
                        font.family: Tokens.font.headline.small.family
                        font.pointSize: Tokens.font.headline.small.pointSize
                        font.weight: Font.Bold
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: Music.artists(Music.currentMedia) || (Music.player?.current_media?.artist ?? "")
                        elide: Text.ElideRight
                        color: Qt.alpha(Colours.palette.m3onPrimaryContainer, 0.8)
                        font: Tokens.font.title.small
                    }

                    StyledSlider {
                        Layout.fillWidth: true
                        Layout.topMargin: Tokens.spacing.medium
                        implicitHeight: 16
                        wavy: Prefs.wavy && Music.playing
                        animateWave: Music.playing
                        fgColour: Colours.palette.m3onPrimaryContainer
                        bgColour: Qt.alpha(Colours.palette.m3onPrimaryContainer, 0.2)
                        from: 0
                        to: Math.max(1, Music.duration)
                        value: pressed ? value : Music.elapsed
                        enabled: Music.duration > 0
                        onMoved: Music.seek(value)
                    }
                }

                StyledRect {
                    Layout.leftMargin: Tokens.spacing.large
                    implicitWidth: 124
                    implicitHeight: 76
                    radius: Tokens.rounding.full
                    color: Colours.palette.m3primary

                    StateLayer {
                        radius: parent.radius
                        color: Colours.palette.m3onPrimary
                        onClicked: Music.playPause()
                    }

                    MaterialIcon {
                        anchors.centerIn: parent
                        text: Music.playing ? "pause" : "play_arrow"
                        fill: 1
                        color: Colours.palette.m3onPrimary
                        font: Tokens.font.icon.extraLarge
                    }
                }
            }
        }

        Shelf {
            Layout.fillWidth: true
            title: Tr.tr("Jump back in")
            items: root.recent
        }

        Shelf {
            Layout.fillWidth: true
            title: Tr.tr("Recently added")
            items: root.added
        }

        Shelf {
            Layout.fillWidth: true
            title: Tr.tr("Playlists")
            items: root.playlists
        }

        Shelf {
            Layout.fillWidth: true
            title: Tr.tr("Favourite artists")
            items: root.artists
        }

        Repeater {
            model: root.recommendations

            Shelf {
                required property var modelData

                Layout.fillWidth: true
                title: modelData.name ?? ""
                items: (modelData.items ?? []).filter(i => i.media_type !== "folder")
            }
        }

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: Tokens.padding.extraLarge
            visible: !root.recent.length && !root.added.length && !root.playlists.length
            text: Music.ready ? Tr.tr("Your library is empty: add music in Music Assistant") : ""
            color: Colours.palette.m3onSurfaceVariant
        }
    }
}
