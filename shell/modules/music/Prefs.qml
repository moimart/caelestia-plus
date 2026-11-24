pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The music window's own choices, kept between launches
// (~/.config/caelestia/music/ui.json): the wavy progress bar, the library tab
// last open, and each tab's filter, favourites switch and order
Singleton {
    id: root

    property bool wavy: true
    property string libraryKind: "albums"
    // kind -> { search, favorite, order }
    property var library: ({})
    property string panel: "lyrics"

    function set(key: string, value: var): void {
        root[key] = value;
        saveDelay.restart();
    }

    function setLibrary(kind: string, pref: var): void {
        const next = Object.assign({}, library);
        next[kind] = pref;
        library = next;
        saveDelay.restart();
    }

    FileView {
        id: file

        path: `${Quickshell.env("HOME")}/.config/caelestia/music/ui.json`
        printErrors: false
        onLoaded: {
            try {
                const v = JSON.parse(text());
                root.wavy = v.wavy ?? true;
                root.libraryKind = v.libraryKind ?? "albums";
                root.library = v.library ?? {};
                root.panel = v.panel ?? "lyrics";
            } catch (e) {}
        }
    }

    Timer {
        id: saveDelay

        interval: 500
        onTriggered: file.setText(JSON.stringify({
            wavy: root.wavy,
            libraryKind: root.libraryKind,
            library: root.library,
            panel: root.panel
        }, null, 2))
    }
}
