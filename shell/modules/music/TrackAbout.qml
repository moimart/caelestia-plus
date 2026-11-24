pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.containers
import qs.services

// The facts about what's playing: title, artist, album, year, length,
// format, where it comes from and where it plays
StyledFlickable {
    id: root

    readonly property var media: Music.currentMedia
    readonly property var facts: {
        const m = media;
        const cm = Music.player?.current_media;
        const sd = Music.current?.streamdetails;
        return [[Tr.tr("Title"), m?.name ?? cm?.title ?? ""], [Tr.tr("Artist"), Music.artists(m) || (cm?.artist ?? "")], [Tr.tr("Album"), m?.album?.name ?? cm?.album ?? ""], [Tr.tr("Year"), String(m?.album?.year ?? m?.year ?? "")], [Tr.tr("Length"), Music.duration > 0 ? Music.formatTime(Music.duration) : ""], [Tr.tr("Format"), Music.quality?.detail ?? ""], [Tr.tr("Source"), Music.providerName(sd?.provider ?? m?.provider ?? "")], [Tr.tr("Player"), Music.player?.display_name ?? Music.player?.name ?? ""], [Tr.tr("Plays"), m?.metadata?.play_count ? String(m.metadata.play_count) : ""], [Tr.tr("Genres"), (m?.metadata?.genres ?? []).join(", ")], [Tr.tr("Composer"), (m?.metadata?.composers ?? []).join(", ")], [Tr.tr("Label"), m?.album?.metadata?.label ?? ""], [Tr.tr("Copyright"), m?.metadata?.copyright ?? m?.album?.metadata?.copyright ?? ""]];
    }

    contentHeight: grid.implicitHeight + Tokens.padding.large * 2
    flickableDirection: Flickable.VerticalFlick
    clip: true

    GridLayout {
        id: grid

        x: Tokens.padding.large
        y: Tokens.padding.large
        width: root.width - Tokens.padding.large * 2
        columns: 2
        columnSpacing: Tokens.spacing.extraLarge
        rowSpacing: Tokens.spacing.large

        Repeater {
            model: root.facts.filter((f, i) => i < 8 || f[1]).reduce((out, f) => out.concat([
                    {
                        key: true,
                        text: f[0]
                    },
                    {
                        key: false,
                        text: f[1] || "—"
                    }
                ]), [])

            StyledText {
                required property var modelData

                Layout.fillWidth: !modelData.key
                Layout.alignment: Qt.AlignTop
                text: modelData.text
                wrapMode: modelData.key ? Text.NoWrap : Text.Wrap
                color: modelData.key ? Colours.palette.m3onSurfaceVariant : Colours.palette.m3onSurface
                font: modelData.key ? Tokens.font.label.large : Tokens.font.body.large
            }
        }
    }
}
