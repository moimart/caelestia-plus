import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

// The player in view's volume (its group's, when it leads one)
RowLayout {
    id: root

    readonly property var p: Music.player
    readonly property bool group: (p?.group_members ?? []).length > 1
    readonly property real level: group ? (p?.group_volume ?? p?.volume_level ?? 0) : (p?.volume_level ?? 0)

    spacing: Tokens.spacing.small
    enabled: !!p

    IconButton {
        type: IconButton.Text
        icon: root.p?.volume_muted ? "volume_off" : root.level < 35 ? "volume_down" : "volume_up"
        onClicked: Music.setMuted(root.p.player_id, !root.p.volume_muted)
    }

    StyledSlider {
        Layout.fillWidth: true
        implicitHeight: 24
        from: 0
        to: 100
        value: root.level
        onMoved: {
            if (root.group)
                Music.call("players/cmd/group_volume", {
                    player_id: root.p.player_id,
                    volume_level: Math.round(value)
                });
            else
                Music.setVolume(root.p.player_id, value);
        }
    }
}
