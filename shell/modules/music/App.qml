pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.music.pages

// The music window's insides: the rail of sections, the page, the player bar
// along the bottom, and Now Playing rising over them all
Item {
    id: root

    readonly property var sections: [
        {
            key: "home",
            icon: "home",
            label: Tr.tr("Home")
        },
        {
            key: "library",
            icon: "library_music",
            label: Tr.tr("Library")
        },
        {
            key: "search",
            icon: "search",
            label: Tr.tr("Search")
        },
        {
            key: "players",
            icon: "speaker_group",
            label: Tr.tr("Players")
        }
    ]

    focus: true
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape || (event.key === Qt.Key_Left && event.modifiers & Qt.AltModifier) || event.key === Qt.Key_Back) {
            Nav.back();
            event.accepted = true;
        } else if (event.key === Qt.Key_Space && !(activeFocusItem instanceof TextInput)) {
            Music.playPause();
            event.accepted = true;
        } else if (event.key === Qt.Key_F && event.modifiers & Qt.ControlModifier) {
            Nav.go("search");
            event.accepted = true;
        }
    }

    SignIn {
        anchors.fill: parent
        visible: !Music.ready
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.medium
        visible: Music.ready
        spacing: Tokens.spacing.medium

        // The sections
        ColumnLayout {
            Layout.fillHeight: true
            Layout.preferredWidth: 80
            spacing: Tokens.spacing.medium

            IconButton {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: Tokens.padding.small
                type: IconButton.Tonal
                icon: "arrow_back"
                disabled: !Nav.canGoBack && !Nav.nowPlaying
                onClicked: Nav.back()
            }

            Item {
                implicitHeight: Tokens.spacing.large
            }

            Repeater {
                model: root.sections

                Item {
                    id: tab

                    required property var modelData
                    readonly property bool active: Nav.section === modelData.key && !Nav.nowPlaying

                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: 72
                    implicitHeight: 60

                    StyledRect {
                        id: pill

                        anchors.horizontalCenter: parent.horizontalCenter
                        implicitWidth: tab.active ? 56 : 32
                        implicitHeight: 32
                        radius: Tokens.rounding.full
                        color: tab.active ? Colours.palette.m3secondaryContainer : "transparent"

                        StateLayer {
                            anchors.fill: parent
                            radius: parent.radius
                            color: Colours.palette.m3onSecondaryContainer
                            onClicked: Nav.go(tab.modelData.key)
                        }

                        MaterialIcon {
                            anchors.centerIn: parent
                            text: tab.modelData.icon
                            fill: tab.active ? 1 : 0
                            color: tab.active ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurfaceVariant
                            font: Tokens.font.icon.medium
                        }

                        Behavior on implicitWidth {
                            Anim {
                                type: Anim.FastSpatial
                            }
                        }
                    }

                    StyledText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: pill.bottom
                        anchors.topMargin: 4
                        text: tab.modelData.label
                        color: tab.active ? Colours.palette.m3onSurface : Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.label.medium
                    }
                }
            }

            Item {
                Layout.fillHeight: true
            }

            IconButton {
                Layout.alignment: Qt.AlignHCenter
                Layout.bottomMargin: Tokens.padding.small
                type: Nav.section === "settings" ? IconButton.Filled : IconButton.Text
                icon: "settings"
                onClicked: Nav.go("settings")
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Tokens.spacing.medium

            // The page
            StyledRect {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: Tokens.rounding.extraLarge
                color: Colours.tPalette.m3surfaceContainerLow
                clip: true

                Loader {
                    id: page

                    anchors.fill: parent
                    // A fresh page for each place, so going back reloads it
                    sourceComponent: {
                        Nav.stack;
                        switch (Nav.top.page) {
                        case "library":
                            return library;
                        case "search":
                            return search;
                        case "players":
                            return players;
                        case "settings":
                            return settings;
                        case "detail":
                            return detail;
                        default:
                            return home;
                        }
                    }
                }

                // Now Playing rises over the page
                NowPlaying {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: parent.height
                    y: Nav.nowPlaying ? 0 : parent.height
                    visible: y < parent.height

                    Behavior on y {
                        Anim {
                            type: Anim.Emphasized
                        }
                    }
                }
            }

            NowPlayingBar {
                Layout.fillWidth: true
                visible: !Nav.nowPlaying || root.height < 600
            }
        }
    }

    ItemMenu {
        id: menu

        anchors.fill: parent
    }

    Connections {
        function onMenuRequested(item: var, x: real, y: real): void {
            menu.open(item, x, y);
        }

        target: Nav
    }

    Component {
        id: home

        HomePage {}
    }

    Component {
        id: library

        LibraryPage {}
    }

    Component {
        id: search

        SearchPage {}
    }

    Component {
        id: players

        PlayersPage {}
    }

    Component {
        id: settings

        SettingsPage {}
    }

    Component {
        id: detail

        DetailPage {
            item: Nav.top.item
        }
    }
}
