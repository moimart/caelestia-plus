import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services

// A track in a list: its number or picture, name, artists and album, length,
// and a heart. Click plays it (and what follows it in the list).
Item {
    id: root

    required property var item
    // Shown instead of the picture (an album's track numbers)
    property int number: -1
    property bool showAlbum: true
    readonly property bool current: !!Music.currentMedia && Music.currentMedia.uri === item?.uri
    property bool favorite: !!item?.favorite

    signal activated

    implicitHeight: 60

    StateLayer {
        anchors.fill: parent
        radius: Tokens.rounding.medium
        color: Colours.palette.m3onSurface
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: event => {
            if (event.button === Qt.RightButton)
                Nav.menu(root.item, this, event.x, event.y);
            else
                root.activated();
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Tokens.padding.small
        anchors.rightMargin: Tokens.padding.small
        spacing: Tokens.spacing.medium

        Item {
            implicitWidth: 44
            implicitHeight: 44

            Artwork {
                anchors.fill: parent
                visible: root.number < 0
                item: root.item
                size: 88
                radius: Tokens.rounding.small
            }

            StyledText {
                anchors.centerIn: parent
                visible: root.number >= 0 && !root.current
                text: root.number
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.title.small
            }

            // Playing now
            StyledRect {
                anchors.fill: parent
                visible: root.current
                radius: root.number < 0 ? Tokens.rounding.small : Tokens.rounding.full
                color: Qt.alpha(Colours.palette.m3primary, root.number < 0 ? 0.75 : 0.15)

                MaterialIcon {
                    anchors.centerIn: parent
                    text: Music.playing ? "graphic_eq" : "pause"
                    color: root.number < 0 ? Colours.palette.m3onPrimary : Colours.palette.m3primary
                    font: Tokens.font.icon.medium
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            StyledText {
                Layout.fillWidth: true
                text: root.item?.name ?? ""
                elide: Text.ElideRight
                color: root.current ? Colours.palette.m3primary : Colours.palette.m3onSurface
                font: Tokens.font.body.large
            }

            StyledText {
                Layout.fillWidth: true
                text: {
                    const parts = [Music.artists(root.item)];
                    if (root.showAlbum && root.item?.album?.name)
                        parts.push(root.item.album.name);
                    return parts.filter(x => x).join(" · ");
                }
                elide: Text.ElideRight
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.small
            }
        }

        IconButton {
            type: IconButton.Text
            icon: "favorite"
            label.fill: root.favorite ? 1 : 0
            label.color: root.favorite ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
            onClicked: {
                const to = !root.favorite;
                root.favorite = to;
                Music.setFavorite(root.item, to, (r, error) => {
                    if (error)
                        root.favorite = !to;
                });
            }
        }

        StyledText {
            Layout.minimumWidth: 44
            horizontalAlignment: Text.AlignRight
            text: root.item?.duration ? Music.formatTime(root.item.duration) : ""
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.small
        }

        IconButton {
            type: IconButton.Text
            icon: "more_vert"
            onClicked: Nav.menu(root.item, this, width / 2, height / 2)
        }
    }
}
