pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import M3Shapes
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services

// Up next: the queue of the player in view from the track playing on (what
// already played is above it). The AI DJ's breaks sit between the tracks.
// Click to jump there; play an item next or take it out from its buttons.
Item {
    id: root

    readonly property int currentIndex: {
        const id = Music.current?.queue_item_id;
        return id ? Music.queueItems.findIndex(i => i.queue_item_id === id) : -1;
    }

    ListView {
        id: view

        anchors.fill: parent
        clip: true
        spacing: 3
        model: Music.queueItems
        boundsBehavior: Flickable.StopAtBounds
        onCountChanged: Qt.callLater(() => positionViewAtIndex(Math.max(0, root.currentIndex), ListView.Beginning))

        delegate: StyledRect {
            id: row

            required property var modelData
            required property int index
            readonly property bool isCurrent: index === root.currentIndex
            readonly property bool played: root.currentIndex >= 0 && index < root.currentIndex
            readonly property var segment: Music.djSegment(modelData)

            width: view.width
            implicitHeight: 72
            radius: isCurrent ? Tokens.rounding.extraLarge : Tokens.rounding.medium
            color: isCurrent ? Colours.palette.m3primaryContainer : Colours.tPalette.m3surfaceContainer
            opacity: played ? 0.55 : 1

            StateLayer {
                radius: parent.radius
                color: row.isCurrent ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: event => {
                    if (event.button === Qt.RightButton && !row.segment)
                        Nav.menu(row.modelData.media_item ?? row.modelData, this, event.x, event.y);
                    else
                        Music.playQueueIndex(row.modelData);
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Tokens.padding.medium
                anchors.rightMargin: Tokens.padding.small
                spacing: Tokens.spacing.medium

                Artwork {
                    implicitWidth: 48
                    implicitHeight: 48
                    item: row.segment ? null : row.modelData
                    size: 96
                    radius: Tokens.rounding.small
                    shape: row.segment ? MaterialShape.SoftBurst : -1
                    fill: row.segment ? Colours.palette.m3tertiaryContainer : Colours.palette.m3surfaceContainerHighest
                    iconColour: row.segment ? Colours.palette.m3onTertiaryContainer : Colours.palette.m3onSurfaceVariant
                    icon: row.segment ? "auto_awesome" : "music_note"
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    StyledText {
                        Layout.fillWidth: true
                        text: row.segment ? [row.segment.name, Music.hostName(row.segment.host)].filter(x => x).join(" · ") : (row.modelData.media_item?.name ?? row.modelData.name ?? "")
                        elide: Text.ElideRight
                        color: row.isCurrent ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface
                        font.family: Tokens.font.title.small.family
                        font.pointSize: Tokens.font.title.small.pointSize
                        font.weight: Font.DemiBold
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: row.segment ? (row.segment.text || Tr.tr("Preparing…")) : Music.artists(row.modelData.media_item)
                        elide: Text.ElideRight
                        color: row.isCurrent ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.body.medium
                    }
                }

                StyledText {
                    visible: !row.segment && row.modelData.duration > 0
                    text: Music.formatTime(row.modelData.duration)
                    color: row.isCurrent ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.label.large
                }

                IconButton {
                    type: IconButton.Text
                    icon: "low_priority"
                    label.color: row.isCurrent ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurfaceVariant
                    disabled: row.isCurrent || row.index === root.currentIndex + 1
                    onClicked: Music.playNext(row.modelData, row.index, root.currentIndex)
                }

                IconButton {
                    type: IconButton.Text
                    icon: "delete"
                    label.color: row.isCurrent ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurfaceVariant
                    disabled: row.isCurrent
                    onClicked: Music.removeQueueItem(row.modelData)
                }
            }
        }

        Connections {
            function onCurrentIndexChanged(): void {
                if (!view.moving)
                    view.positionViewAtIndex(Math.max(0, root.currentIndex), ListView.Beginning);
            }

            target: root
        }

        StyledScrollBar.vertical: StyledScrollBar {
            flickable: view
        }
    }

    StyledText {
        anchors.centerIn: parent
        visible: Music.queueItems.length === 0
        text: Tr.tr("The queue is empty")
        color: Colours.palette.m3onSurfaceVariant
    }
}
