pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services

// The queue of the player in view: what played (dimmed), what's playing, and
// what's next. Click to jump there; move or remove items from their buttons.
Item {
    id: root

    readonly property int currentIndex: {
        const id = Music.current?.queue_item_id;
        return id ? Music.queueItems.findIndex(i => i.queue_item_id === id) : -1;
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Tokens.spacing.small

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            StyledText {
                Layout.fillWidth: true
                text: Music.queue?.display_name ? Tr.tr("Queue on %1").arg(Music.queue.display_name) : Tr.tr("Queue")
                elide: Text.ElideRight
                font: Tokens.font.title.medium
            }

            IconButton {
                type: IconButton.Text
                icon: "playlist_add"
                disabled: Music.queueItems.length === 0
                onClicked: saveRow.visible = !saveRow.visible
            }

            IconButton {
                type: IconButton.Text
                icon: "clear_all"
                disabled: Music.queueItems.length === 0
                onClicked: Music.queueCmd("clear")
            }
        }

        // Saving the queue as a playlist
        RowLayout {
            id: saveRow

            Layout.fillWidth: true
            visible: false
            spacing: Tokens.spacing.small

            StyledTextField {
                id: playlistName

                Layout.fillWidth: true
                placeholderText: Tr.tr("New playlist name")
                onAccepted: save.clicked()
            }

            TextButton {
                id: save

                text: Tr.tr("Save")
                padding: Tokens.padding.small
                horizontalPadding: Tokens.padding.medium
                disabled: !playlistName.text.trim()
                onClicked: {
                    Music.queueCmd("save_as_playlist", {
                        name: playlistName.text.trim()
                    });
                    playlistName.text = "";
                    saveRow.visible = false;
                }
            }
        }

        ListView {
            id: view

            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: Music.queueItems
            boundsBehavior: Flickable.StopAtBounds
            currentIndex: root.currentIndex
            highlightRangeMode: ListView.NoHighlightRange
            onCountChanged: Qt.callLater(() => positionViewAtIndex(Math.max(0, root.currentIndex), ListView.Beginning))

            delegate: Item {
                id: row

                required property var modelData
                required property int index
                readonly property bool isCurrent: index === root.currentIndex
                readonly property bool played: root.currentIndex >= 0 && index < root.currentIndex

                width: view.width
                implicitHeight: 56
                opacity: played ? 0.5 : 1

                StateLayer {
                    radius: Tokens.rounding.medium
                    color: Colours.palette.m3onSurface
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: event => {
                        if (event.button === Qt.RightButton)
                            Nav.menu(row.modelData.media_item ?? row.modelData, this, event.x, event.y);
                        else
                            Music.playQueueIndex(row.modelData);
                    }
                }

                StyledRect {
                    anchors.fill: parent
                    visible: row.isCurrent
                    radius: Tokens.rounding.medium
                    color: Qt.alpha(Colours.palette.m3primary, 0.12)
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Tokens.padding.small
                    anchors.rightMargin: Tokens.padding.extraSmall
                    spacing: Tokens.spacing.medium

                    Artwork {
                        implicitWidth: 40
                        implicitHeight: 40
                        item: row.modelData
                        size: 80
                        radius: Tokens.rounding.small
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        StyledText {
                            Layout.fillWidth: true
                            text: row.modelData.media_item?.name ?? row.modelData.name ?? ""
                            elide: Text.ElideRight
                            color: row.isCurrent ? Colours.palette.m3primary : Colours.palette.m3onSurface
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: Music.artists(row.modelData.media_item) || ""
                            elide: Text.ElideRight
                            color: Colours.palette.m3onSurfaceVariant
                            font: Tokens.font.body.small
                        }
                    }

                    IconButton {
                        visible: !row.played && !row.isCurrent && rowHover.hovered
                        type: IconButton.Text
                        icon: "keyboard_arrow_up"
                        onClicked: Music.moveQueueItem(row.modelData, -1)
                    }

                    IconButton {
                        visible: !row.played && !row.isCurrent && rowHover.hovered
                        type: IconButton.Text
                        icon: "keyboard_arrow_down"
                        onClicked: Music.moveQueueItem(row.modelData, 1)
                    }

                    IconButton {
                        visible: !row.isCurrent && rowHover.hovered
                        type: IconButton.Text
                        icon: "close"
                        onClicked: Music.removeQueueItem(row.modelData)
                    }

                    StyledText {
                        visible: !rowHover.hovered
                        text: Music.formatTime(row.modelData.duration)
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.body.small
                    }
                }

                HoverHandler {
                    id: rowHover
                }
            }

            StyledScrollBar.vertical: StyledScrollBar {
                flickable: view
            }
        }
    }

    StyledText {
        anchors.centerIn: parent
        visible: Music.queueItems.length === 0
        text: Tr.tr("The queue is empty")
        color: Colours.palette.m3onSurfaceVariant
    }
}
