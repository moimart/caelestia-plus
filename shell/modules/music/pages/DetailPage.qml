pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.music

// An album, playlist, podcast or artist: a big picture and its buttons, then
// its tracks (an artist's best ones, then its albums and similar artists)
Item {
    id: root

    required property var item

    property var full: item
    property var tracks: []
    property var albums: []
    property var similar: []
    property bool loading
    property bool favorite: !!item?.favorite
    property string filter

    readonly property string kind: item?.media_type ?? ""
    readonly property bool isArtist: kind === "artist"
    readonly property var shown: filter ? tracks.filter(t => `${t.name} ${Music.artists(t)} ${t.album?.name ?? ""}`.toLowerCase().includes(filter.toLowerCase())) : tracks
    readonly property real total: tracks.reduce((s, t) => s + (t.duration ?? 0), 0)

    function args(): var {
        return {
            item_id: item.item_id,
            provider_instance_id_or_domain: item.provider
        };
    }

    function load(): void {
        if (!item || !Music.ready)
            return;
        loading = true;
        const done = r => {
            root.tracks = r ?? [];
            root.loading = false;
        };
        Music.call(`music/${kind}s/get`, args(), r => {
            if (r)
                root.full = r;
        });
        switch (kind) {
        case "album":
            Music.call("music/albums/album_tracks", args(), done);
            break;
        case "playlist":
            Music.call("music/playlists/playlist_tracks", args(), done);
            break;
        case "podcast":
            Music.call("music/podcasts/podcast_episodes", args(), done);
            break;
        case "artist":
            Music.call("music/artists/top_tracks", args(), (r, error) => {
                if (error || !r?.length)
                    Music.call("music/artists/artist_tracks", args(), r2 => done((r2 ?? []).slice(0, 20)));
                else
                    done(r.slice(0, 20));
            });
            Music.call("music/artists/artist_albums", args(), r => root.albums = r ?? []);
            Music.call("music/artists/similar_artists", Object.assign(args(), {
                limit: 20
            }), r => root.similar = r ?? []);
            break;
        default:
            loading = false;
        }
    }

    function subtitle(): string {
        const it = full ?? item;
        const parts = [];
        switch (kind) {
        case "album":
            parts.push(Music.artists(it));
            if (it.year)
                parts.push(it.year);
            break;
        case "playlist":
            if (it.owner)
                parts.push(it.owner);
            break;
        case "artist":
            return albums.length ? (albums.length === 1 ? Tr.tr("1 album") : Tr.tr("%1 albums").arg(albums.length)) : "";
        }
        if (tracks.length)
            parts.push(tracks.length === 1 ? Tr.tr("1 track") : Tr.tr("%1 tracks").arg(tracks.length));
        if (total > 0)
            parts.push(Music.formatTime(total));
        return parts.filter(x => x).join(" · ");
    }

    Component.onCompleted: load()

    ListView {
        id: list

        anchors.fill: parent
        anchors.leftMargin: Tokens.padding.large
        anchors.rightMargin: Tokens.padding.large
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.shown
        cacheBuffer: 2000

        header: ColumnLayout {
            width: list.width
            spacing: Tokens.spacing.large

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: Tokens.padding.large
                spacing: Tokens.spacing.extraLarge

                Artwork {
                    Layout.preferredWidth: Math.min(260, list.width * 0.3)
                    Layout.preferredHeight: Layout.preferredWidth
                    item: root.full ?? root.item
                    size: 512
                    radius: root.isArtist ? width / 2 : Tokens.rounding.extraLarge
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignBottom
                    spacing: Tokens.spacing.small

                    StyledText {
                        text: {
                            switch (root.kind) {
                            case "album":
                                return (root.full?.album_type && root.full.album_type !== "unknown" ? root.full.album_type : Tr.tr("album")).toUpperCase();
                            case "artist":
                                return Tr.tr("ARTIST");
                            case "playlist":
                                return Tr.tr("PLAYLIST");
                            case "podcast":
                                return Tr.tr("PODCAST");
                            default:
                                return root.kind.toUpperCase();
                            }
                        }
                        color: Colours.palette.m3primary
                        font: Tokens.font.label.large
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: root.full?.name ?? root.item?.name ?? ""
                        wrapMode: Text.Wrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                        font.family: Tokens.font.headline.large.family
                        font.pointSize: Tokens.font.headline.large.pointSize * 1.35
                        font.weight: Font.Medium
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: root.subtitle()
                        elide: Text.ElideRight
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.body.large
                    }

                    RowLayout {
                        Layout.topMargin: Tokens.spacing.medium
                        spacing: Tokens.spacing.small

                        IconTextButton {
                            icon: "play_arrow"
                            text: Tr.tr("Play")
                            padding: Tokens.padding.medium
                            horizontalPadding: Tokens.padding.large
                            onClicked: Music.play(root.item, "replace")
                        }

                        IconTextButton {
                            type: IconTextButton.Tonal
                            icon: "shuffle"
                            text: Tr.tr("Shuffle")
                            padding: Tokens.padding.medium
                            horizontalPadding: Tokens.padding.large
                            onClicked: {
                                Music.setShuffle(true);
                                Music.play(root.item, "replace");
                            }
                        }

                        IconButton {
                            type: IconButton.Tonal
                            icon: "radio"
                            onClicked: Music.play(root.item, "replace", true)
                        }

                        IconButton {
                            type: IconButton.Tonal
                            icon: "add_to_queue"
                            onClicked: Music.play(root.item, "add")
                        }

                        IconButton {
                            type: IconButton.Tonal
                            icon: "favorite"
                            label.fill: root.favorite ? 1 : 0
                            onClicked: {
                                const to = !root.favorite;
                                root.favorite = to;
                                Music.setFavorite(root.full ?? root.item, to, (r, error) => {
                                    if (error)
                                        root.favorite = !to;
                                });
                            }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: Tokens.spacing.large
                visible: root.tracks.length > 0

                StyledText {
                    Layout.fillWidth: true
                    text: root.isArtist ? Tr.tr("Popular") : root.kind === "podcast" ? Tr.tr("Episodes") : Tr.tr("Tracks")
                    font: Tokens.font.title.large
                }

                SearchBar {
                    Layout.preferredWidth: 280
                    visible: root.tracks.length > 30
                    placeholderText: Tr.tr("Filter tracks")
                    onTextChanged: root.filter = text
                }
            }
        }

        delegate: TrackRow {
            required property var modelData
            required property int index

            width: list.width
            item: modelData
            number: root.kind === "album" ? (modelData.track_number || index + 1) : -1
            showAlbum: root.kind !== "album"
            onActivated: {
                if (root.kind === "podcast")
                    Music.play(modelData, "play");
                else
                    Music.play(root.shown.slice(index, index + 200), "replace");
            }
        }

        footer: ColumnLayout {
            width: list.width
            spacing: Tokens.spacing.extraLarge

            Item {
                implicitHeight: Tokens.spacing.large
            }

            Shelf {
                Layout.fillWidth: true
                title: Tr.tr("Albums")
                items: root.albums
            }

            Shelf {
                Layout.fillWidth: true
                title: Tr.tr("Similar artists")
                items: root.similar
            }

            Item {
                implicitHeight: Tokens.padding.large
            }
        }

        StyledScrollBar.vertical: StyledScrollBar {
            flickable: list
        }
    }

    LoadingIndicator {
        anchors.centerIn: parent
        implicitSize: 48
        visible: root.loading && root.tracks.length === 0
    }
}
