import QtQuick
import M3Shapes
import Caelestia.Config
import qs.components
import qs.components.effects
import qs.components.images
import qs.services

// An item's picture with an icon for its kind until (or unless) it loads:
// rounded, or cut to one of Material's shapes (a cookie, a burst) that can
// turn slowly
Item {
    id: root

    // A media item, a queue item, or an image URL
    property var item
    property int size: 256
    property real radius: Tokens.rounding.medium
    // A MaterialShape shape, or -1 for a rounded square
    property int shape: -1
    // Turns while true
    property bool spin
    property color fill: Colours.palette.m3surfaceContainerHighest
    property color iconColour: Colours.palette.m3onSurfaceVariant
    property string icon: {
        switch (item?.media_type ?? item?.media_item?.media_type) {
        case "artist":
            return "person";
        case "playlist":
            return "queue_music";
        case "radio":
            return "radio";
        case "podcast":
        case "podcast_episode":
            return "podcasts";
        case "audiobook":
            return "menu_book";
        case "album":
            return "album";
        case "genre":
            return "style";
        case "folder":
            return "folder";
        default:
            return "music_note";
        }
    }
    readonly property bool loaded: image.status === Image.Ready
    readonly property bool shaped: shape >= 0

    // The outline the picture is cut to, and its fill until the picture comes
    Item {
        id: outline

        anchors.fill: parent
        visible: root.shaped
        layer.enabled: root.shaped

        MaterialShape {
            anchors.centerIn: parent
            implicitSize: Math.min(root.width, root.height)
            shape: root.shaped ? root.shape : MaterialShape.Circle
            color: root.fill

            RotationAnimation on rotation {
                running: root.shaped && root.spin
                loops: Animation.Infinite
                from: 0
                to: 360
                duration: 40000
            }
        }
    }

    StyledRect {
        anchors.fill: parent
        visible: !root.shaped
        radius: root.radius
        color: root.fill
    }

    MaterialIcon {
        anchors.centerIn: parent
        visible: !root.loaded
        text: root.icon
        color: root.iconColour
        font: Tokens.font.icon.size(Math.max(12, Math.min(root.width, root.height) * 0.3)).build()
    }

    ClipRect {
        anchors.fill: parent
        radius: root.shaped ? 0 : root.radius

        FadeImage {
            id: image

            anchors.fill: parent
            source: Music.imageUrl(root.item, root.size)
            layer.enabled: root.shaped
            layer.effect: Mask {
                maskSource: outline
            }
        }
    }
}
