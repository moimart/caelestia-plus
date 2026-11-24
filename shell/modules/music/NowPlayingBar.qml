import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services

// Along the bottom: what's playing, the controls, where it plays and how loud.
// Click the track to open Now Playing.
StyledRect {
    id: root

    readonly property var media: Music.currentMedia
    readonly property bool wide: width > 980

    implicitHeight: 88
    radius: Tokens.rounding.extraLarge
    color: Colours.layer(Colours.palette.m3surfaceContainer, 2)

    // How far through
    StyledSlider {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: Tokens.rounding.extraLarge
        anchors.rightMargin: Tokens.rounding.extraLarge
        anchors.topMargin: -height / 2
        from: 0
        to: Math.max(1, Music.duration)
        value: pressed ? value : Music.elapsed
        enabled: Music.duration > 0
        opacity: Music.duration > 0 ? 1 : 0
        onMoved: Music.seek(value)
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Tokens.padding.medium
        anchors.rightMargin: Tokens.padding.large
        spacing: Tokens.spacing.large

        // The track
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 3

            StateLayer {
                anchors.fill: parent
                anchors.margins: Tokens.padding.small
                radius: Tokens.rounding.large
                color: Colours.palette.m3onSurface
                onClicked: Nav.nowPlaying = true
            }

            RowLayout {
                anchors.fill: parent
                anchors.margins: Tokens.padding.small
                spacing: Tokens.spacing.medium

                Artwork {
                    implicitWidth: 60
                    implicitHeight: 60
                    item: root.media ?? Music.current
                    size: 160
                    radius: Tokens.rounding.medium
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    StyledText {
                        Layout.fillWidth: true
                        text: root.media?.name ?? Music.player?.current_media?.title ?? Tr.tr("Nothing playing")
                        elide: Text.ElideRight
                        font: Tokens.font.title.medium
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: Music.artists(root.media) || (Music.player?.current_media?.artist ?? "")
                        elide: Text.ElideRight
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.body.medium
                    }
                }
            }
        }

        Transport {
            Layout.alignment: Qt.AlignVCenter
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredWidth: 3
            spacing: Tokens.spacing.small

            Item {
                Layout.fillWidth: true
            }

            PlayerChip {}

            VolumeControl {
                visible: root.wide
                Layout.preferredWidth: 160
            }

            IconButton {
                type: IconButton.Text
                icon: "lyrics"
                onClicked: {
                    Nav.panel = "lyrics";
                    Nav.nowPlaying = true;
                }
            }

            IconButton {
                type: IconButton.Text
                icon: "queue_music"
                onClicked: {
                    Nav.panel = "queue";
                    Nav.nowPlaying = true;
                }
            }
        }
    }
}
