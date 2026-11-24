pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.containers
import qs.components.controls
import qs.services

// What the AI DJ has said on this queue, the latest first, with the breaks
// coming up and the one on air marked
Item {
    id: root

    // How many earlier breaks to show
    property int earlier: 6
    readonly property int currentIndex: {
        const id = Music.current?.queue_item_id;
        const i = id ? Music.queueItems.findIndex(x => x.queue_item_id === id) : -1;
        return i >= 0 ? i : Music.queueItems.length;
    }
    readonly property var breaks: {
        const segs = [];
        Music.queueItems.forEach((it, i) => {
            const s = Music.djSegment(it);
            if (s && s.text)
                segs.push(Object.assign({
                    index: i
                }, s));
        });
        const past = segs.filter(s => s.index <= currentIndex).slice(-earlier).reverse();
        const next = segs.filter(s => s.index > currentIndex).slice(0, 2).reverse();
        return next.concat(past);
    }

    StyledListView {
        id: list

        anchors.fill: parent
        clip: true
        spacing: 3
        model: root.breaks

        delegate: DjBreak {
            required property var modelData

            width: list.width
            segment: modelData
            when: modelData.index === root.currentIndex ? Tr.tr("ON AIR") : modelData.index > root.currentIndex ? Tr.tr("UP NEXT") : Tr.tr("EARLIER")
            onAir: modelData.index === root.currentIndex
        }

        StyledScrollBar.vertical: StyledScrollBar {
            flickable: list
        }
    }

    StyledText {
        anchors.centerIn: parent
        visible: root.breaks.length === 0
        text: Music.dj ? Tr.tr("No DJ breaks in this queue yet") : Tr.tr("No AI DJ on this player: add one below")
        color: Colours.palette.m3onSurfaceVariant
    }
}
