pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.music

// Every player: what it's doing and how loud. Click one to control it; move
// the music to it, group it with the one in control, or switch it on and off.
Item {
    id: root

    ListView {
        id: list

        anchors.fill: parent
        anchors.leftMargin: Math.max(Tokens.padding.large * 2, (root.width - 880) / 2)
        anchors.rightMargin: anchors.leftMargin
        clip: true
        spacing: 3
        bottomMargin: 96
        boundsBehavior: Flickable.StopAtBounds
        model: Music.playerList

        header: ColumnLayout {
            width: list.width
            spacing: 2

            Item {
                implicitHeight: Tokens.padding.extraLarge * 2
            }

            StyledText {
                text: Tr.tr("Players")
                font.family: Tokens.font.headline.large.family
                font.pointSize: Tokens.font.headline.large.pointSize * 1.6
                font.weight: Font.Bold
            }

            StyledText {
                Layout.bottomMargin: Tokens.spacing.extraLarge
                text: Tr.tr("Choose what this window controls, or move playback to another speaker.")
                color: Colours.palette.m3onSurfaceVariant
                font.family: Tokens.font.title.small.family
                font.pointSize: Tokens.font.title.small.pointSize
                font.weight: Font.DemiBold
            }
        }

        delegate: StyledRect {
            id: row

            required property var modelData
            readonly property var p: modelData
            readonly property bool isView: p.player_id === Music.playerId
            readonly property bool isOwn: p.player_id === Music.ownPlayerId
            readonly property bool available: p.available !== false
            readonly property bool powered: p.powered !== false
            readonly property bool grouped: (Music.player?.group_members ?? []).includes(p.player_id) && !isView
            readonly property bool canGroup: (Music.player?.can_group_with ?? []).includes(p.player_id) || (Music.player?.can_group_with ?? []).includes(p.provider)
            readonly property bool hasPower: !!p.power_control && p.power_control !== "none"
            readonly property color onColour: isView ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface
            readonly property color onVariant: isView ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurfaceVariant

            width: list.width
            implicitHeight: column.implicitHeight + Tokens.padding.medium * 2
            radius: isView ? Tokens.rounding.extraLarge : Tokens.rounding.medium
            color: isView ? Colours.palette.m3primaryContainer : Colours.tPalette.m3surfaceContainer
            opacity: available ? 1 : 0.6

            StateLayer {
                radius: parent.radius
                color: row.onColour
                onClicked: Music.setFocus(row.p.player_id)
            }

            ColumnLayout {
                id: column

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Tokens.padding.large
                anchors.rightMargin: Tokens.padding.medium
                spacing: Tokens.spacing.small

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.large

                    MaterialIcon {
                        text: row.isOwn ? "computer" : row.p.type === "group" ? "speaker_group" : /tv|frame|oled|webos/i.test(`${row.p.device_info?.model ?? ""} ${row.p.name ?? ""}`) ? "tv" : "speaker"
                        fill: row.isView ? 1 : 0
                        color: row.onVariant
                        font: Tokens.font.icon.medium
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Tokens.spacing.small

                            StyledText {
                                Layout.maximumWidth: list.width * 0.5
                                text: row.p.display_name ?? row.p.name ?? ""
                                elide: Text.ElideRight
                                color: row.onColour
                                font.family: Tokens.font.title.small.family
                                font.pointSize: Tokens.font.title.small.pointSize
                                font.weight: Font.DemiBold
                            }

                            StyledRect {
                                visible: row.isOwn
                                implicitWidth: ownLabel.implicitWidth + Tokens.padding.medium
                                implicitHeight: ownLabel.implicitHeight + 4
                                radius: Tokens.rounding.full
                                color: Colours.palette.m3tertiaryContainer

                                StyledText {
                                    id: ownLabel

                                    anchors.centerIn: parent
                                    text: Tr.tr("THIS PC")
                                    color: Colours.palette.m3onTertiaryContainer
                                    font.family: Tokens.font.label.small.family
                                    font.pointSize: Tokens.font.label.small.pointSize
                                    font.weight: Font.Bold
                                }
                            }

                            Item {
                                Layout.fillWidth: true
                            }
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: {
                                if (!row.available)
                                    return Tr.tr("Unavailable");
                                if (!row.powered)
                                    return Tr.tr("Off");
                                const parts = [row.p.playback_state === "playing" ? Tr.tr("Playing") : row.p.playback_state === "paused" ? Tr.tr("Paused") : Tr.tr("Idle")];
                                const m = row.p.current_media;
                                if (m?.title)
                                    parts.push([m.artist, m.title].filter(x => x).join(" - "));
                                if (row.p.synced_to)
                                    parts.push(Tr.tr("grouped with %1").arg(Music.players[row.p.synced_to]?.name ?? "…"));
                                else if ((row.p.group_members ?? []).length > 1)
                                    parts.push(Tr.tr("leading %1 speakers").arg(row.p.group_members.length));
                                return parts.join(" · ");
                            }
                            elide: Text.ElideRight
                            color: row.onVariant
                            font: Tokens.font.body.medium
                        }
                    }

                    // Group with the one in control
                    IconButton {
                        visible: !row.isView && row.available && (row.canGroup || row.grouped)
                        type: row.grouped ? IconButton.Filled : IconButton.Tonal
                        icon: row.grouped ? "link_off" : "link"
                        onClicked: {
                            if (row.grouped)
                                Music.setMembers(Music.playerId, [], [row.p.player_id]);
                            else
                                Music.setMembers(Music.playerId, [row.p.player_id], []);
                        }
                    }

                    // Move the music here
                    IconButton {
                        visible: !row.isView && row.available && !!Music.current
                        type: IconButton.Tonal
                        icon: "cast"
                        onClicked: Music.transferTo(row.p.player_id)
                    }

                    StyledSwitch {
                        visible: row.available && row.hasPower
                        checked: row.powered
                        onToggled: Music.call("players/cmd/power", {
                            player_id: row.p.player_id,
                            powered: checked
                        })
                    }
                }

                StyledSlider {
                    Layout.fillWidth: true
                    Layout.leftMargin: 40
                    Layout.rightMargin: Tokens.padding.small
                    visible: row.available && row.powered && (row.p.volume_level !== undefined && row.p.volume_level !== null || Music.isGroupVolume(row.p))
                    implicitHeight: 22
                    from: 0
                    to: 100
                    value: pressed ? value : Music.volumeOf(row.p)
                    onMoved: Music.setVolume(row.p.player_id, value)
                }
            }
        }

        StyledScrollBar.vertical: StyledScrollBar {
            flickable: list
        }
    }
}
