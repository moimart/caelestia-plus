import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services

// A small pill with an icon and a word, outlined when off and filled when on:
// Now Playing's Autoplay, Crossfade, Sleep timer and DJ
StyledRect {
    id: root

    property string icon
    property string text
    property bool checked
    property bool trailing
    property bool tonal
    property real maxTextWidth: 260

    signal clicked

    implicitWidth: row.implicitWidth + Tokens.padding.medium * 2
    implicitHeight: 34
    radius: Tokens.rounding.full
    color: checked || tonal ? Colours.palette.m3secondaryContainer : "transparent"
    border.width: checked || tonal ? 0 : 1
    border.color: Colours.palette.m3outlineVariant

    StateLayer {
        radius: parent.radius
        color: Colours.palette.m3onSecondaryContainer
        onClicked: root.clicked()
    }

    RowLayout {
        id: row

        anchors.centerIn: parent
        spacing: Tokens.spacing.small

        MaterialIcon {
            visible: root.icon !== ""
            text: root.icon
            fill: root.checked ? 1 : 0
            color: root.checked ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurfaceVariant
            font: Tokens.font.icon.small
        }

        StyledText {
            Layout.maximumWidth: root.maxTextWidth
            text: root.text
            elide: Text.ElideRight
            color: root.checked || root.tonal ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurfaceVariant
            font: Tokens.font.label.large
        }

        MaterialIcon {
            visible: root.trailing
            text: "expand_more"
            color: Colours.palette.m3onSecondaryContainer
            font: Tokens.font.icon.small
        }
    }
}
