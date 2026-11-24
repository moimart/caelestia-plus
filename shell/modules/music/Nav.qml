pragma Singleton

import QtQuick
import Quickshell

// Where the music window is: the section picked in the rail, the pages opened
// from it (an album, an artist, a genre, a folder), and whether Now Playing
// covers them
Singleton {
    id: root

    property string section: "home"
    // [{ page: "home" | "library" | "search" | "players" | "airadio" | "settings" | "detail", item? }]
    property var stack: [
        {
            page: "home"
        }
    ]
    readonly property var top: stack[stack.length - 1]
    readonly property bool canGoBack: stack.length > 1
    property bool nowPlaying
    // The tab beside Now Playing: "lyrics" | "queue" | "dj" | "about"
    property string panel: Prefs.panel

    // An item's menu, or a list of actions, at a point in the window
    signal menuRequested(item: var, x: real, y: real)
    signal actionsRequested(title: string, actions: var, x: real, y: real)
    // A line of text to ask for; done(text) when given
    signal askRequested(title: string, placeholder: string, verb: string, text: string, done: var)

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

    function showPanel(name: string): void {
        panel = name;
        Prefs.set("panel", name);
        nowPlaying = true;
    }

    // Opens an album, artist, playlist, podcast, genre or folder; plays anything else
    function open(item: var): void {
        if (!item)
            return;
        switch (item.media_type) {
        case "album":
        case "artist":
        case "playlist":
        case "podcast":
        case "audiobook":
        case "genre":
        case "folder":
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

    function actions(title: string, list: var, from: Item, x: real, y: real): void {
        const p = from.mapToItem(null, x, y);
        actionsRequested(title, list, p.x, p.y);
    }

    function ask(title: string, placeholder: string, verb: string, text: string, done: var): void {
        askRequested(title, placeholder, verb, text, done);
    }
}
