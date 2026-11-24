pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.music

// Every player: what it's playing, its volume, and buttons to control it,
// move the music there, or group it with the player in view
Item {
    id: root

    GridView {
        id: grid

        readonly property int columns: Math.max(1, Math.floor(width / 340))

        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        clip: true
        cellWidth: width / columns
        cellHeight: 232
        model: Music.playerList
        boundsBehavior: Flickable.StopAtBounds

        header: StyledText {
            width: grid.width
            bottomPadding: Tokens.spacing.large
            leftPadding: Tokens.padding.small
            text: Tr.tr("Players")
            font: Tokens.font.headline.large
        }

        delegate: Item {
            id: cell

            required property var modelData
            readonly property var p: modelData
            readonly property bool isView: p.player_id === Music.playerId
            readonly property bool isOwn: p.player_id === Music.speaker.playerId
            readonly property bool grouped: (Music.player?.group_members ?? []).includes(p.player_id) && !isView
            readonly property bool canGroup: (Music.player?.can_group_with ?? []).includes(p.player_id) || (Music.player?.can_group_with ?? []).includes(p.provider)
            readonly property var media: p.current_media

            width: grid.cellWidth
            height: grid.cellHeight

            StyledRect {
                anchors.fill: parent
                anchors.margins: Tokens.spacing.small
                radius: Tokens.rounding.extraLarge
                color: cell.isView ? Colours.palette.m3secondaryContainer : Colours.layer(Colours.palette.m3surfaceContainer, 2)
                border.width: cell.isView ? 0 : 0

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Tokens.padding.large
                    spacing: Tokens.spacing.small

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.medium

                        StyledRect {
                            implicitWidth: 44
                            implicitHeight: 44
                            radius: Tokens.rounding.full
                            color: cell.isView ? Colours.palette.m3primary : Colours.palette.m3primaryContainer

                            MaterialIcon {
                                anchors.centerIn: parent
                                text: cell.isOwn ? "computer" : cell.p.type === "group" ? "speaker_group" : (cell.p.device_info?.model ?? "").toLowerCase().includes("tv") ? "tv" : "speaker"
                                fill: 1
                                color: cell.isView ? Colours.palette.m3onPrimary : Colours.palette.m3onPrimaryContainer
                                font: Tokens.font.icon.medium
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            StyledText {
                                Layout.fillWidth: true
                                text: cell.p.display_name ?? cell.p.name ?? ""
                                elide: Text.ElideRight
                                font: Tokens.font.title.medium
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: {
                                    if (cell.p.available === false)
                                        return Tr.tr("Unavailable");
                                    const parts = [];
                                    if (cell.isOwn)
                                        parts.push(Tr.tr("This computer"));
                                    if (cell.p.synced_to)
                                        parts.push(Tr.tr("Grouped with %1").arg(Music.players[cell.p.synced_to]?.name ?? "…"));
                                    else if ((cell.p.group_members ?? []).length > 1)
                                        parts.push(Tr.tr("Leading a group of %1").arg(cell.p.group_members.length));
                                    parts.push(cell.p.playback_state === "playing" ? Tr.tr("Playing") : cell.p.playback_state === "paused" ? Tr.tr("Paused") : Tr.tr("Idle"));
                                    return parts.join(" · ");
                                }
                                elide: Text.ElideRight
                                color: Colours.palette.m3onSurfaceVariant
                                font: Tokens.font.body.small
                            }
                        }
                    }

                    // What it's playing
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 48
                        spacing: Tokens.spacing.medium
                        opacity: cell.media ? 1 : 0.5

                        Artwork {
                            implicitWidth: 48
                            implicitHeight: 48
                            item: cell.media?.image_url ? (cell.media.image_url.startsWith("/") ? Music.serverUrl + cell.media.image_url : cell.media.image_url) : null
                            size: 96
                            radius: Tokens.rounding.small
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            StyledText {
                                Layout.fillWidth: true
                                text: cell.media?.title ?? Tr.tr("Nothing playing")
                                elide: Text.ElideRight
                            }

                            StyledText {
                                Layout.fillWidth: true
                                visible: text !== ""
                                text: cell.media?.artist ?? ""
                                elide: Text.ElideRight
                                color: Colours.palette.m3onSurfaceVariant
                                font: Tokens.font.body.small
                            }
                        }

                        IconButton {
                            visible: !!cell.media
                            type: IconButton.Text
                            icon: cell.p.playback_state === "playing" ? "pause" : "play_arrow"
                            onClicked: Music.call("players/cmd/play_pause", {
                                player_id: cell.p.player_id
                            })
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.small

                        IconButton {
                            type: IconButton.Text
                            icon: cell.p.volume_muted ? "volume_off" : "volume_up"
                            onClicked: Music.setMuted(cell.p.player_id, !cell.p.volume_muted)
                        }

                        StyledSlider {
                            Layout.fillWidth: true
                            implicitHeight: 24
                            from: 0
                            to: 100
                            value: cell.p.volume_level ?? 0
                            onMoved: Music.setVolume(cell.p.player_id, value)
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.small

                        TextButton {
                            visible: !cell.isView
                            type: TextButton.Tonal
                            text: Tr.tr("Control")
                            padding: Tokens.padding.small
                            horizontalPadding: Tokens.padding.medium
                            onClicked: Music.setFocus(cell.p.player_id)
                        }

                        TextButton {
                            visible: !cell.isView && !!Music.current
                            type: TextButton.Tonal
                            text: Tr.tr("Move here")
                            padding: Tokens.padding.small
                            horizontalPadding: Tokens.padding.medium
                            onClicked: Music.transferTo(cell.p.player_id)
                        }

                        TextButton {
                            visible: !cell.isView && (cell.canGroup || cell.grouped)
                            type: cell.grouped ? TextButton.Filled : TextButton.Tonal
                            text: cell.grouped ? Tr.tr("Ungroup") : Tr.tr("Group")
                            padding: Tokens.padding.small
                            horizontalPadding: Tokens.padding.medium
                            onClicked: {
                                if (cell.grouped)
                                    Music.setMembers(Music.playerId, [], [cell.p.player_id]);
                                else
                                    Music.setMembers(Music.playerId, [cell.p.player_id], []);
                            }
                        }

                        StyledText {
                            visible: cell.isView
                            text: Tr.tr("In control")
                            color: Colours.palette.m3onSecondaryContainer
                            font: Tokens.font.label.large
                        }
                    }
                }
            }
        }

        StyledScrollBar.vertical: StyledScrollBar {
            flickable: grid
        }
    }
}
