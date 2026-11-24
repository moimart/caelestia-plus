pragma Singleton

import QtQuick
import Quickshell

// Where the music window is: the section picked in the rail, the pages opened
// from it (an album, an artist), and whether Now Playing covers them
Singleton {
    id: root

    property string section: "home"
    // [{ page: "home" | "library" | "search" | "players" | "settings" | "detail", item? }]
    property var stack: [
        {
            page: "home"
        }
    ]
    readonly property var top: stack[stack.length - 1]
    readonly property bool canGoBack: stack.length > 1
    property bool nowPlaying
    // The side panel next to Now Playing: "queue" | "lyrics"
    property string panel: "queue"

    // An item's menu, at a point in the window
    signal menuRequested(item: var, x: real, y: real)

    function go(name: string): void {
        section = name;
        nowPlaying = false;
        stack = [
            {
                page: name
            }
        ];
    }

    function push(entry: var): void {
        nowPlaying = false;
        stack = [...stack, entry];
    }

    function back(): void {
        if (nowPlaying)
            nowPlaying = false;
        else if (stack.length > 1)
            stack = stack.slice(0, -1);
    }

    // Opens an album, artist, playlist or podcast; plays anything else
    function open(item: var): void {
        if (!item)
            return;
        switch (item.media_type) {
        case "album":
        case "artist":
        case "playlist":
        case "podcast":
        case "audiobook":
            push({
                page: "detail",
                item: item
            });
            break;
        default:
            Music.play(item, "play");
        }
    }

    function menu(item: var, from: Item, x: real, y: real): void {
        const p = from.mapToItem(null, x, y);
        menuRequested(item, p.x, p.y);
    }
}
