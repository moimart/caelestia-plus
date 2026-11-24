import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services

// Before anything else: finding Music Assistant, and signing in to it. Signing
// in opens its own page in the browser, where Home Assistant's login works
// when the server offers it.
Item {
    id: root

    readonly property bool searching: !Music.linked || (!Music.status.server && !Music.status.error)

    StyledRect {
        anchors.centerIn: parent
        width: Math.min(520, root.width - Tokens.padding.large * 2)
        implicitHeight: column.implicitHeight + Tokens.padding.extraLarge * 2
        radius: Tokens.rounding.extraLarge
        color: Colours.layer(Colours.palette.m3surfaceContainer, 2)

        ColumnLayout {
            id: column

            anchors.fill: parent
            anchors.margins: Tokens.padding.extraLarge
            spacing: Tokens.spacing.large

            StyledRect {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 88
                implicitHeight: 88
                radius: Tokens.rounding.full
                color: Colours.palette.m3primaryContainer

                MaterialIcon {
                    anchors.centerIn: parent
                    text: "library_music"
                    fill: 1
                    color: Colours.palette.m3onPrimaryContainer
                    font: Tokens.font.icon.extraLarge
                }
            }

            StyledText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: Music.status.needsLogin ? Tr.tr("Sign in to Music Assistant") : Tr.tr("Music Assistant")
                font: Tokens.font.headline.small
            }

            StyledText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                color: Colours.palette.m3onSurfaceVariant
                text: {
                    if (!Music.linked)
                        return Tr.tr("Starting…");
                    if (Music.status.needsLogin)
                        return Music.loginPending ? Tr.tr("Finish signing in in your browser. If your server offers it, \"Log in with Home Assistant\" uses your Home Assistant account.") : Tr.tr("Found %1 at %2. Signing in opens its login page in your browser; once you're in, this computer stays signed in.").arg(Music.status.server?.name ?? "Music Assistant").arg(Music.serverUrl);
                    if (Music.status.error)
                        return Tr.tr("Can't reach Music Assistant: %1").arg(Music.status.error);
                    return Tr.tr("Looking for Music Assistant next to Home Assistant…");
                }
            }

            StyledText {
                Layout.fillWidth: true
                visible: Music.loginError !== ""
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: Music.loginError
                color: Colours.palette.m3error
            }

            LoadingIndicator {
                Layout.alignment: Qt.AlignHCenter
                implicitSize: 48
                visible: root.searching || Music.loginPending
            }

            IconTextButton {
                Layout.alignment: Qt.AlignHCenter
                visible: !!Music.status.needsLogin
                icon: "login"
                text: Music.loginPending ? Tr.tr("Open the login page again") : Tr.tr("Sign in")
                padding: Tokens.padding.medium
                horizontalPadding: Tokens.padding.extraLarge
                onClicked: Music.login()
            }

            // A server it couldn't find on its own
            RowLayout {
                Layout.fillWidth: true
                visible: !!Music.status.error && !Music.status.needsLogin
                spacing: Tokens.spacing.medium

                StyledTextField {
                    id: server

                    Layout.fillWidth: true
                    placeholderText: "http://homeassistant.local:8095"
                    onAccepted: Music.setServer(text)
                }

                TextButton {
                    text: Tr.tr("Connect")
                    padding: Tokens.padding.medium
                    horizontalPadding: Tokens.padding.large
                    onClicked: Music.setServer(server.text)
                }
            }
        }
    }
}
