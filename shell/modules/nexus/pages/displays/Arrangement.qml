pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.services
import "arrange.js" as Arrange

// The displays as they sit on the desktop, scaled down. Click one to select
// it; drag one to move it: it snaps against the edge of another, so the
// pointer can always cross between them, like macOS's arrangement.
//
// With Displays.physicalView, at their real sizes instead (what they report,
// or the diagonal set in Settings): a display dropped against another's edge
// goes against it on the desktop too, as far along it.
Item {
    id: root

    property string selected

    // Displays that take part in the layout: on, and not mirroring another
    readonly property var placed: Displays.monitors.filter(m => !m.disabled && (!m.mirrorOf || m.mirrorOf === "none"))
    // On the desktop, in its pixels, with each one's real size in mm (pw, ph)
    readonly property var rects: placed.map(m => {
        const size = Displays.logicalSize(m);
        const real = Displays.physicalSize(m);
        return {
            name: m.name,
            x: m.x,
            y: m.y,
            width: size.width,
            height: size.height,
            pw: real ? real.width : 0,
            ph: real ? real.height : 0,
            m: m
        };
    })
    // Desktop pixels per mm of the largest display that knows its size, so
    // the real-size layout is about as big; one that doesn't know is taken
    // to be as dense
    readonly property real perMm: {
        const known = rects.filter(r => r.pw > 0);
        if (known.length === 0)
            return 1;
        const big = known.reduce((a, b) => b.width * b.height > a.width * a.height ? b : a);
        return big.width / big.pw;
    }
    // Each where it was dropped at real size, if it hasn't moved on the
    // desktop since; else placed from the desktop layout
    readonly property var physicalMap: {
        const map = Arrange.physical(rects.map(r => Object.assign({}, r, r.pw > 0 ? {} : {
                pw: r.width / perMm,
                ph: r.height / perMm
            })), perMm);
        for (const r of rects) {
            const st = Displays.saved[r.name]?.physical;
            if (st && st.from === `${r.x}x${r.y}`) {
                map[r.name].x = st.x * perMm;
                map[r.name].y = st.y * perMm;
            }
        }
        return map;
    }
    // What's drawn and dragged: the desktop layout, or the real-size one
    readonly property var shown: Displays.physicalView ? rects.map(r => Object.assign({}, r, physicalMap[r.name])) : rects
    readonly property rect bounds: {
        if (shown.length === 0)
            return Qt.rect(0, 0, 1, 1);
        const x0 = Math.min(...shown.map(r => r.x)), y0 = Math.min(...shown.map(r => r.y));
        const x1 = Math.max(...shown.map(r => r.x + r.width)), y1 = Math.max(...shown.map(r => r.y + r.height));
        return Qt.rect(x0, y0, x1 - x0, y1 - y0);
    }
    // The layout with room around it to drag a display to any side
    readonly property real room: Math.max(bounds.width, bounds.height) * 0.15
    readonly property rect view: Qt.rect(bounds.x - room, bounds.y - room, bounds.width + room * 2, bounds.height + room * 2)
    readonly property real pad: Tokens.padding.large
    readonly property real factor: Math.min((width - pad * 2) / view.width, (height - pad * 2) / view.height)
    readonly property point origin: Qt.point((width - view.width * factor) / 2, (height - view.height * factor) / 2)

    // Displays the pointer can't get to from the one you're on
    readonly property var isolated: Arrange.unreachable(rects, Hypr.focusedMonitor?.name ?? "")

    // While dragging: the display, and where it would land (desktop pixels)
    property string dragging
    property point landing

    signal picked(name: string)

    function toCanvas(x: real, y: real): point {
        return Qt.point(origin.x + (x - view.x) * factor, origin.y + (y - view.y) * factor);
    }

    function toDesktop(x: real, y: real): point {
        return Qt.point(view.x + (x - origin.x) / factor, view.y + (y - origin.y) / factor);
    }

    // Where a display dropped at (x, y), in desktop pixels, ends up
    // (arrange.js): flush against an edge within 24 px on screen, lined up
    // within 10; further away, where you dropped it
    function snap(name: string, x: real, y: real): point {
        // At real sizes it stays where it's dropped
        if (Displays.physicalView)
            return Qt.point(x, y);
        const p = Arrange.snap(shown, name, x, y, 24 / factor, 10 / factor);
        return Qt.point(p.x, p.y);
    }

    // As tall as the layout's shape needs (stacked displays get more room),
    // within reason; more displays just get smaller
    implicitHeight: Math.max(200, Math.min(440, (width - pad * 2) * view.height / view.width + pad * 2))

    // Where the dragged display will land
    StyledRect {
        readonly property var me: root.shown.find(r => r.name === root.dragging) ?? null
        readonly property point at: root.toCanvas(root.landing.x, root.landing.y)

        visible: !!me
        x: at.x
        y: at.y
        width: (me?.width ?? 0) * root.factor
        height: (me?.height ?? 0) * root.factor
        radius: Tokens.rounding.small
        color: "transparent"
        border.width: 2
        border.color: Colours.palette.m3primary
        opacity: 0.8
    }

    Repeater {
        model: root.shown

        StyledRect {
            id: screenRect

            required property var modelData
            readonly property bool isSelected: root.selected === modelData.name
            readonly property point home: root.toCanvas(modelData.x, modelData.y)

            function landingFor(): point {
                const d = root.toDesktop(x, y);
                return root.snap(modelData.name, d.x, d.y);
            }

            x: home.x
            y: home.y
            width: Math.max(8, modelData.width * root.factor)
            height: Math.max(8, modelData.height * root.factor)
            z: mover.drag.active ? 2 : (isSelected ? 1 : 0)
            radius: Tokens.rounding.small
            color: isSelected ? Colours.palette.m3primaryContainer : Colours.palette.m3surfaceContainerHighest
            border.width: isSelected ? 2 : 0
            border.color: Colours.palette.m3primary
            opacity: mover.drag.active ? 0.85 : 1

            onXChanged: {
                if (mover.drag.active)
                    root.landing = landingFor();
            }
            onYChanged: {
                if (mover.drag.active)
                    root.landing = landingFor();
            }

            Column {
                anchors.centerIn: parent
                width: parent.width - Tokens.padding.small * 2
                spacing: 0

                StyledText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: screenRect.modelData.name
                    color: screenRect.isSelected ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface
                    font: screenRect.height > 36 ? Tokens.font.label.large : Tokens.font.label.small
                    elide: Text.ElideRight
                }

                StyledText {
                    width: parent.width
                    visible: screenRect.height > 48
                    horizontalAlignment: Text.AlignHCenter
                    text: {
                        const m = screenRect.modelData.m;
                        const inches = Displays.diagonal(m);
                        return Displays.physicalView ? (inches > 0 ? `${inches}″` : Tr.tr("size unknown")) : `${m.width} × ${m.height}`;
                    }
                    color: screenRect.isSelected ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.label.small
                    elide: Text.ElideRight
                }
            }

            MouseArea {
                id: mover

                anchors.fill: parent
                cursorShape: root.shown.length > 1 ? (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.PointingHandCursor
                drag.target: root.shown.length > 1 ? screenRect : null
                drag.threshold: 4
                // Kept inside the canvas
                drag.minimumX: 0
                drag.minimumY: 0
                drag.maximumX: root.width - screenRect.width
                drag.maximumY: root.height - screenRect.height
                drag.onActiveChanged: {
                    if (drag.active) {
                        root.landing = screenRect.landingFor();
                        root.dragging = screenRect.modelData.name;
                    }
                }
                onPressed: root.picked(screenRect.modelData.name)
                onReleased: {
                    if (root.dragging !== screenRect.modelData.name)
                        return;
                    const p = screenRect.landingFor();
                    root.dragging = "";
                    if (Math.round(p.x) === Math.round(screenRect.modelData.x) && Math.round(p.y) === Math.round(screenRect.modelData.y)) {
                        screenRect.x = Qt.binding(() => screenRect.home.x);
                        screenRect.y = Qt.binding(() => screenRect.home.y);
                        return;
                    }
                    // Sit where it lands until Hyprland reports the new layout
                    const at = root.toCanvas(p.x, p.y);
                    screenRect.x = at.x;
                    screenRect.y = at.y;
                    // At real sizes: where that puts it on the desktop, and
                    // where it was dropped, to draw it there
                    const name = screenRect.modelData.name;
                    const desk = Displays.physicalView ? Arrange.fromPhysical(root.rects, root.physicalMap, name, p.x, p.y) : p;
                    const pos = `${Math.round(desk.x)}x${Math.round(desk.y)}`;
                    Displays.arrange(name, pos);
                    if (Displays.physicalView)
                        Displays.setPhysical(name, {
                            x: p.x / root.perMm,
                            y: p.y / root.perMm,
                            from: pos
                        });
                }
            }
        }
    }

    StyledText {
        anchors.centerIn: parent
        visible: root.shown.length === 0
        text: Tr.tr("No displays")
        color: Colours.palette.m3onSurfaceVariant
    }
}
