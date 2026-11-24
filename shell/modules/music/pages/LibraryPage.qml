pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.music

// The library, a kind at a time: tiles for albums, artists, playlists and
// stations, a list for tracks. Each kind keeps its own search, favourites
// switch and order while the window is open.
Item {
    id: root

    readonly property var kinds: [
        {
            key: "albums",
            label: Tr.tr("Albums"),
            icon: "album"
        },
        {
            key: "artists",
            label: Tr.tr("Artists"),
            icon: "person"
        },
        {
            key: "tracks",
            label: Tr.tr("Tracks"),
            icon: "music_note"
        },
        {
            key: "playlists",
            label: Tr.tr("Playlists"),
            icon: "queue_music"
        },
        {
            key: "radios",
            label: Tr.tr("Radio"),
            icon: "radio"
        },
        {
            key: "podcasts",
            label: Tr.tr("Podcasts"),
            icon: "podcasts"
        }
    ]
    readonly property var orders: [
        {
            key: "sort_name",
            label: Tr.tr("Name")
        },
        {
            key: "timestamp_added_desc",
            label: Tr.tr("Recently added")
        },
        {
            key: "last_played_desc",
            label: Tr.tr("Recently played")
        },
        {
            key: "play_count_desc",
            label: Tr.tr("Most played")
        },
        {
            key: "year_desc",
            label: Tr.tr("Year")
        },
        {
            key: "random",
            label: Tr.tr("Shuffled")
        }
    ]

    property string kind: "albums"
    // kind -> { search, favorite, order }
    property var prefs: ({})
    readonly property var pref: prefs[kind] ?? {
        search: "",
        favorite: false,
        order: "sort_name"
    }
    property var items: []
    property bool loading
    property bool exhausted
    property int generation

    function setPref(key: string, value: var): void {
        const next = Object.assign({}, prefs);
        next[kind] = Object.assign({}, pref);
        next[kind][key] = value;
        prefs = next;
        reload();
    }

    function reload(): void {
        generation++;
        items = [];
        exhausted = false;
        loading = false;
        more();
    }

    // The next page
    function more(): void {
        if (loading || exhausted || !Music.ready)
            return;
        loading = true;
        const gen = generation;
        const page = 60;
        const args = {
            limit: page,
            offset: items.length,
            order_by: pref.order === "year_desc" && kind !== "albums" ? "sort_name" : pref.order,
            search: pref.search || null,
            favorite: pref.favorite ? true : null
        };
        Music.call(`music/${kind}/library_items`, args, (result, error) => {
            if (gen !== root.generation)
                return;
            root.loading = false;
            const got = result ?? [];
            root.items = [...root.items, ...got];
            root.exhausted = !!error || got.length < page;
        });
    }

    onKindChanged: reload()
    Component.onCompleted: reload()

    Connections {
        function onReadyChanged(): void {
            root.reload();
        }

        target: Music
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium

        // The kinds
        Flow {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            Repeater {
                model: root.kinds

                IconTextButton {
                    required property var modelData

                    type: root.kind === modelData.key ? IconTextButton.Filled : IconTextButton.Tonal
                    icon: modelData.icon
                    text: modelData.label
                    padding: Tokens.padding.small
                    horizontalPadding: Tokens.padding.medium
                    onClicked: root.kind = modelData.key
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.medium

            SearchBar {
                id: search

                Layout.fillWidth: true
                Layout.maximumWidth: 480
                placeholderText: Tr.tr("Filter %1").arg((root.kinds.find(k => k.key === root.kind)?.label ?? "").toLowerCase())
                text: root.pref.search
                onTextChanged: searchDelay.restart()

                Timer {
                    id: searchDelay

                    interval: 300
                    onTriggered: {
                        if (search.text !== root.pref.search)
                            root.setPref("search", search.text);
                    }
                }
            }

            Item {
                Layout.fillWidth: true
            }

            IconTextButton {
                type: root.pref.favorite ? IconTextButton.Filled : IconTextButton.Tonal
                icon: "favorite"
                text: Tr.tr("Favourites")
                padding: Tokens.padding.small
                horizontalPadding: Tokens.padding.medium
                onClicked: root.setPref("favorite", !root.pref.favorite)
            }

            IconTextButton {
                id: orderButton

                type: IconTextButton.Tonal
                icon: "sort"
                text: root.orders.find(o => o.key === root.pref.order)?.label ?? ""
                padding: Tokens.padding.small
                horizontalPadding: Tokens.padding.medium
                onClicked: orderMenu.visible = !orderMenu.visible
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            GridView {
                id: grid

                readonly property int columns: Math.max(2, Math.floor(width / 196))

                anchors.fill: parent
                visible: root.kind !== "tracks"
                clip: true
                cellWidth: width / columns
                cellHeight: cellWidth - Tokens.spacing.large + 72
                model: root.kind !== "tracks" ? root.items : []
                boundsBehavior: Flickable.StopAtBounds
                onAtYEndChanged: {
                    if (atYEnd)
                        root.more();
                }

                delegate: Item {
                    id: cell

                    required property var modelData

                    width: grid.cellWidth
                    height: grid.cellHeight

                    MediaCard {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: Tokens.padding.small
                        item: cell.modelData
                        size: grid.cellWidth - Tokens.spacing.large
                    }
                }

                StyledScrollBar.vertical: StyledScrollBar {
                    flickable: grid
                }
            }

            ListView {
                id: tracks

                anchors.fill: parent
                visible: root.kind === "tracks"
                clip: true
                model: root.kind === "tracks" ? root.items : []
                boundsBehavior: Flickable.StopAtBounds
                onAtYEndChanged: {
                    if (atYEnd)
                        root.more();
                }

                delegate: TrackRow {
                    required property var modelData
                    required property int index

                    width: tracks.width
                    item: modelData
                    onActivated: Music.play(root.items.slice(index, index + 100), "replace")
                }

                StyledScrollBar.vertical: StyledScrollBar {
                    flickable: tracks
                }
            }

            StyledText {
                anchors.centerIn: parent
                visible: !root.loading && root.items.length === 0
                text: root.pref.search || root.pref.favorite ? Tr.tr("Nothing matches") : Tr.tr("Nothing here yet")
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.large
            }

            LoadingIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Tokens.padding.large
                implicitSize: 40
                visible: root.loading
            }
        }
    }

    // The orders
    StyledRect {
        id: orderMenu

        visible: false
        x: Math.min(root.width - width - Tokens.padding.large, orderButton.mapToItem(root, 0, 0).x)
        y: orderButton.mapToItem(root, 0, orderButton.height).y + Tokens.spacing.small
        implicitWidth: 220
        implicitHeight: orderList.implicitHeight + Tokens.padding.small * 2
        radius: Tokens.rounding.large
        color: Colours.palette.m3surfaceContainerHigh
        z: 10

        ColumnLayout {
            id: orderList

            anchors.fill: parent
            anchors.margins: Tokens.padding.small
            spacing: 0

            Repeater {
                model: root.orders.filter(o => o.key !== "year_desc" || root.kind === "albums")

                Item {
                    id: orderRow

                    required property var modelData

                    Layout.fillWidth: true
                    implicitHeight: 40

                    StateLayer {
                        radius: Tokens.rounding.medium
                        color: Colours.palette.m3onSurface
                        onClicked: {
                            orderMenu.visible = false;
                            root.setPref("order", orderRow.modelData.key);
                        }
                    }

                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        x: Tokens.padding.medium
                        text: orderRow.modelData.label
                        color: orderRow.modelData.key === root.pref.order ? Colours.palette.m3primary : Colours.palette.m3onSurface
                    }
                }
            }
        }
    }
}
