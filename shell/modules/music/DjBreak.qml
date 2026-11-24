import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services

// One thing the AI DJ said: when, what kind of break, who, and the words
StyledRect {
    id: root

    // { name, host, text }
    property var segment
    property string when
    property bool onAir

    implicitHeight: row.implicitHeight + Tokens.padding.medium * 2
    radius: Tokens.rounding.medium
    color: onAir ? Colours.palette.m3primaryContainer : Colours.tPalette.m3surfaceContainer

    RowLayout {
        id: row

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.large

        MaterialIcon {
            text: "auto_awesome"
            fill: root.onAir ? 1 : 0
            color: root.onAir ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurfaceVariant
            font: Tokens.font.icon.medium
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            StyledText {
                Layout.fillWidth: true
                text: [root.when, root.segment?.name ?? "", Music.hostName(root.segment?.host ?? "")].filter(x => x).join(" · ").toUpperCase()
                elide: Text.ElideRight
                color: root.onAir ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurfaceVariant
                font.family: Tokens.font.label.medium.family
                font.pointSize: Tokens.font.label.medium.pointSize
                font.weight: Font.Bold
                font.letterSpacing: 1.2
            }

            StyledText {
                Layout.fillWidth: true
                text: root.segment?.text ?? ""
                wrapMode: Text.Wrap
                color: root.onAir ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface
                font: Tokens.font.body.medium
            }
        }
    }
}
