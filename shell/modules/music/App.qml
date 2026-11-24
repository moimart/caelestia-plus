pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import M3Shapes
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.music.pages

// The music window's insides: a slim rail of sections (with their names when
// opened from its menu button), the page, the player floating over the foot
// of it, and Now Playing rising over them all
Item {
    id: root

    property bool railOpen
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
            key: "queue",
            icon: "queue_music",
            label: Tr.tr("Up next")
        },
        {
            key: "airadio",
            icon: "auto_awesome",
            label: Tr.tr("AI Radio")
        },
        {
            key: "players",
            icon: "speaker",
            label: Tr.tr("Players")
        }
    ].filter(s => s.key !== "airadio" || Music.aiAvailable)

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

    StyledRect {
        anchors.fill: parent
        color: Colours.palette.m3surface
    }

    SignIn {
        anchors.fill: parent
        visible: !Music.ready
    }

    RowLayout {
        anchors.fill: parent
        visible: Music.ready
        spacing: 0

        // The sections
        StyledRect {
            Layout.fillHeight: true
            implicitWidth: root.railOpen ? 200 : 72
            color: Colours.palette.m3surfaceContainerLow

            Behavior on implicitWidth {
                Anim {
                    type: Anim.DefaultSpatial
                }
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.topMargin: Tokens.padding.large
                anchors.bottomMargin: Tokens.padding.large
                spacing: Tokens.spacing.small

                IconButton {
                    Layout.leftMargin: 12
                    type: IconButton.Text
                    icon: root.railOpen ? "menu_open" : "menu"
                    onClicked: root.railOpen = !root.railOpen
                }

                // The app: opens Now Playing
                Item {
                    Layout.leftMargin: 12
                    Layout.topMargin: Tokens.spacing.small
                    Layout.bottomMargin: Tokens.spacing.medium
                    implicitWidth: 48
                    implicitHeight: 48

                    MaterialShape {
                        anchors.centerIn: parent
                        implicitSize: 48
                        shape: MaterialShape.Cookie9Sided
                        color: Colours.palette.m3primary

                        RotationAnimation on rotation {
                            running: Music.playing
                            loops: Animation.Infinite
                            from: 0
                            to: 360
                            duration: 20000
                        }
                    }

                    MaterialIcon {
                        anchors.centerIn: parent
                        text: Music.playing ? "graphic_eq" : "music_note"
                        color: Colours.palette.m3onPrimary
                        font: Tokens.font.icon.medium
                    }

                    StateLayer {
                        radius: Tokens.rounding.full
                        color: Colours.palette.m3onPrimary
                        onClicked: Nav.nowPlaying = true
                    }
                }

                Repeater {
                    model: root.sections

                    Item {
                        id: tab

                        required property var modelData
                        readonly property bool active: modelData.key === "queue" ? Nav.nowPlaying && Nav.panel === "queue" : Nav.section === modelData.key && !Nav.nowPlaying

                        Layout.fillWidth: true
                        implicitHeight: 44

                        StyledRect {
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            implicitWidth: root.railOpen ? parent.width - 24 : 48
                            implicitHeight: 40
                            radius: Tokens.rounding.full
                            color: tab.active ? Colours.palette.m3secondaryContainer : "transparent"

                            StateLayer {
                                radius: parent.radius
                                color: Colours.palette.m3onSecondaryContainer
                                onClicked: {
                                    if (tab.modelData.key === "queue")
                                        Nav.showPanel("queue");
                                    else
                                        Nav.go(tab.modelData.key);
                                }
                            }

                            MaterialIcon {
                                id: tabIcon

                                x: 12
                                anchors.verticalCenter: parent.verticalCenter
                                text: tab.modelData.icon
                                fill: tab.active ? 1 : 0
                                color: tab.active ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurfaceVariant
                                font: Tokens.font.icon.medium
                            }

                            StyledText {
                                anchors.left: tabIcon.right
                                anchors.leftMargin: Tokens.spacing.medium
                                anchors.verticalCenter: parent.verticalCenter
                                visible: root.railOpen
                                text: tab.modelData.label
                                color: tab.active ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurfaceVariant
                                font: Tokens.font.label.large
                            }

                            Behavior on implicitWidth {
                                Anim {
                                    type: Anim.DefaultSpatial
                                }
                            }
                        }
                    }
                }

                Item {
                    Layout.fillHeight: true
                }

                IconButton {
                    Layout.leftMargin: 12
                    type: Nav.section === "settings" && !Nav.nowPlaying ? IconButton.Tonal : IconButton.Text
                    icon: "settings"
                    onClicked: Nav.go("settings")
                }
            }
        }

        // The page
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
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
                    case "airadio":
                        return airadio;
                    case "settings":
                        return settings;
                    case "detail":
                        return detail;
                    default:
                        return home;
                    }
                }
            }

            IconButton {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.margins: Tokens.padding.small
                visible: Nav.canGoBack && !Nav.nowPlaying
                type: IconButton.Text
                icon: "arrow_back"
                onClicked: Nav.back()
            }

            NowPlayingBar {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Tokens.padding.large
                width: Math.min(parent.width - Tokens.padding.large * 2, 520)
                opacity: Nav.nowPlaying ? 0 : 1
                enabled: !Nav.nowPlaying

                Behavior on opacity {
                    Anim {
                        type: Anim.DefaultEffects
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
    }

    ItemMenu {
        id: menu

        anchors.fill: parent
    }

    Prompt {
        id: prompt

        anchors.fill: parent
    }

    Connections {
        function onMenuRequested(item: var, x: real, y: real): void {
            menu.open(item, x, y);
        }

        function onActionsRequested(title: string, actions: var, x: real, y: real): void {
            menu.openActions(title, actions, x, y);
        }

        function onAskRequested(title: string, placeholder: string, verb: string, text: string, done: var): void {
            prompt.open(title, placeholder, verb, text, done);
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
        id: airadio

        AiRadioPage {}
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
