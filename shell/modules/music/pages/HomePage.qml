pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.containers
import qs.services
import qs.modules.music

// What's playing, then rows to get back into things: recently played and
// added, playlists, favourite artists, and the server's recommendations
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

    contentHeight: column.implicitHeight + Tokens.padding.large * 2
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

        StyledText {
            Layout.leftMargin: Tokens.padding.small
            text: {
                const h = new Date().getHours();
                return h < 5 ? Tr.tr("Good night") : h < 12 ? Tr.tr("Good morning") : h < 18 ? Tr.tr("Good afternoon") : Tr.tr("Good evening");
            }
            font: Tokens.font.headline.large
        }

        Shelf {
            Layout.fillWidth: true
            title: Tr.tr("Recently played")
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
