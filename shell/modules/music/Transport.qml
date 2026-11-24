import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

// Shuffle, previous, play or pause, next, repeat
RowLayout {
    id: root

    property bool large

    spacing: large ? Tokens.spacing.large : Tokens.spacing.small

    IconButton {
        type: IconButton.Text
        icon: "shuffle"
        isToggle: true
        checked: !!Music.queue?.shuffle_enabled
        disabled: !Music.queue
        onClicked: Music.setShuffle(!Music.queue?.shuffle_enabled)
    }

    IconButton {
        type: IconButton.Text
        icon: "skip_previous"
        label.fill: 1
        font: root.large ? Tokens.font.icon.large : Tokens.font.icon.medium
        disabled: !Music.player
        onClicked: Music.previous()
    }

    IconButton {
        type: IconButton.Filled
        icon: Music.playing ? "pause" : "play_arrow"
        label.fill: 1
        isRound: !Music.playing
        font: root.large ? Tokens.font.icon.extraLarge : Tokens.font.icon.large
        padding: root.large ? Tokens.padding.large : Tokens.padding.small
        horizontalPadding: root.large ? Tokens.padding.extraLarge : Tokens.padding.medium
        disabled: !Music.player
        onClicked: Music.playPause()
    }

    IconButton {
        type: IconButton.Text
        icon: "skip_next"
        label.fill: 1
        font: root.large ? Tokens.font.icon.large : Tokens.font.icon.medium
        disabled: !Music.player
        onClicked: Music.next()
    }

    IconButton {
        type: IconButton.Text
        icon: Music.queue?.repeat_mode === "one" ? "repeat_one" : "repeat"
        isToggle: true
        checked: (Music.queue?.repeat_mode ?? "off") !== "off"
        disabled: !Music.queue
        onClicked: Music.cycleRepeat()
    }
}
