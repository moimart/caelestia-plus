//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QSG_RENDER_LOOP=threaded

// The music window: Music Assistant in the shell's style, a process of its own
// (`qs -p <shell>/music.qml`, through `caelestia-music`). It uses the shell's
// components, colours and fonts; the playing happens in caelestia-musicd.

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import qs.components
import qs.services
import qs.modules.music

ShellRoot {
    id: root

    FloatingWindow {
        id: win

        title: "Music"
        color: Colours.tPalette.m3surface
        surfaceFormat.opaque: false
        implicitWidth: 1280
        implicitHeight: 820
        minimumSize.width: 760
        minimumSize.height: 560

        contentItem.Config.screen: screen?.name ?? ""
        contentItem.Tokens.screen: screen?.name ?? ""

        onVisibleChanged: {
            if (!visible)
                Qt.quit();
        }

        App {
            anchors.fill: parent
        }

        Behavior on color {
            CAnim {}
        }
    }

    // `caelestia-music` again brings this one forward instead of a second window
    IpcHandler {
        function show(): void {
            win.visible = true;
            win.requestActivate?.();
        }

        target: "music"
    }
}
