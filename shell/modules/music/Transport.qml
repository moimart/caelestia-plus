import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services

// Shuffle at one end and repeat at the other; between them previous, play or
// pause, and next, joined as one group with play or pause the big one
RowLayout {
    id: root

    // Size of the play button's height
    property real size: 72

    spacing: Tokens.spacing.small

    Round {
        icon: "shuffle"
        on: !!Music.queue?.shuffle_enabled
        onClicked: Music.setShuffle(!Music.queue?.shuffle_enabled)
    }

    Item {
        Layout.fillWidth: true
    }

    RowLayout {
        spacing: 3

        Joined {
            icon: "skip_previous"
            leftEnd: true
            onClicked: Music.previous()
        }

        StyledRect {
            implicitWidth: root.size * 1.55
            implicitHeight: root.size
            radius: Music.playing ? height / 2 : Tokens.rounding.large
            color: Colours.palette.m3primary
            opacity: Music.player ? 1 : 0.5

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
                font: Tokens.font.icon.size(root.size * 0.48).build()
            }

            Behavior on radius {
                Anim {
                    type: Anim.FastSpatial
                }
            }
        }

        Joined {
            icon: "skip_next"
            onClicked: Music.next()
        }
    }

    Item {
        Layout.fillWidth: true
    }

    Round {
        icon: Music.queue?.repeat_mode === "one" ? "repeat_one" : "repeat"
        on: (Music.queue?.repeat_mode ?? "off") !== "off"
        onClicked: Music.cycleRepeat()
    }

    component Round: StyledRect {
        id: round

        property string icon
        property bool on

        signal clicked

        implicitWidth: root.size * 0.55
        implicitHeight: implicitWidth
        radius: Tokens.rounding.full
        color: on ? Colours.palette.m3secondaryContainer : Qt.alpha(Colours.palette.m3onSurface, 0.06)

        StateLayer {
            radius: parent.radius
            color: Colours.palette.m3onSurface
            onClicked: round.clicked()
        }

        MaterialIcon {
            anchors.centerIn: parent
            text: round.icon
            color: round.on ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurfaceVariant
            font: Tokens.font.icon.size(root.size * 0.3).build()
        }
    }

    component Joined: StyledRect {
        id: joined

        property string icon
        property bool leftEnd

        signal clicked

        implicitWidth: root.size * 0.75
        implicitHeight: root.size * 0.75
        topLeftRadius: leftEnd ? height / 2 : Tokens.rounding.small
        bottomLeftRadius: leftEnd ? height / 2 : Tokens.rounding.small
        topRightRadius: leftEnd ? Tokens.rounding.small : height / 2
        bottomRightRadius: leftEnd ? Tokens.rounding.small : height / 2
        color: Colours.palette.m3secondaryContainer
        opacity: Music.player ? 1 : 0.5

        StateLayer {
            radius: Tokens.rounding.small
            color: Colours.palette.m3onSecondaryContainer
            onClicked: joined.clicked()
        }

        MaterialIcon {
            anchors.centerIn: parent
            text: joined.icon
            fill: 1
            color: Colours.palette.m3onSecondaryContainer
            font: Tokens.font.icon.size(root.size * 0.36).build()
        }
    }
}
