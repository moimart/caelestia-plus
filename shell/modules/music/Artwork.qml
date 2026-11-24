import QtQuick
import Caelestia.Config
import qs.components
import qs.components.images
import qs.services

// An item's picture, rounded, with an icon for its kind until (or unless) it loads
ClipRect {
    id: root

    // A media item, a queue item, or an image URL
    property var item
    property int size: 256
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
        default:
            return "music_note";
        }
    }
    readonly property bool loaded: image.status === Image.Ready

    radius: Tokens.rounding.medium

    StyledRect {
        anchors.fill: parent
        color: Colours.palette.m3surfaceContainerHighest

        MaterialIcon {
            anchors.centerIn: parent
            visible: !root.loaded
            text: root.icon
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.icon.size(Math.max(12, Math.min(root.width, root.height) * 0.22)).build()
        }
    }

    FadeImage {
        id: image

        anchors.fill: parent
        source: Music.imageUrl(root.item, root.size)
    }
}
