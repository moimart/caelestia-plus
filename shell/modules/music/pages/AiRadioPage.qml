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

// AI Radio, from Music Assistant's AI Radio plugin: the DJ on the player in
// view, the stations to start, the hosts to pick, and what the DJ said lately
StyledFlickable {
    id: root

    property var stations: []
    readonly property var host: Music.dj

    function load(): void {
        Music.refreshAi();
        Music.call("ai_radio/stations/list", {}, r => root.stations = r ?? []);
    }

    contentHeight: column.implicitHeight + 160
    flickableDirection: Flickable.VerticalFlick
    clip: true

    Component.onCompleted: load()

    ColumnLayout {
        id: column

        x: Math.max(Tokens.padding.large * 2, (root.width - 1100) / 2)
        y: Tokens.padding.extraLarge * 2
        width: root.width - x * 2
        spacing: Tokens.spacing.large

        StyledText {
            text: Tr.tr("AI Radio")
            font.family: Tokens.font.headline.large.family
            font.pointSize: Tokens.font.headline.large.pointSize * 1.6
            font.weight: Font.Bold
        }

        StyledText {
            text: Tr.tr("DJ hosts and stations from your Music Assistant server.")
            color: Colours.palette.m3onSurfaceVariant
            font.family: Tokens.font.title.small.family
            font.pointSize: Tokens.font.title.small.pointSize
            font.weight: Font.DemiBold
        }

        // The DJ on this player
        StyledRect {
            Layout.fillWidth: true
            implicitHeight: Math.max(170, hero.implicitHeight + Tokens.padding.extraLarge * 2)
            radius: 56
            color: Colours.palette.m3tertiaryContainer

            RowLayout {
                id: hero

                anchors.fill: parent
                anchors.leftMargin: Tokens.padding.extraLarge
                anchors.rightMargin: Tokens.padding.extraLarge
                spacing: Tokens.spacing.extraLarge

                Item {
                    implicitWidth: 120
                    implicitHeight: 120

                    MaterialShape {
                        anchors.centerIn: parent
                        implicitSize: 120
                        shape: MaterialShape.SoftBurst
                        color: Colours.palette.m3tertiary

                        RotationAnimation on rotation {
                            running: !!root.host
                            loops: Animation.Infinite
                            from: 0
                            to: 360
                            duration: 30000
                        }
                    }

                    MaterialIcon {
                        anchors.centerIn: parent
                        text: "auto_awesome"
                        fill: 1
                        color: Colours.palette.m3onTertiary
                        font: Tokens.font.icon.extraLarge
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    StyledText {
                        text: Tr.tr("AI DJ · %1").arg(Music.player?.display_name ?? Music.player?.name ?? "").toUpperCase()
                        color: Colours.palette.m3onTertiaryContainer
                        font.family: Tokens.font.label.medium.family
                        font.pointSize: Tokens.font.label.medium.pointSize
                        font.weight: Font.Bold
                        font.letterSpacing: 1.5
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: root.host?.name ?? Tr.tr("No DJ on this player")
                        elide: Text.ElideRight
                        color: Colours.palette.m3onTertiaryContainer
                        font.family: Tokens.font.headline.small.family
                        font.pointSize: Tokens.font.headline.small.pointSize
                        font.weight: Font.Bold
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: root.host ? (root.host.instructions ?? "").replace(/\s+/g, " ") : Tr.tr("Pick a host to talk between your songs: transitions, artist facts, news.")
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        color: Qt.alpha(Colours.palette.m3onTertiaryContainer, 0.85)
                        font: Tokens.font.body.medium
                    }
                }

                Chip {
                    id: djChip

                    icon: "auto_awesome"
                    text: root.host ? Tr.tr("DJ · %1").arg(root.host.name) : Tr.tr("Add AI DJ")
                    tonal: true
                    checked: !!root.host
                    trailing: true
                    onClicked: Nav.actions(Tr.tr("AI DJ for this player"), Actions.dj(), djChip, 0, height + 4)
                }
            }
        }

        StyledText {
            Layout.topMargin: Tokens.spacing.large
            text: Tr.tr("Stations")
            font.family: Tokens.font.title.large.family
            font.pointSize: Tokens.font.title.large.pointSize
            font.weight: Font.DemiBold
        }

        StyledText {
            visible: root.stations.length === 0
            text: Tr.tr("No stations yet: make them in the Music Assistant web app.")
            color: Colours.palette.m3onSurfaceVariant
        }

        Flow {
            Layout.fillWidth: true
            spacing: Tokens.spacing.medium

            Repeater {
                model: root.stations

                StyledRect {
                    id: station

                    required property var modelData

                    width: 300
                    implicitHeight: stationColumn.implicitHeight + Tokens.padding.large * 2
                    radius: Tokens.rounding.large
                    color: Colours.tPalette.m3surfaceContainer

                    ColumnLayout {
                        id: stationColumn

                        anchors.fill: parent
                        anchors.margins: Tokens.padding.large
                        spacing: Tokens.spacing.medium

                        RowLayout {
                            spacing: Tokens.spacing.medium

                            Item {
                                implicitWidth: 52
                                implicitHeight: 52

                                MaterialShape {
                                    anchors.centerIn: parent
                                    implicitSize: 52
                                    shape: MaterialShape.Cookie9Sided
                                    color: Colours.palette.m3secondaryContainer
                                }

                                MaterialIcon {
                                    anchors.centerIn: parent
                                    text: "radio"
                                    color: Colours.palette.m3onSecondaryContainer
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                StyledText {
                                    Layout.fillWidth: true
                                    text: station.modelData.name ?? station.modelData.id
                                    elide: Text.ElideRight
                                    font: Tokens.font.title.medium
                                }

                                StyledText {
                                    Layout.fillWidth: true
                                    text: Tr.tr("Hosted by %1").arg(Music.hostName(station.modelData.host_id ?? ""))
                                    elide: Text.ElideRight
                                    color: Colours.palette.m3onSurfaceVariant
                                    font: Tokens.font.label.large
                                }
                            }
                        }

                        RowLayout {
                            spacing: Tokens.spacing.small

                            IconTextButton {
                                icon: "play_arrow"
                                text: Tr.tr("Start here")
                                padding: Tokens.padding.small
                                horizontalPadding: Tokens.padding.medium
                                onClicked: Music.call("ai_radio/start", Music.playerId ? {
                                    station_id: station.modelData.id,
                                    player_id_override: Music.playerId
                                } : {
                                    station_id: station.modelData.id
                                }, () => Music.refreshAi())
                            }

                            IconButton {
                                type: IconButton.Tonal
                                icon: "stop"
                                onClicked: Music.call("ai_radio/stop", {
                                    station_id: station.modelData.id
                                })
                            }
                        }
                    }
                }
            }
        }

        StyledText {
            Layout.topMargin: Tokens.spacing.large
            text: Tr.tr("Hosts")
            font.family: Tokens.font.title.large.family
            font.pointSize: Tokens.font.title.large.pointSize
            font.weight: Font.DemiBold
        }

        Flow {
            Layout.fillWidth: true
            spacing: Tokens.spacing.medium

            Repeater {
                model: Object.values(Music.djHosts)

                StyledRect {
                    id: hostCard

                    required property var modelData
                    readonly property bool current: root.host?.id === modelData.id

                    width: 300
                    implicitHeight: hostColumn.implicitHeight + Tokens.padding.large * 2
                    radius: Tokens.rounding.large
                    color: current ? Colours.palette.m3secondaryContainer : Colours.tPalette.m3surfaceContainer

                    ColumnLayout {
                        id: hostColumn

                        anchors.fill: parent
                        anchors.margins: Tokens.padding.large
                        spacing: Tokens.spacing.small

                        StyledText {
                            Layout.fillWidth: true
                            text: hostCard.modelData.name ?? ""
                            elide: Text.ElideRight
                            font: Tokens.font.title.medium
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: Tr.tr("%1 segments · %2").arg((hostCard.modelData.section_ids ?? []).length).arg(hostCard.modelData.options?.voice ?? hostCard.modelData.tts_engine ?? Tr.tr("default voice"))
                            elide: Text.ElideRight
                            color: Colours.palette.m3onSurfaceVariant
                            font: Tokens.font.label.large
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: (hostCard.modelData.instructions ?? "").replace(/\s+/g, " ")
                            wrapMode: Text.Wrap
                            maximumLineCount: 4
                            elide: Text.ElideRight
                            color: Colours.palette.m3onSurfaceVariant
                            font: Tokens.font.body.medium
                        }

                        TextButton {
                            Layout.topMargin: Tokens.spacing.small
                            type: TextButton.Tonal
                            text: hostCard.current ? Tr.tr("Current DJ") : Tr.tr("Use on this player")
                            disabled: hostCard.current
                            padding: Tokens.padding.small
                            horizontalPadding: Tokens.padding.medium
                            onClicked: Music.setDj(hostCard.modelData.id)
                        }
                    }
                }
            }
        }

        StyledText {
            Layout.topMargin: Tokens.spacing.large
            text: Tr.tr("Recent DJ breaks")
            font.family: Tokens.font.title.large.family
            font.pointSize: Tokens.font.title.large.pointSize
            font.weight: Font.DemiBold
        }

        DjTranscript {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(120, Math.min(600, root.height * 0.6))
            earlier: 20
        }
    }
}
