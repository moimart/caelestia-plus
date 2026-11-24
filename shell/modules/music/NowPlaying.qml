pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services

// Now Playing, over everything: the cover big on its own blurred colours, the
// track, its progress and controls; the queue or the lyrics beside it
Item {
    id: root

    readonly property var media: Music.currentMedia
    readonly property var art: media ?? Music.current

    StyledRect {
        anchors.fill: parent
        color: Colours.palette.m3surfaceContainerLow
    }

    // The cover, blurred, for colour
    Image {
        id: backdrop

        anchors.fill: parent
        source: Music.imageUrl(root.art, 256)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        visible: false
    }

    MultiEffect {
        anchors.fill: parent
        source: backdrop
        blurEnabled: true
        blur: 1
        blurMax: 64
        saturation: 0.2
        opacity: backdrop.status === Image.Ready ? 0.45 : 0

        Behavior on opacity {
            Anim {
                type: Anim.SlowEffects
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.extraLarge
        spacing: Tokens.spacing.extraLarge * 2

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 3
            spacing: Tokens.spacing.large

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Artwork {
                    readonly property real side: Math.min(parent.width, parent.height)

                    anchors.centerIn: parent
                    width: side
                    height: side
                    item: root.art
                    size: 1024
                    radius: Tokens.rounding.extraLarge * 1.5
                    scale: Music.playing ? 1 : 0.92

                    Behavior on scale {
                        Anim {
                            type: Anim.DefaultSpatial
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                StyledText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: root.media?.name ?? Music.player?.current_media?.title ?? Tr.tr("Nothing playing")
                    elide: Text.ElideRight
                    font.family: Tokens.font.headline.medium.family
                    font.pointSize: Tokens.font.headline.medium.pointSize
                    font.weight: Font.DemiBold
                }

                StyledText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: [Music.artists(root.media) || (Music.player?.current_media?.artist ?? ""), root.media?.album?.name ?? ""].filter(x => x).join(" · ")
                    elide: Text.ElideRight
                    color: Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.title.medium

                    MouseArea {
                        anchors.fill: parent
                        enabled: !!root.media?.artists?.[0]?.uri
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: Nav.open(root.media.artists[0])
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
                    wavy: Music.playing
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
                        font: Tokens.font.body.small
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    StyledText {
                        text: Music.duration > 0 ? Music.formatTime(Music.duration) : ""
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.body.small
                    }
                }
            }

            Transport {
                Layout.alignment: Qt.AlignHCenter
                large: true
            }

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                Layout.maximumWidth: 420
                spacing: Tokens.spacing.medium

                PlayerChip {}

                VolumeControl {
                    Layout.preferredWidth: 200
                }
            }
        }

        // The queue or the lyrics
        StyledRect {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 2
            Layout.maximumWidth: 520
            radius: Tokens.rounding.extraLarge
            color: Qt.alpha(Colours.palette.m3surfaceContainer, 0.7)

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Tokens.padding.large
                spacing: Tokens.spacing.medium

                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: Tokens.spacing.small

                    IconTextButton {
                        type: Nav.panel === "queue" ? IconTextButton.Filled : IconTextButton.Tonal
                        icon: "queue_music"
                        text: Tr.tr("Up next")
                        padding: Tokens.padding.small
                        horizontalPadding: Tokens.padding.medium
                        onClicked: Nav.panel = "queue"
                    }

                    IconTextButton {
                        type: Nav.panel === "lyrics" ? IconTextButton.Filled : IconTextButton.Tonal
                        icon: "lyrics"
                        text: Tr.tr("Lyrics")
                        padding: Tokens.padding.small
                        horizontalPadding: Tokens.padding.medium
                        onClicked: Nav.panel = "lyrics"
                    }
                }

                QueueList {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: Nav.panel === "queue"
                }

                Lyrics {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: Nav.panel === "lyrics"
                }
            }
        }
    }

    IconButton {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: Tokens.padding.large
        type: IconButton.Tonal
        icon: "keyboard_arrow_down"
        onClicked: Nav.nowPlaying = false
    }
}
