import QtQuick
import QtQuick.Layouts
import M3Shapes
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.components.effects
import qs.services

// What's playing, floating over the foot of the pages: the cover, the track
// and where it plays, how far through, and previous, play or pause, next.
// Click it for Now Playing.
Item {
    id: root

    readonly property var media: Music.currentMedia

    implicitWidth: 480
    implicitHeight: 64
    visible: !!Music.current || !!Music.player?.current_media

    Elevation {
        anchors.fill: pill
        radius: pill.radius
        level: 2
    }

    StyledRect {
        id: pill

        anchors.fill: parent
        radius: Tokens.rounding.full
        color: Colours.palette.m3surfaceContainerHigh

        StateLayer {
            radius: parent.radius
            color: Colours.palette.m3onSurface
            onClicked: Nav.nowPlaying = true
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Tokens.padding.small
            anchors.rightMargin: Tokens.padding.small
            spacing: Tokens.spacing.medium

            Artwork {
                implicitWidth: 52
                implicitHeight: 52
                item: root.media ?? Music.current
                size: 160
                shape: MaterialShape.Cookie9Sided
                spin: Music.playing
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    text: root.media?.name ?? Music.player?.current_media?.title ?? Tr.tr("Nothing playing")
                    elide: Text.ElideRight
                    font.family: Tokens.font.title.small.family
                    font.pointSize: Tokens.font.title.small.pointSize
                    font.weight: Font.DemiBold
                }

                StyledText {
                    Layout.fillWidth: true
                    text: [Music.artists(root.media) || (Music.player?.current_media?.artist ?? ""), Music.player?.display_name ?? Music.player?.name ?? ""].filter(x => x).join(" · ")
                    elide: Text.ElideRight
                    color: Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.label.medium
                }

                StyledSlider {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    implicitHeight: 8
                    wavy: Prefs.wavy && Music.playing
                    animateWave: Music.playing
                    from: 0
                    to: Math.max(1, Music.duration)
                    value: pressed ? value : Music.elapsed
                    enabled: Music.duration > 0
                    onMoved: Music.seek(value)
                }
            }

            IconButton {
                type: IconButton.Text
                icon: "skip_previous"
                label.fill: 1
                disabled: !Music.player
                onClicked: Music.previous()
            }

            StyledRect {
                implicitWidth: 60
                implicitHeight: 44
                radius: Tokens.rounding.full
                color: Colours.palette.m3primary

                StateLayer {
                    radius: parent.radius
                    color: Colours.palette.m3onPrimary
                    onClicked: Music.playPause()
                }

                MaterialIcon {
                    anchors.centerIn: parent
                    text: Music.playing ? "pause" : "play_arrow"
                    fill: 1
                    color: Colours.palette.m3onPrimary
                    font: Tokens.font.icon.medium
                }
            }

            IconButton {
                type: IconButton.Text
                icon: "skip_next"
                label.fill: 1
                disabled: !Music.player
                onClicked: Music.next()
            }
        }
    }
}
