pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.effects
import qs.services

// What the stream is ("HR" when it's hi-res, else its codec); click for its
// path: the source, what the server does to it, and what each speaker gets
StyledRect {
    id: root

    readonly property var sd: Music.current?.streamdetails ?? null
    readonly property var proc: sd?.audio_processing ?? null

    // [{ title, quality, rows: [[label, value]] }]
    readonly property var stages: {
        if (!sd)
            return [];
        const out = [];
        const f = sd.audio_format;
        out.push({
            title: Tr.tr("Source"),
            quality: qualityName(proc?.input_fidelity?.quality ?? ""),
            rows: [[Tr.tr("From"), Music.providerName(sd.provider)], [Tr.tr("Format"), codec(f)], ["", fmtLine(f)]]
        });
        const qp = proc?.queue_processing;
        if (qp) {
            const rows = [];
            const n = qp.normalization;
            if (n?.mode && n.mode !== "disabled") {
                const modes = {
                    dynamic: Tr.tr("Dynamic (EBU R128)"),
                    fixed_gain: Tr.tr("Fixed gain"),
                    fallback_fixed_gain: Tr.tr("Fixed gain (fallback)"),
                    fallback_dynamic: Tr.tr("Dynamic (fallback)"),
                    measurement_only: Tr.tr("Measuring only")
                };
                rows.push([Tr.tr("Loudness"), modes[n.mode] ?? n.mode]);
                if (n.measured_lufs !== null && n.measured_lufs !== undefined)
                    rows.push(["", Tr.tr("%1 LUFS, target %2").arg(n.measured_lufs).arg(n.target_lufs)]);
                if (n.applied_gain_db)
                    rows.push(["", Tr.tr("%1 dB").arg((n.applied_gain_db > 0 ? "+" : "") + n.applied_gain_db.toFixed(1))]);
            }
            const xf = {
                smart_crossfade: Tr.tr("Smart crossfade"),
                standard_crossfade: Tr.tr("Crossfade"),
                voice_over: Tr.tr("Voice-over"),
                source: Tr.tr("Crossfaded by the source")
            }[qp.crossfade_mode];
            if (xf)
                rows.push([Tr.tr("Crossfade"), xf]);
            if (qp.pcm_format)
                rows.push([Tr.tr("Mixed as"), codec(qp.pcm_format)]);
            if (rows.length)
                out.push({
                    title: Tr.tr("Processing"),
                    quality: "",
                    rows: rows
                });
        }
        for (const o of proc?.outputs ?? []) {
            const names = (o.player_ids ?? []).map(id => Music.players[id]?.name ?? id);
            const rows = [[Tr.tr("To"), names.join(", ")], [Tr.tr("Format"), codec(o.output_format)], ["", fmtLine(o.output_format)]];
            if (o.dsp?.state && o.dsp.state !== "disabled")
                rows.push([Tr.tr("DSP"), Tr.tr("%1 filters").arg((o.dsp.filters ?? []).length)]);
            if (o.source_channel && (proc.outputs.length > 1))
                rows.push([Tr.tr("Channel"), o.source_channel === "FL" ? Tr.tr("Left") : o.source_channel === "FR" ? Tr.tr("Right") : o.source_channel]);
            if (o.fidelity?.bit_perfect)
                rows.push(["", Tr.tr("Bit-perfect")]);
            out.push({
                title: Tr.tr("Output"),
                quality: qualityName(o.fidelity?.quality ?? ""),
                rows: rows
            });
        }
        return out;
    }

    function fmtLine(f: var): string {
        if (!f)
            return "";
        const parts = [];
        if (f.sample_rate)
            parts.push(`${f.sample_rate / 1000} kHz`);
        if (f.bit_depth)
            parts.push(`${f.bit_depth}-bit`);
        if (f.channels)
            parts.push(f.channels === 1 ? Tr.tr("Mono") : f.channels === 2 ? Tr.tr("Stereo") : Tr.tr("%1 channels").arg(f.channels));
        if (f.bit_rate && !String(f.content_type).match(/^(s|f)\d/))
            parts.push(`${f.bit_rate} kbps`);
        return parts.join(" · ");
    }

    function qualityName(q: string): string {
        return ({
                hi_res: Tr.tr("Hi-res"),
                lossless: Tr.tr("Lossless"),
                standard: Tr.tr("Standard"),
                low: Tr.tr("Low quality")
            })[q] ?? "";
    }

    function codec(f: var): string {
        const c = String(f?.content_type ?? "");
        if (/^s\d+le$/.test(c) || /^f\d+le$/.test(c))
            return Tr.tr("%1-bit %2 PCM").arg(f.bit_depth).arg(c.startsWith("f") ? Tr.tr("float") : Tr.tr("integer"));
        return c.toUpperCase();
    }

    visible: Music.quality !== null
    implicitWidth: row.implicitWidth + Tokens.padding.medium * 2
    implicitHeight: 30
    radius: Tokens.rounding.full
    color: Music.quality?.hires ? Colours.palette.m3tertiaryContainer : Colours.palette.m3secondaryContainer

    StateLayer {
        radius: parent.radius
        color: Colours.palette.m3onSurface
        onClicked: popup.opened ? popup.close() : popup.open()
    }

    RowLayout {
        id: row

        anchors.centerIn: parent
        spacing: Tokens.spacing.small

        StyledRect {
            implicitWidth: 7
            implicitHeight: 7
            radius: 4
            color: Music.quality?.hires ? Colours.palette.m3tertiary : Colours.palette.m3onSecondaryContainer
        }

        StyledText {
            text: Music.quality?.label ?? ""
            color: Music.quality?.hires ? Colours.palette.m3onTertiaryContainer : Colours.palette.m3onSecondaryContainer
            font.family: Tokens.font.label.large.family
            font.pointSize: Tokens.font.label.large.pointSize
            font.weight: Font.Bold
        }
    }

    Popup {
        id: popup

        Config.screen: root.Config.screen
        Tokens.screen: root.Tokens.screen
        y: root.height + Tokens.spacing.small
        x: root.width - width
        width: 340
        padding: Tokens.padding.large
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        background: Item {
            Elevation {
                anchors.fill: bg
                radius: bg.radius
                level: 2
            }

            StyledRect {
                id: bg

                anchors.fill: parent
                radius: Tokens.rounding.large
                color: Colours.palette.m3surfaceContainerHigh
            }
        }

        contentItem: ColumnLayout {
            spacing: Tokens.spacing.medium

            StyledText {
                text: Tr.tr("Signal path")
                font: Tokens.font.title.medium
            }

            Repeater {
                model: root.stages

                RowLayout {
                    id: stage

                    required property var modelData
                    required property int index

                    Layout.fillWidth: true
                    spacing: Tokens.spacing.medium

                    // The rail
                    Item {
                        Layout.fillHeight: true
                        implicitWidth: 12

                        StyledRect {
                            x: 1
                            y: 4
                            implicitWidth: 10
                            implicitHeight: 10
                            radius: 5
                            color: Colours.palette.m3primary
                        }

                        StyledRect {
                            x: 5
                            y: 16
                            width: 2
                            height: parent.height - 8
                            visible: stage.index < root.stages.length - 1
                            color: Colours.palette.m3outlineVariant
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        RowLayout {
                            spacing: Tokens.spacing.small

                            StyledText {
                                text: stage.modelData.title
                                font: Tokens.font.label.large
                            }

                            StyledText {
                                visible: text !== ""
                                text: stage.modelData.quality
                                color: Colours.palette.m3primary
                                font: Tokens.font.label.medium
                            }
                        }

                        Repeater {
                            model: stage.modelData.rows.filter(r => r[1])

                            RowLayout {
                                id: kv

                                required property var modelData

                                Layout.fillWidth: true
                                spacing: Tokens.spacing.small

                                StyledText {
                                    Layout.preferredWidth: 72
                                    text: kv.modelData[0]
                                    color: Colours.palette.m3onSurfaceVariant
                                    font: Tokens.font.body.small
                                }

                                StyledText {
                                    Layout.fillWidth: true
                                    text: kv.modelData[1]
                                    wrapMode: Text.Wrap
                                    font: Tokens.font.body.small
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
