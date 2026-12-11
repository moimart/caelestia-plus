pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils

// A Home Assistant dial on the desktop: a thermostat's target temperature or a
// speaker's volume, as a ring like the CPU dial's. Drag along the ring, scroll
// over it, or tap − and +; the button under it turns a thermostat on or off and
// mutes a speaker. What each domain's value is, its range and step, and how to
// set it are the Surface Dial's (SurfaceDial.haDomains). A speaker can have
// a power button by its name and, while it's on, its source to pick under the
// ring, each if it supports it.
//
// Settings: instance, entity (climate or media_player), name, maxVolume (%: a
// speaker's dial stops there, its full ring), source, power (bool, speakers),
// background, backgroundOpacity (%)
Item {
    id: root

    property var settings: ({})
    property bool editing

    readonly property string instance: settings.instance ?? ""
    readonly property string entityId: settings.entity ?? ""
    readonly property string domainName: entityId.split(".")[0]
    readonly property var domain: ["climate", "media_player"].includes(domainName) ? SurfaceDial.haDomains[domainName] : null
    readonly property var entity: HomeAssistant.entity(instance, entityId)
    readonly property bool available: !!domain && !!entity && entity.state !== "unavailable" && (domain.available?.(entity) ?? true)
    readonly property bool climate: domainName === "climate"

    // A speaker's top: where its full ring is, and as far as the dial goes
    readonly property int maxVolume: Math.max(5, Math.min(100, settings.maxVolume ?? 100))
    readonly property var range: !available ? [0, 100] : climate ? domain.range(entity) : [0, maxVolume]
    readonly property real step: available ? domain.step(entity) : 1
    readonly property int decimals: step < 1 ? Math.ceil(-Math.log10(step)) : 0
    // Moved here and not yet in Home Assistant: shown instead of its value
    property real pending: NaN
    readonly property real value: !isNaN(pending) ? pending : available ? domain.value(entity) : NaN
    readonly property real fraction: isNaN(value) ? 0 : (value - range[0]) / Math.max(1e-6, range[1] - range[0])

    // On: a thermostat not off, a speaker not muted
    readonly property bool active: climate ? !!entity && entity.state !== "off" : !!entity && !entity.attributes.is_volume_muted
    readonly property color accent: !available || !active ? Colours.palette.m3outline : climate && entity.attributes.hvac_action === "cooling" ? Colours.palette.m3tertiary : climate && entity.attributes.hvac_action === "heating" ? Colours.palette.m3error : Colours.palette.m3primary

    // A speaker's power and source, if it has them and they're wanted
    readonly property int features: entity?.attributes?.supported_features ?? 0
    readonly property bool hasPower: !climate && (settings.power ?? true) && !!entity && entity.state !== "unavailable" && (features & (128 | 256)) !== 0
    readonly property bool poweredOn: !!entity && !["off", "unavailable", "standby"].includes(entity.state)
    readonly property var sources: entity?.attributes?.source_list ?? []
    readonly property bool hasSource: !climate && (settings.source ?? true) && poweredOn && (features & 2048) !== 0 && sources.length > 0

    readonly property string title: settings.name || entity?.attributes?.friendly_name || entityId || Tr.tr("Pick an entity")
    readonly property string icon: climate ? "thermostat" : active ? "volume_up" : "volume_off"
    readonly property string figure: isNaN(value) ? "–" : climate ? `${value.toFixed(decimals)}°` : `${Math.round(value)}%`
    readonly property string detail: {
        if (!entity)
            return entityId ? Tr.tr("Not found") : "";
        if (!available)
            return entity.state === "unavailable" ? Tr.tr("Unavailable") : climate || !poweredOn ? Tr.tr("Off") : Tr.tr("No volume");
        if (climate) {
            // Heating or cooling shows in the ring's colour
            const now = entity.attributes.current_temperature;
            return now !== undefined && now !== null ? Tr.tr("Now %1°").arg(now) : entity.state;
        }
        const playing = entity.attributes.media_title || entity.state;
        // Receivers call the source the title: said once, in the source chip
        return hasSource && playing === entity.attributes.source ? "" : playing;
    }

    readonly property real s: Math.max(0.4, Math.min(width / 220, height / 250))
    readonly property string consumer: `dial-${Math.random().toString(36).slice(2)}`

    function setValue(v: real): void {
        if (!available || editing)
            return;
        const next = Number(Math.max(range[0], Math.min(range[1], Math.round(v / step) * step)).toFixed(decimals));
        if (next === value)
            return;
        pending = next;
        send.restart();
        settle.restart();
    }

    // The pointer's place on the ring: from its start (bottom left) to its
    // end (bottom right), the gap at the bottom going to the nearer end
    function fromPoint(x: real, y: real): void {
        const a = Math.atan2(y - ring.height / 2, x - ring.width / 2) * 180 / Math.PI;
        let rel = (a - 135 + 720) % 360;
        if (rel > 270)
            rel = rel > 315 ? 0 : 270;
        setValue(range[0] + rel / 270 * (range[1] - range[0]));
    }

    function toggle(): void {
        if (!entity || editing)
            return;
        if (climate)
            HomeAssistant.call(instance, "climate", entity.state === "off" ? "turn_on" : "turn_off", {}, {
                entity_id: entityId
            });
        else
            HomeAssistant.call(instance, "media_player", "volume_mute", {
                is_volume_muted: !entity.attributes.is_volume_muted
            }, {
                entity_id: entityId
            });
    }

    function power(): void {
        if (!entity || editing)
            return;
        HomeAssistant.call(instance, "media_player", poweredOn ? "turn_off" : "turn_on", {}, {
            entity_id: entityId
        });
    }

    function selectSource(source: string): void {
        if (!entity || editing || source === entity.attributes.source)
            return;
        HomeAssistant.call(instance, "media_player", "select_source", {
            source: source
        }, {
            entity_id: entityId
        });
    }

    onInstanceChanged: HomeAssistant.watch(consumer, instance, [entityId])
    onEntityIdChanged: HomeAssistant.watch(consumer, instance, [entityId])
    Component.onCompleted: HomeAssistant.watch(consumer, instance, [entityId])
    Component.onDestruction: HomeAssistant.unwatch(consumer, instance)

    // Home Assistant caught up: its own value again
    onEntityChanged: if (!send.running && available && Math.abs(domain.value(entity) - pending) < step / 2)
        pending = NaN

    implicitWidth: 220
    implicitHeight: 250

    // Once the moving stops, to Home Assistant
    Timer {
        id: send

        interval: 350
        onTriggered: {
            if (isNaN(root.pending) || !root.available)
                return;
            const call = root.domain.set(root.entity, root.pending);
            HomeAssistant.call(root.instance, root.domainName, call[0], call[1], {
                entity_id: root.entityId
            });
        }
    }

    // It never answered: back to what it says
    Timer {
        id: settle

        interval: 4000
        onTriggered: root.pending = NaN
    }

    StyledRect {
        anchors.fill: parent
        visible: root.settings.background ?? true
        radius: Tokens.rounding.extraLarge * root.s
        color: Colours.palette.m3surfaceContainer
        opacity: (root.settings.backgroundOpacity ?? 85) / 100
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.large * root.s
        spacing: Tokens.spacing.small * root.s

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.maximumWidth: parent.width
            spacing: Tokens.spacing.small * root.s

            MaterialIcon {
                text: root.icon
                fill: 1
                color: root.accent
                fontStyle: Tokens.font.icon.builders.medium.scale(root.s).build()
            }

            StyledText {
                Layout.fillWidth: true
                text: root.title
                elide: Text.ElideRight
                font: Tokens.font.title.builders.medium.scale(root.s).build()
                color: Colours.palette.m3onSurface
            }

            DialButton {
                visible: root.hasPower
                small: true
                icon: "power_settings_new"
                lit: root.poweredOn
                onClicked: root.power()
            }
        }

        CircularProgress {
            id: ring

            Layout.alignment: Qt.AlignHCenter
            Layout.fillHeight: true
            Layout.preferredWidth: height
            startAngle: -225
            sweepAngle: 270
            strokeWidth: Tokens.padding.small * 1.4 * root.s
            spacing: Tokens.spacing.small * root.s
            fgColour: root.accent
            value: root.fraction

            ColumnLayout {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: Tokens.padding.extraSmall * root.s
                spacing: 0

                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.figure
                    font: Tokens.font.title.builders.large.scale(1.15 * root.s).width(90).build()
                    color: root.accent
                }

                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.maximumWidth: ring.width * 0.78
                    text: root.detail
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignHCenter
                    font: Tokens.font.body.builders.small.scale(root.s).build()
                    color: Colours.palette.m3onSurfaceVariant
                }
            }

            MouseArea {
                anchors.fill: parent
                enabled: !root.editing && root.available
                cursorShape: Qt.PointingHandCursor
                onPressed: mouse => root.fromPoint(mouse.x, mouse.y)
                onPositionChanged: mouse => {
                    if (pressed)
                        root.fromPoint(mouse.x, mouse.y);
                }
                onWheel: wheel => root.setValue(root.value + (wheel.angleDelta.y > 0 ? 1 : -1) * root.step)
            }
        }

        // The source: tapped, the list to pick from
        StyledRect {
            id: sourceChip

            Layout.alignment: Qt.AlignHCenter
            Layout.maximumWidth: parent.width
            visible: root.hasSource
            implicitWidth: sourceRow.implicitWidth + Tokens.padding.medium * 2 * root.s
            implicitHeight: sourceRow.implicitHeight + Tokens.padding.small * root.s
            radius: Tokens.rounding.full
            color: Colours.tPalette.m3surfaceContainerHighest

            StateLayer {
                disabled: root.editing
                radius: sourceChip.radius
                onClicked: {
                    sourceMenu.active = sourceItems.instances.find(i => i.text === root.entity?.attributes?.source) ?? null;
                    sourceMenu.expanded = true;
                }
            }

            RowLayout {
                id: sourceRow

                anchors.centerIn: parent
                width: Math.min(implicitWidth, sourceChip.width - Tokens.padding.medium * 2 * root.s)
                spacing: Tokens.spacing.small * root.s

                MaterialIcon {
                    text: "input"
                    color: Colours.palette.m3onSurfaceVariant
                    fontStyle: Tokens.font.icon.builders.small.scale(root.s).build()
                }

                StyledText {
                    Layout.fillWidth: true
                    text: root.entity?.attributes?.source || Tr.tr("Source")
                    elide: Text.ElideRight
                    font: Tokens.font.body.builders.small.scale(root.s).build()
                    color: Colours.palette.m3onSurface
                }

                MaterialIcon {
                    text: "arrow_drop_down"
                    color: Colours.palette.m3onSurfaceVariant
                    fontStyle: Tokens.font.icon.builders.small.scale(root.s).build()
                }
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: Tokens.spacing.medium * root.s

            DialButton {
                icon: "remove"
                enabled: root.available
                onClicked: root.setValue(root.value - root.step)
            }

            DialButton {
                icon: root.climate ? "power_settings_new" : root.active ? "volume_up" : "volume_off"
                enabled: !!root.entity && root.entity.state !== "unavailable"
                lit: root.active
                onClicked: root.toggle()
            }

            DialButton {
                icon: "add"
                enabled: root.available
                onClicked: root.setValue(root.value + root.step)
            }
        }
    }

    Variants {
        id: sourceItems

        model: root.sources

        MenuItem {
            required property string modelData

            text: modelData
            icon: "input"
            onClicked: root.selectSource(modelData)
        }
    }

    Menu {
        id: sourceMenu

        attachTo: sourceChip
        attachSideX: Menu.Left
        thisSideX: Menu.Left
        items: sourceItems.instances
    }

    component DialButton: StyledRect {
        id: button

        property string icon
        property bool lit
        property bool small

        signal clicked

        implicitWidth: (small ? 28 : 36) * root.s
        implicitHeight: implicitWidth
        radius: Tokens.rounding.full
        color: lit ? Colours.palette.m3secondaryContainer : Colours.tPalette.m3surfaceContainerHighest
        opacity: enabled ? 1 : 0.4

        StateLayer {
            disabled: root.editing || !button.enabled
            radius: button.radius
            onClicked: button.clicked()
        }

        MaterialIcon {
            anchors.centerIn: parent
            text: button.icon
            color: button.lit ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
            fontStyle: Tokens.font.icon.builders.small.scale(root.s).build()
        }
    }
}
