pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

// A titled row of tiles that scrolls sideways
ColumnLayout {
    id: root

    property string title
    property var items: []
    property real tileSize: 168

    visible: items.length > 0
    spacing: Tokens.spacing.medium

    RowLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.small

        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.small
            text: root.title
            elide: Text.ElideRight
            font: Tokens.font.title.large
        }

        IconButton {
            type: IconButton.Text
            icon: "chevron_left"
            disabled: view.atXBeginning
            onClicked: view.page(-1)
        }

        IconButton {
            type: IconButton.Text
            icon: "chevron_right"
            disabled: view.atXEnd
            onClicked: view.page(1)
        }
    }

    ListView {
        id: view

        // A screenful left or right
        function page(dir: int): void {
            const min = originX - leftMargin;
            const max = originX + contentWidth - width + rightMargin;
            contentX = Math.max(min, Math.min(max, contentX + dir * width * 0.8));
        }

        Layout.fillWidth: true
        implicitHeight: root.tileSize + 64
        orientation: ListView.Horizontal
        spacing: Tokens.spacing.large
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        leftMargin: Tokens.padding.small
        rightMargin: Tokens.padding.small
        model: root.items

        delegate: MediaCard {
            required property var modelData

            item: modelData
            size: root.tileSize
        }

        Behavior on contentX {
            enabled: !view.moving

            Anim {
                type: Anim.DefaultSpatial
            }
        }
    }
}
