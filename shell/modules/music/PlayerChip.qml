pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.components.effects
import qs.services

// The player in view; click to pick another, or move the music to one
StyledRect {
    id: root

    // Opens its list downwards (from the top of Now Playing)
    property bool below

    implicitWidth: row.implicitWidth + Tokens.padding.medium * 2
    implicitHeight: 36
    radius: Tokens.rounding.full
    color: Colours.palette.m3secondaryContainer

    StateLayer {
        radius: parent.radius
        color: Colours.palette.m3onSecondaryContainer
        onClicked: popup.opened ? popup.close() : popup.open()
    }

    RowLayout {
        id: row

        anchors.centerIn: parent
        spacing: Tokens.spacing.small

        MaterialIcon {
            text: Music.playerId && Music.playerId === Music.ownPlayerId ? "computer" : "speaker"
            fill: 1
            color: Colours.palette.m3onSecondaryContainer
        }

        StyledText {
            Layout.maximumWidth: 220
            text: Music.player?.display_name ?? Music.player?.name ?? Tr.tr("No player")
            elide: Text.ElideRight
            color: Colours.palette.m3onSecondaryContainer
            font: Tokens.font.label.large
        }

        MaterialIcon {
            text: "expand_more"
            color: Colours.palette.m3onSecondaryContainer
        }
    }

    Popup {
        id: popup

        // A popup isn't under the window's items: it needs the screen for its sizes
        Config.screen: root.Config.screen
        Tokens.screen: root.Tokens.screen
        y: root.below ? root.height + Tokens.spacing.small : -height - Tokens.spacing.small
        x: root.below ? 0 : Math.min(0, root.width - width)
        width: 320
        padding: Tokens.padding.small
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        background: Item {
            Elevation {
                anchors.fill: bg
                radius: bg.radius
                level: 2
            }

            StyledRect {
                id: bg

                anchors.fill: parent
                radius: Tokens.rounding.large
                color: Colours.palette.m3surfaceContainerHigh
            }
        }

        contentItem: ColumnLayout {
            spacing: 0

            StyledText {
                Layout.margins: Tokens.padding.small
                text: Tr.tr("Play on")
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.label.large
            }

            Repeater {
                model: Music.playerList

                Item {
                    id: option

                    required property var modelData
                    readonly property bool current: modelData.player_id === Music.playerId

                    Layout.fillWidth: true
                    implicitHeight: 48
                    opacity: modelData.available === false ? 0.5 : 1

                    StateLayer {
                        radius: Tokens.rounding.medium
                        color: Colours.palette.m3onSurface
                        onClicked: {
                            Music.setFocus(option.modelData.player_id);
                            popup.close();
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Tokens.padding.medium
                        anchors.rightMargin: Tokens.padding.extraSmall
                        spacing: Tokens.spacing.medium

                        MaterialIcon {
                            text: option.modelData.player_id === Music.ownPlayerId ? "computer" : option.modelData.playback_state === "playing" ? "graphic_eq" : "speaker"
                            color: option.current ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: option.modelData.display_name ?? option.modelData.name ?? ""
                            elide: Text.ElideRight
                            color: option.current ? Colours.palette.m3primary : Colours.palette.m3onSurface
                        }

                        // Take the music along
                        IconButton {
                            visible: !option.current && !!Music.current
                            type: IconButton.Text
                            icon: "move_down"
                            onClicked: {
                                Music.transferTo(option.modelData.player_id);
                                popup.close();
                            }
                        }
                    }
                }
            }

            StyledRect {
                Layout.fillWidth: true
                Layout.topMargin: Tokens.spacing.small
                implicitHeight: 40
                radius: Tokens.rounding.medium
                color: "transparent"
                visible: Music.focus !== ""

                StateLayer {
                    radius: parent.radius
                    color: Colours.palette.m3onSurface
                    onClicked: {
                        Music.setFocus("");
                        popup.close();
                    }
                }

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    x: Tokens.padding.medium
                    text: Tr.tr("Follow whatever is playing")
                    color: Colours.palette.m3onSurfaceVariant
                }
            }
        }
    }
}
