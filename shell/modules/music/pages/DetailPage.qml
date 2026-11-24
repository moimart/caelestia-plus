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
    // A genre's rows (its albums, artists, tracks)
    property var rows: []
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
        Music.call(`music/${kind}s/get`, kind === "genre" ? {
            item_id: item.item_id
        } : args(), r => {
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
        case "genre":
            Music.call("music/genres/tracks", {
                item_id: item.item_id,
                limit: 50
            }, done);
            Music.call("music/genres/overview", Object.assign(args(), {
                limit: 20
            }), r => root.rows = (r ?? []).filter(f => f.items?.length && f.items[0]?.media_type !== "track"));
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

    function moreActions(): var {
        const it = full ?? item;
        const out = [
            {
                icon: "queue_play_next",
                text: Tr.tr("Play next"),
                run: () => Music.play(it, "next")
            },
            {
                icon: "add_to_queue",
                text: Tr.tr("Add to queue"),
                run: () => Music.play(it, "add")
            }
        ];
        if (tracks.length && kind !== "podcast")
            out.push({
                icon: "playlist_add",
                text: Tr.tr("Add to playlist…"),
                sub: "playlist",
                items: tracks.filter(t => t.media_type === "track")
            });
        if (kind === "playlist" && it.is_editable && it.provider === "library")
            out.push({
                icon: "delete",
                text: Tr.tr("Delete playlist"),
                run: () => Music.call("music/playlists/remove", {
                        item_id: it.item_id
                    }, () => Nav.back())
            });
        if (kind !== "genre")
            out.push({
                icon: "open_in_new",
                text: Tr.tr("Open in the web app"),
                run: () => Music.webApp(`${kind}s/${it.item_id}/${it.provider}`)
            });
        return out;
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
            {
                const g = (it.metadata?.genres ?? []).slice(0, 2).join(", ");
                const n = albums.length ? (albums.length === 1 ? Tr.tr("1 album") : Tr.tr("%1 albums").arg(albums.length)) : "";
                return [g, n].filter(x => x).join(" · ");
            }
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
        anchors.leftMargin: Math.max(Tokens.padding.large * 2, (root.width - 1000) / 2)
        anchors.rightMargin: anchors.leftMargin
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.shown
        cacheBuffer: 2000

        header: ColumnLayout {
            width: list.width
            spacing: Tokens.spacing.large

            // The header grows as things load: stay at the top
            onImplicitHeightChanged: {
                if (!list.moving && !list.dragging)
                    list.positionViewAtBeginning();
            }

            Item {
                implicitHeight: Tokens.padding.extraLarge
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: Tokens.padding.large
                spacing: Tokens.spacing.extraLarge

                Artwork {
                    Layout.preferredWidth: Math.min(240, list.width * 0.3)
                    Layout.preferredHeight: Layout.preferredWidth
                    item: root.full ?? root.item
                    size: 512
                    radius: root.isArtist ? width / 2 : width * 0.2
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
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
                            case "genre":
                                return Tr.tr("GENRE");
                            default:
                                return root.kind.toUpperCase();
                            }
                        }
                        color: Colours.palette.m3primary
                        font.family: Tokens.font.label.large.family
                        font.pointSize: Tokens.font.label.large.pointSize
                        font.weight: Font.Bold
                        font.letterSpacing: 1.5
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: root.full?.name ?? root.item?.name ?? ""
                        wrapMode: Text.Wrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                        font.family: Tokens.font.headline.large.family
                        font.pointSize: Tokens.font.headline.large.pointSize * 1.35
                        font.weight: Font.Bold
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

                        StyledRect {
                            implicitWidth: playRow.implicitWidth + Tokens.padding.extraLarge * 2
                            implicitHeight: 56
                            radius: Tokens.rounding.full
                            color: Colours.palette.m3primary

                            StateLayer {
                                radius: parent.radius
                                color: Colours.palette.m3onPrimary
                                onClicked: root.kind === "genre" ? Music.play(root.tracks, "replace") : Music.play(root.item, "replace")
                            }

                            RowLayout {
                                id: playRow

                                anchors.centerIn: parent
                                spacing: Tokens.spacing.small

                                MaterialIcon {
                                    text: "play_arrow"
                                    fill: 1
                                    color: Colours.palette.m3onPrimary
                                    font: Tokens.font.icon.medium
                                }

                                StyledText {
                                    text: Tr.tr("Play")
                                    color: Colours.palette.m3onPrimary
                                    font.family: Tokens.font.title.small.family
                                    font.pointSize: Tokens.font.title.small.pointSize
                                    font.weight: Font.DemiBold
                                }
                            }
                        }

                        RoundButton {
                            icon: "shuffle"
                            onClicked: {
                                Music.setShuffle(true);
                                if (root.kind === "genre")
                                    Music.play(root.tracks, "replace");
                                else
                                    Music.play(root.item, "replace");
                            }
                        }

                        RoundButton {
                            visible: ["track", "artist", "album", "playlist"].includes(root.kind)
                            icon: "radio"
                            onClicked: Music.play(root.item, "replace", true)
                        }

                        RoundButton {
                            visible: root.kind !== "genre"
                            icon: "favorite"
                            on: root.favorite
                            onClicked: {
                                const to = !root.favorite;
                                root.favorite = to;
                                Music.setFavorite(root.full ?? root.item, to, (r, error) => {
                                    if (error)
                                        root.favorite = !to;
                                });
                            }
                        }

                        IconButton {
                            id: moreButton

                            type: IconButton.Text
                            icon: "more_vert"
                            onClicked: Nav.actions(root.full?.name ?? root.item?.name ?? "", root.moreActions(), moreButton, 0, height)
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

            Repeater {
                model: root.rows

                Shelf {
                    required property var modelData

                    Layout.fillWidth: true
                    title: modelData.name ?? ""
                    items: modelData.items ?? []
                }
            }

            Item {
                implicitHeight: 96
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

    component RoundButton: StyledRect {
        id: rb

        property string icon
        property bool on

        signal clicked

        implicitWidth: 56
        implicitHeight: 56
        radius: Tokens.rounding.full
        color: Colours.palette.m3secondaryContainer

        StateLayer {
            radius: parent.radius
            color: Colours.palette.m3onSecondaryContainer
            onClicked: rb.clicked()
        }

        MaterialIcon {
            anchors.centerIn: parent
            text: rb.icon
            fill: rb.on ? 1 : 0
            color: rb.on ? Colours.palette.m3primary : Colours.palette.m3onSecondaryContainer
            font: Tokens.font.icon.medium
        }
    }
}
