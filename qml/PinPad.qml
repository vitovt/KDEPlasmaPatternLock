/*
    SPDX-License-Identifier: GPL-3.0-only
*/

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root

    property string pin: ""
    property int minLength: 4
    property int buttonSize: 56
    property int buttonSpacing: 8
    property int panelRadius: 16
    property color panelColor: "#66000000"
    property color panelBorderColor: "#44ffffff"

    signal closed()
    signal done(string token)

    implicitWidth: 220
    implicitHeight: 330

    Rectangle {
        anchors.fill: parent
        radius: root.panelRadius
        color: root.panelColor
        border.color: root.panelBorderColor
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 0

            Item {
                Layout.fillWidth: true
            }

            ToolButton {
                Accessible.name: "Close PIN pad"
                display: AbstractButton.IconOnly
                icon.name: "window-close"
                implicitWidth: 32
                implicitHeight: 32
                onClicked: {
                    root.pin = "";
                    root.closed();
                }
            }
        }

        GridLayout {
            columns: 3
            rowSpacing: root.buttonSpacing
            columnSpacing: root.buttonSpacing
            Layout.alignment: Qt.AlignHCenter

            Repeater {
                model: 9

                Button {
                    text: String(index + 1)
                    Layout.preferredWidth: root.buttonSize
                    Layout.preferredHeight: root.buttonSize
                    onClicked: {
                        const digit = String(index + 1);
                        root.pin += digit;
                    }
                }
            }
        }

        Label {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: root.pin.length > 0 ? root.pin.replace(/./g, "\u25cf") : " "
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 8

            Button {
                text: "Clear"
                enabled: root.pin.length > 0
                onClicked: root.pin = ""
            }

            Button {
                text: "OK"
                enabled: root.pin.length >= root.minLength
                onClicked: {
                    root.done("pin:" + root.pin);
                    root.pin = "";
                }
            }
        }
    }
}
