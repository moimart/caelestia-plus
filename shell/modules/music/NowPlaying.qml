pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import M3Shapes
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services

// Now Playing: on the left a card with the player, the cover cut to a cookie
// that turns while it plays, the track, its progress, the controls and the
// volume; on the right the lyrics, what's up next, the AI DJ's words or the
// track's facts, with the queue's options along the foot
Item {
    id: root

    readonly property var media: Music.currentMedia
    readonly property var art: media ?? Music.current
    property bool favoriteOverride
    property bool overridden
    readonly property bool favorite: overridden ? favoriteOverride : !!media?.favorite
    readonly property bool narrow: width < 900
    readonly property var tabs: [
        {
            key: "lyrics",
            label: Tr.tr("Lyrics")
        },
        {
            key: "queue",
            label: Tr.tr("Up next")
        },
        {
            key: "dj",
            label: Tr.tr("AI DJ")
        },
        {
            key: "about",
            label: Tr.tr("About")
        }
    ].filter(t => t.key !== "dj" || Music.aiAvailable)
    readonly property string panel: tabs.some(t => t.key === Nav.panel) ? Nav.panel : "lyrics"

    onMediaChanged: overridden = false

    StyledRect {
        anchors.fill: parent
        color: Colours.palette.m3surface
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.extraLarge

        // The card
        StyledRect {
            Layout.fillHeight: true
            Layout.fillWidth: root.narrow
            Layout.preferredWidth: root.narrow ? -1 : Math.min(520, root.width * 0.42)
            radius: Tokens.rounding.extraLarge * 1.5
            color: Qt.tint(Colours.palette.m3surfaceContainer, Qt.alpha(Colours.palette.m3primaryContainer, 0.45))

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Tokens.padding.extraLarge
                spacing: Tokens.spacing.medium

                RowLayout {
                    Layout.fillWidth: true

                    PlayerChip {
                        below: true
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    QualityBadge {}
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 120

                    Artwork {
                        readonly property real side: Math.min(parent.width, parent.height)

                        anchors.centerIn: parent
                        width: side
                        height: side
                        item: root.art
                        size: 1024
                        shape: MaterialShape.Cookie12Sided
                        spin: Music.playing
                        scale: Music.playing ? 1 : 0.94

                        Behavior on scale {
                            Anim {
                                type: Anim.DefaultSpatial
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.medium

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        StyledText {
                            Layout.fillWidth: true
                            text: root.media?.name ?? Music.player?.current_media?.title ?? Tr.tr("Nothing playing")
                            elide: Text.ElideRight
                            font.family: Tokens.font.headline.small.family
                            font.pointSize: Tokens.font.headline.small.pointSize
                            font.weight: Font.Bold
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: Music.artists(root.media) || (Music.player?.current_media?.artist ?? "")
                            elide: Text.ElideRight
                            color: Colours.palette.m3primary
                            font.family: Tokens.font.title.medium.family
                            font.pointSize: Tokens.font.title.medium.pointSize
                            font.weight: Font.DemiBold

                            MouseArea {
                                anchors.fill: parent
                                enabled: !!root.media?.artists?.[0]?.uri
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: Nav.open(root.media.artists[0])
                            }
                        }

                        StyledText {
                            Layout.fillWidth: true
                            visible: text !== ""
                            text: root.media?.album?.name ?? Music.player?.current_media?.album ?? ""
                            elide: Text.ElideRight
                            color: Colours.palette.m3onSurfaceVariant
                            font: Tokens.font.body.medium

                            MouseArea {
                                anchors.fill: parent
                                enabled: !!root.media?.album?.uri
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: Nav.open(root.media.album)
                            }
                        }
                    }

                    // The heart
                    StyledRect {
                        visible: !!root.media?.uri
                        implicitWidth: 48
                        implicitHeight: 48
                        radius: Tokens.rounding.full
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.08)

                        StateLayer {
                            radius: parent.radius
                            color: Colours.palette.m3onSurface
                            onClicked: {
                                const to = !root.favorite;
                                root.favoriteOverride = to;
                                root.overridden = true;
                                Music.setFavorite(root.media, to, (r, error) => {
                                    if (error)
                                        root.favoriteOverride = !to;
                                });
                            }
                        }

                        MaterialIcon {
                            anchors.centerIn: parent
                            text: "favorite"
                            fill: root.favorite ? 1 : 0
                            color: root.favorite ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                            font: Tokens.font.icon.medium
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    StyledSlider {
                        id: progress

                        Layout.fillWidth: true
                        implicitHeight: 20
                        wavy: Prefs.wavy && Music.playing
                        animateWave: Music.playing
                        from: 0
                        to: Math.max(1, Music.duration)
                        value: pressed ? value : Music.elapsed
                        enabled: Music.duration > 0
                        onMoved: Music.seek(value)
                    }

                    RowLayout {
                        Layout.fillWidth: true

                        StyledText {
                            text: Music.formatTime(progress.pressed ? progress.value : Music.elapsed)
                            color: Colours.palette.m3onSurfaceVariant
                            font: Tokens.font.label.large
                        }

                        Item {
                            Layout.fillWidth: true
                        }

                        StyledText {
                            text: Music.duration > 0 ? Music.formatTime(Music.duration) : ""
                            color: Colours.palette.m3onSurfaceVariant
                            font: Tokens.font.label.large
                        }
                    }
                }

                Transport {
                    Layout.fillWidth: true
                    size: Math.min(72, root.height * 0.085)
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.medium

                    MaterialIcon {
                        text: Music.mutedOf(Music.player) ? "volume_off" : Music.volumeOf(Music.player) < 40 ? "volume_down" : "volume_up"
                        color: Colours.palette.m3onSurfaceVariant

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Music.setMuted(Music.playerId, !Music.mutedOf(Music.player))
                        }
                    }

                    StyledSlider {
                        id: volume

                        Layout.fillWidth: true
                        implicitHeight: 20
                        from: 0
                        to: 100
                        value: pressed ? value : Music.volumeOf(Music.player)
                        enabled: !!Music.player
                        onMoved: Music.setVolume(Music.playerId, value)
                    }

                    StyledText {
                        Layout.preferredWidth: 28
                        horizontalAlignment: Text.AlignRight
                        text: Math.round(volume.pressed ? volume.value : Music.volumeOf(Music.player))
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.label.large
                    }
                }
            }
        }

        // The tabs
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 1
            Layout.minimumWidth: 0
            visible: !root.narrow
            spacing: Tokens.spacing.medium

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                Repeater {
                    model: root.tabs

                    StyledRect {
                        id: tab

                        required property var modelData
                        readonly property bool active: root.panel === modelData.key

                        implicitWidth: tabLabel.implicitWidth + Tokens.padding.large * 2
                        implicitHeight: 40
                        radius: Tokens.rounding.full
                        color: active ? Colours.palette.m3secondaryContainer : "transparent"

                        StateLayer {
                            radius: parent.radius
                            color: Colours.palette.m3onSecondaryContainer
                            onClicked: Nav.showPanel(tab.modelData.key)
                        }

                        StyledText {
                            id: tabLabel

                            anchors.centerIn: parent
                            text: tab.modelData.label
                            color: tab.active ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurfaceVariant
                            font.family: Tokens.font.label.large.family
                            font.pointSize: Tokens.font.title.small.pointSize
                            font.weight: Font.DemiBold
                        }
                    }
                }

                Item {
                    Layout.fillWidth: true
                }

                IconButton {
                    id: moreButton

                    type: IconButton.Text
                    icon: "more_vert"
                    onClicked: Nav.actions("", Actions.more(), moreButton, 0, height)
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Lyrics {
                    anchors.fill: parent
                    visible: root.panel === "lyrics"
                }

                QueueList {
                    anchors.fill: parent
                    visible: root.panel === "queue"
                }

                DjTranscript {
                    anchors.fill: parent
                    visible: root.panel === "dj"
                }

                TrackAbout {
                    anchors.fill: parent
                    visible: root.panel === "about"
                }
            }

            // The queue's options; they wrap where there's no room
            Flow {
                Layout.fillWidth: true
                Layout.preferredWidth: 0
                spacing: Tokens.spacing.small

                Chip {
                    icon: "autoplay"
                    text: Tr.tr("Autoplay")
                    checked: !!Music.queue?.autoplay_enabled
                    onClicked: Music.setAutoplay(!Music.queue?.autoplay_enabled)
                }

                Chip {
                    icon: "join"
                    text: Tr.tr("Crossfade")
                    checked: !!Music.queue?.crossfade_enabled
                    onClicked: Music.setCrossfade(!Music.queue?.crossfade_enabled)
                }

                Chip {
                    id: sleepChip

                    property int tick

                    visible: Music.schema >= 34
                    icon: "bedtime"
                    text: {
                        tick;
                        return Music.sleepAt ? Tr.tr("Sleep · %1 min").arg(Actions.minutesLeft()) : Tr.tr("Sleep timer");
                    }
                    checked: Music.sleepAt > 0
                    onClicked: {
                        Music.refreshSleep();
                        Nav.actions(Tr.tr("Stop playing after"), Actions.sleep(), sleepChip, 0, -8);
                    }

                    Timer {
                        running: Music.sleepAt > 0
                        repeat: true
                        interval: 30000
                        onTriggered: {
                            sleepChip.tick++;
                            if (Music.sleepAt && Music.sleepAt < Date.now() / 1000)
                                Music.refreshSleep();
                        }
                    }
                }

                Chip {
                    id: djChip

                    maxTextWidth: 200

                    visible: Music.aiAvailable
                    icon: "auto_awesome"
                    text: Music.dj ? Tr.tr("DJ · %1").arg(Music.dj.name) : Tr.tr("Add AI DJ")
                    tonal: true
                    checked: !!Music.dj
                    trailing: true
                    onClicked: Nav.actions(Tr.tr("AI DJ for this player"), Actions.dj(), djChip, 0, -8)
                }
            }
        }
    }
}
