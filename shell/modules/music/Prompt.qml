import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.components.effects
import qs.services

// Asks for a line of text over the window: a playlist's name, an announcement
Item {
    id: root

    property string title
    property string verb
    property var done: null

    function open(title: string, placeholder: string, verb: string, text: string, done: var): void {
        root.title = title;
        root.verb = verb;
        root.done = done;
        field.placeholderText = placeholder;
        field.text = text;
        visible = true;
        field.forceActiveFocus();
        field.selectAll();
    }

    function accept(): void {
        const t = field.text.trim();
        if (!t)
            return;
        visible = false;
        if (done)
            done(t);
    }

    visible: false

    StyledRect {
        anchors.fill: parent
        color: Qt.alpha(Colours.palette.m3scrim, 0.4)

        MouseArea {
            anchors.fill: parent
            onClicked: root.visible = false
        }
    }

    Elevation {
        anchors.fill: card
        radius: card.radius
        level: 3
    }

    StyledRect {
        id: card

        anchors.centerIn: parent
        implicitWidth: 420
        implicitHeight: column.implicitHeight + Tokens.padding.extraLarge * 2
        radius: Tokens.rounding.extraLarge
        color: Colours.palette.m3surfaceContainerHigh

        MouseArea {
            anchors.fill: parent
        }

        ColumnLayout {
            id: column

            anchors.fill: parent
            anchors.margins: Tokens.padding.extraLarge
            spacing: Tokens.spacing.large

            StyledText {
                text: root.title
                font: Tokens.font.headline.small
            }

            StyledTextField {
                id: field

                Layout.fillWidth: true
                onAccepted: root.accept()
                Keys.onEscapePressed: root.visible = false
            }

            RowLayout {
                Layout.alignment: Qt.AlignRight
                spacing: Tokens.spacing.small

                TextButton {
                    type: TextButton.Text
                    text: Tr.tr("Cancel")
                    onClicked: root.visible = false
                }

                TextButton {
                    text: root.verb
                    disabled: !field.text.trim()
                    onClicked: root.accept()
                }
            }
        }
    }
}
