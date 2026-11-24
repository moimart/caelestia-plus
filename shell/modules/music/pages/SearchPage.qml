pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.containers
import qs.components.controls
import qs.services
import qs.modules.music

// Searching everything Music Assistant reaches: the library and every
// provider. Tracks first, then rows of artists, albums, playlists and radio.
Item {
    id: root

    property var results: null
    property bool searching
    property bool libraryOnly
    property int generation

    function run(): void {
        const q = field.text.trim();
        generation++;
        if (!q) {
            results = null;
            searching = false;
            return;
        }
        const gen = generation;
        searching = true;
        Music.call("music/search", {
            search_query: q,
            limit: 25,
            library_only: libraryOnly
        }, (r, error) => {
            if (gen !== root.generation)
                return;
            root.searching = false;
            root.results = r ?? {};
        });
    }

    Component.onCompleted: field.forceActiveFocus()

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.large

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.medium

            SearchBar {
                id: field

                Layout.fillWidth: true
                Layout.maximumWidth: 640
                placeholderText: Tr.tr("Artists, songs, albums, stations…")
                onTextChanged: delay.restart()
                Keys.onReturnPressed: root.run()

                Timer {
                    id: delay

                    interval: 350
                    onTriggered: root.run()
                }
            }

            IconTextButton {
                type: root.libraryOnly ? IconTextButton.Filled : IconTextButton.Tonal
                icon: "library_music"
                text: Tr.tr("Library only")
                padding: Tokens.padding.small
                horizontalPadding: Tokens.padding.medium
                onClicked: {
                    root.libraryOnly = !root.libraryOnly;
                    root.run();
                }
            }

            Item {
                Layout.fillWidth: true
            }
        }

        StyledFlickable {
            id: flick

            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentHeight: column.implicitHeight
            flickableDirection: Flickable.VerticalFlick

            ColumnLayout {
                id: column

                width: flick.width
                spacing: Tokens.spacing.extraLarge

                ColumnLayout {
                    Layout.fillWidth: true
                    visible: (root.results?.tracks ?? []).length > 0
                    spacing: Tokens.spacing.small

                    StyledText {
                        Layout.leftMargin: Tokens.padding.small
                        text: Tr.tr("Tracks")
                        font: Tokens.font.title.large
                    }

                    Repeater {
                        model: (root.results?.tracks ?? []).slice(0, 10)

                        TrackRow {
                            required property var modelData

                            Layout.fillWidth: true
                            item: modelData
                            onActivated: Music.play(modelData, "play")
                        }
                    }
                }

                Shelf {
                    Layout.fillWidth: true
                    title: Tr.tr("Artists")
                    items: root.results?.artists ?? []
                }

                Shelf {
                    Layout.fillWidth: true
                    title: Tr.tr("Albums")
                    items: root.results?.albums ?? []
                }

                Shelf {
                    Layout.fillWidth: true
                    title: Tr.tr("Playlists")
                    items: root.results?.playlists ?? []
                }

                Shelf {
                    Layout.fillWidth: true
                    title: Tr.tr("Radio")
                    items: root.results?.radio ?? []
                }

                Shelf {
                    Layout.fillWidth: true
                    title: Tr.tr("Podcasts")
                    items: root.results?.podcasts ?? []
                }

                Shelf {
                    Layout.fillWidth: true
                    title: Tr.tr("Audiobooks")
                    items: root.results?.audiobooks ?? []
                }
            }
        }
    }

    StyledText {
        anchors.centerIn: parent
        visible: !root.searching && root.results !== null && !Object.values(root.results).some(v => v?.length)
        text: Tr.tr("Nothing found")
        color: Colours.palette.m3onSurfaceVariant
        font: Tokens.font.body.large
    }

    LoadingIndicator {
        anchors.centerIn: parent
        implicitSize: 48
        visible: root.searching
    }
}
