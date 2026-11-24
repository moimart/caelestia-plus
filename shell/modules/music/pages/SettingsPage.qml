pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.containers
import qs.components.controls
import qs.services
import qs.modules.music

// The server and the account, and this computer as a speaker
StyledFlickable {
    id: root

    contentHeight: column.implicitHeight + 160
    flickableDirection: Flickable.VerticalFlick

    ColumnLayout {
        id: column

        x: Math.max(Tokens.padding.large * 2, (root.width - 760) / 2)
        y: Tokens.padding.extraLarge * 2
        width: Math.min(760, root.width - Tokens.padding.large * 4)
        spacing: Tokens.spacing.large

        StyledText {
            text: Tr.tr("Settings")
            font.family: Tokens.font.headline.large.family
            font.pointSize: Tokens.font.headline.large.pointSize * 1.6
            font.weight: Font.Bold
        }

        Section {
            title: Tr.tr("Look")
            icon: "palette"

            RowLayout {
                Layout.fillWidth: true

                StyledText {
                    Layout.fillWidth: true
                    text: Tr.tr("Wavy progress bar while playing")
                    wrapMode: Text.Wrap
                    color: Colours.palette.m3onSurfaceVariant
                }

                StyledSwitch {
                    checked: Prefs.wavy
                    onToggled: Prefs.set("wavy", checked)
                }
            }
        }

        Section {
            title: Tr.tr("This computer as a speaker")
            icon: "computer"

            RowLayout {
                Layout.fillWidth: true

                StyledText {
                    Layout.fillWidth: true
                    text: Tr.tr("Music Assistant can play on this computer, alone or grouped with other speakers. It keeps playing with this window closed.")
                    wrapMode: Text.Wrap
                    color: Colours.palette.m3onSurfaceVariant
                }

                StyledSwitch {
                    checked: Music.speaker.enabled !== false
                    onToggled: Music.setSpeaker({
                        enabled: checked
                    })
                }
            }

            StyledTextField {
                id: speakerName

                Layout.fillWidth: true
                placeholderText: Tr.tr("Name in Music Assistant")
                text: Music.speaker.name ?? ""
                enabled: Music.speaker.enabled !== false
                onEditingFinished: {
                    if (text.trim() && text.trim() !== Music.speaker.name)
                        Music.setSpeaker({
                            name: text.trim()
                        });
                }
            }

            StyledText {
                Layout.fillWidth: true
                text: {
                    switch (Music.speaker.state) {
                    case "playing":
                        return Tr.tr("Playing");
                    case "ready":
                        return Tr.tr("Ready: pick it in Players, or in Music Assistant");
                    case "waiting":
                        return Tr.tr("Waiting for Music Assistant");
                    case "connecting":
                        return Tr.tr("Connecting…");
                    case "error":
                        return Tr.tr("Can't connect: %1").arg(Music.speaker.error ?? "");
                    default:
                        return Tr.tr("Off");
                    }
                }
                wrapMode: Text.Wrap
                color: Music.speaker.state === "error" ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.small
            }
        }

        Section {
            title: Tr.tr("Music Assistant")
            icon: "dns"

            StyledText {
                Layout.fillWidth: true
                text: Music.status.server ? Tr.tr("%1, version %2, at %3").arg(Music.status.server.name ?? "Music Assistant").arg(Music.status.server.version ?? "?").arg(Music.status.server.url ?? "") : (Music.status.error ?? Tr.tr("Looking for the server…"))
                wrapMode: Text.Wrap
                color: Colours.palette.m3onSurfaceVariant
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.medium

                StyledTextField {
                    id: serverField

                    Layout.fillWidth: true
                    placeholderText: Tr.tr("Server address (empty: find it)")
                    onAccepted: Music.setServer(text)
                }

                TextButton {
                    type: TextButton.Tonal
                    text: Tr.tr("Use")
                    padding: Tokens.padding.small
                    horizontalPadding: Tokens.padding.medium
                    onClicked: Music.setServer(serverField.text)
                }
            }

            RowLayout {
                Layout.fillWidth: true
                visible: !!Music.status.authenticated

                StyledText {
                    Layout.fillWidth: true
                    text: Tr.tr("Signed in")
                    color: Colours.palette.m3onSurfaceVariant
                }

                TextButton {
                    type: TextButton.Tonal
                    text: Tr.tr("Sign out")
                    padding: Tokens.padding.small
                    horizontalPadding: Tokens.padding.medium
                    onClicked: Music.logout()
                }

                TextButton {
                    type: TextButton.Text
                    text: Tr.tr("Open the web app")
                    padding: Tokens.padding.small
                    horizontalPadding: Tokens.padding.medium
                    onClicked: Qt.openUrlExternally(Music.serverUrl)
                }
            }
        }

        Section {
            title: Tr.tr("Server admin")
            icon: "admin_panel_settings"

            StyledText {
                Layout.fillWidth: true
                text: Tr.tr("What this window doesn't do itself opens in Music Assistant's web app.")
                wrapMode: Text.Wrap
                color: Colours.palette.m3onSurfaceVariant
            }

            Flow {
                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                Repeater {
                    model: [
                        {
                            text: Tr.tr("Settings"),
                            route: "settings"
                        },
                        {
                            text: Tr.tr("Providers"),
                            route: "settings/providers"
                        },
                        {
                            text: Tr.tr("Players"),
                            route: "settings/players"
                        },
                        {
                            text: Tr.tr("Users"),
                            route: "settings/users"
                        },
                        {
                            text: Tr.tr("Statistics"),
                            route: "settings/statistics"
                        },
                        {
                            text: Tr.tr("Party mode"),
                            route: "party"
                        },
                        {
                            text: Tr.tr("AI Radio"),
                            route: "ai-radio"
                        }
                    ]

                    TextButton {
                        required property var modelData

                        type: TextButton.Tonal
                        text: modelData.text
                        padding: Tokens.padding.small
                        horizontalPadding: Tokens.padding.medium
                        onClicked: Music.webApp(modelData.route)
                    }
                }
            }
        }
    }

    component Section: StyledRect {
        id: section

        default property alias content: inner.data
        property string title
        property string icon

        Layout.fillWidth: true
        implicitHeight: inner.implicitHeight + Tokens.padding.large * 2
        radius: Tokens.rounding.extraLarge
        color: Colours.layer(Colours.palette.m3surfaceContainer, 2)

        ColumnLayout {
            id: inner

            anchors.fill: parent
            anchors.margins: Tokens.padding.large
            spacing: Tokens.spacing.medium

            RowLayout {
                spacing: Tokens.spacing.medium

                MaterialIcon {
                    text: section.icon
                    color: Colours.palette.m3primary
                    font: Tokens.font.icon.medium
                }

                StyledText {
                    text: section.title
                    font: Tokens.font.title.medium
                }
            }
        }
    }
}
