import QtQuick
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.services

// An album, artist, playlist or station as a tile: its picture, name and who
// it's by. Click to open it, the round button to play it, right-click for more.
Item {
    id: root

    required property var item
    property real size: 176
    // Opening is left to openRequested
    property bool customOpen
    readonly property bool round: item?.media_type === "artist"
    readonly property string subtitle: {
        switch (item?.media_type) {
        case "artist":
            return Tr.tr("Artist");
        case "playlist":
            return item.owner || Tr.tr("Playlist");
        case "radio":
            return Tr.tr("Radio");
        case "genre":
            return Tr.tr("Genre");
        case "folder":
            return "";
        case "album":
            return [Music.artists(item), item.year].filter(x => x).join(" · ");
        default:
            return Music.artists(item);
        }
    }

    signal openRequested

    implicitWidth: size
    implicitHeight: art.height + Tokens.spacing.small + texts.implicitHeight

    StateLayer {
        anchors.fill: parent
        anchors.margins: -Tokens.padding.small
        radius: Tokens.rounding.large
        color: Colours.palette.m3onSurface
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: event => {
            if (event.button === Qt.RightButton)
                Nav.menu(root.item, this, event.x, event.y);
            else
                root.customOpen ? root.openRequested() : Nav.open(root.item);
        }
    }

    Artwork {
        id: art

        width: root.size
        height: root.size
        item: root.item
        size: root.size * 2
        radius: root.round ? root.size / 2 : root.size * 0.2
    }

    // Play it all
    StyledRect {
        anchors.right: art.right
        anchors.bottom: art.bottom
        anchors.margins: Tokens.padding.small
        implicitWidth: 44
        implicitHeight: 44
        radius: Tokens.rounding.full
        color: Colours.palette.m3primary
        opacity: hover.containsMouse || play.containsMouse ? 1 : 0
        scale: opacity ? 1 : 0.8

        StateLayer {
            id: play

            radius: parent.radius
            color: Colours.palette.m3onPrimary
            onClicked: Music.play(root.item, "replace")
        }

        MaterialIcon {
            anchors.centerIn: parent
            text: "play_arrow"
            fill: 1
            color: Colours.palette.m3onPrimary
            font: Tokens.font.icon.large
        }

        Behavior on opacity {
            Anim {
                type: Anim.FastEffects
            }
        }

        Behavior on scale {
            Anim {
                type: Anim.FastSpatial
            }
        }
    }

    MouseArea {
        id: hover

        anchors.fill: art
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
    }

    Column {
        id: texts

        anchors.top: art.bottom
        anchors.topMargin: Tokens.spacing.small
        width: root.size

        StyledText {
            width: parent.width
            horizontalAlignment: root.round ? Text.AlignHCenter : Text.AlignLeft
            text: root.item?.name ?? ""
            elide: Text.ElideRight
            font.family: Tokens.font.title.small.family
            font.pointSize: Tokens.font.title.small.pointSize
            font.weight: Font.DemiBold
        }

        StyledText {
            width: parent.width
            visible: text !== ""
            horizontalAlignment: root.round ? Text.AlignHCenter : Text.AlignLeft
            text: root.subtitle
            elide: Text.ElideRight
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.small
        }
    }
}
