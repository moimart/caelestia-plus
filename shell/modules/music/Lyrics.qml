pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services

// The playing track's words, in time when they're synced: the line being sung
// stands out and stays in the middle; click a line to go there
Item {
    id: root

    property var lines: []
    property bool synced
    property bool loading
    property string forUri
    readonly property int active: {
        if (!synced)
            return -1;
        const t = Music.elapsed + 0.25;
        let i = -1;
        for (let k = 0; k < lines.length; k++) {
            if (lines[k].time <= t)
                i = k;
            else
                break;
        }
        return i;
    }

    function parse(lrc: string, plain: string): void {
        const out = [];
        if (lrc) {
            for (const raw of lrc.split(/\r?\n/)) {
                const re = /\[(\d+):(\d+(?:[.:]\d+)?)\]/g;
                const stamps = [];
                let s;
                while ((s = re.exec(raw)) !== null)
                    stamps.push(s);
                if (!stamps.length)
                    continue;
                const text = raw.replace(/\[[^\]]*\]/g, "").trim();
                for (const s of stamps)
                    out.push({
                        time: parseInt(s[1]) * 60 + parseFloat(s[2].replace(":", ".")),
                        text: text
                    });
            }
            out.sort((a, b) => a.time - b.time);
        }
        if (out.length) {
            synced = true;
            lines = out;
        } else {
            synced = false;
            lines = (plain ?? "").split(/\r?\n/).map(t => ({
                        time: -1,
                        text: t.trim()
                    }));
        }
    }

    function load(): void {
        const track = Music.currentMedia;
        const uri = track?.uri ?? "";
        if (uri === forUri)
            return;
        forUri = uri;
        lines = [];
        synced = false;
        if (!track || track.media_type !== "track")
            return;
        const lrc = track.metadata?.lrc_lyrics;
        const plain = track.metadata?.lyrics;
        if (lrc || plain) {
            parse(lrc, plain);
            return;
        }
        loading = true;
        Music.call("metadata/get_track_lyrics", {
            track: track
        }, (result, error) => {
            if (uri !== root.forUri)
                return;
            root.loading = false;
            if (!error && result)
                root.parse(result[1] ?? "", result[0] ?? "");
        });
    }

    Component.onCompleted: load()

    Connections {
        function onCurrentMediaChanged(): void {
            root.load();
        }

        target: Music
    }

    ListView {
        id: view

        anchors.fill: parent
        clip: true
        model: root.lines
        spacing: Tokens.spacing.medium
        preferredHighlightBegin: height * 0.4
        preferredHighlightEnd: height * 0.4 + 1
        highlightRangeMode: root.synced ? ListView.ApplyRange : ListView.NoHighlightRange
        highlightMoveDuration: 400
        currentIndex: root.active
        topMargin: height * 0.3
        bottomMargin: height * 0.5

        delegate: StyledText {
            id: line

            required property var modelData
            required property int index
            readonly property bool now: index === root.active

            width: view.width
            text: modelData.text || "♪"
            wrapMode: Text.Wrap
            font.family: Tokens.font.headline.small.family
            font.pointSize: Tokens.font.headline.small.pointSize
            font.weight: now ? Font.Bold : Font.Medium
            color: !root.synced || now ? Colours.palette.m3onSurface : index < root.active ? Qt.alpha(Colours.palette.m3onSurface, 0.45) : Qt.alpha(Colours.palette.m3onSurface, 0.6)
            scale: now ? 1.04 : 1
            transformOrigin: Item.Left

            MouseArea {
                anchors.fill: parent
                enabled: root.synced
                cursorShape: Qt.PointingHandCursor
                onClicked: Music.seek(line.modelData.time)
            }

            Behavior on scale {
                Anim {
                    type: Anim.DefaultSpatial
                }
            }

            Behavior on color {
                CAnim {}
            }
        }
    }

    StyledText {
        anchors.centerIn: parent
        visible: !root.loading && root.lines.length === 0
        text: Music.currentMedia ? Tr.tr("No lyrics for this one") : Tr.tr("Nothing playing")
        color: Colours.palette.m3onSurfaceVariant
        font: Tokens.font.body.large
    }

    LoadingIndicator {
        anchors.centerIn: parent
        implicitSize: 48
        visible: root.loading
    }
}
