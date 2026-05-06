/*
    SPDX-License-Identifier: GPL-3.0-only
*/

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root

    property string pattern: ""
    property int minLength: 4
    /* BIG PADS        */
    /*property int nodeSize: 92
    property int nodeSpacing: 76*/
    /* SMALL PADS      */
    property int nodeSize: 32
    property int nodeSpacing: 142

    signal closed()
    signal done(string token)

    implicitWidth: 450
    implicitHeight: 525

    function digitAt(pointX, pointY) {
        for (let index = 0; index < 9; index++) {
            const column = index % 3;
            const row = Math.floor(index / 3);
            const centerX = column * (nodeSize + nodeSpacing) + nodeSize / 2;
            const centerY = row * (nodeSize + nodeSpacing) + nodeSize / 2;
            const dx = pointX - centerX;
            const dy = pointY - centerY;

            if (Math.sqrt(dx * dx + dy * dy) <= nodeSize / 2) {
                return String(index + 1);
            }
        }

        return "";
    }

    function addDigit(digit) {
        if (digit !== "" && pattern.indexOf(digit) === -1) {
            pattern += digit;
        }
    }

    function submitPattern() {
        if (pattern.length >= minLength) {
            done("pin:" + pattern);
            pattern = "";
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: 16
        color: "#66000000"
        border.color: "#44ffffff"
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
                Accessible.name: "Close pattern pad"
                display: AbstractButton.IconOnly
                icon.name: "window-close"
                implicitWidth: 32
                implicitHeight: 32
                onClicked: {
                    root.pattern = "";
                    root.closed();
                }
            }
        }

        Item {
            id: gridArea

            readonly property int gridSize: root.nodeSize * 3 + root.nodeSpacing * 2

            Layout.preferredWidth: gridSize
            Layout.preferredHeight: gridSize
            Layout.alignment: Qt.AlignHCenter

            Repeater {
                model: 9

                Rectangle {
                    readonly property string digit: String(index + 1)
                    readonly property bool selected: root.pattern.indexOf(digit) !== -1

                    width: root.nodeSize
                    height: root.nodeSize
                    radius: width / 2
                    x: (index % 3) * (root.nodeSize + root.nodeSpacing)
                    y: Math.floor(index / 3) * (root.nodeSize + root.nodeSpacing)
                    color: selected ? "#66ffffff" : "#22000000"
                    border.color: selected ? "#ffffffff" : "#66ffffff"
                    border.width: selected ? 2 : 1

                    Label {
                        anchors.centerIn: parent
                        text: digit
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                onPressed: function (mouse) {
                    root.pattern = "";
                    root.addDigit(root.digitAt(mouse.x, mouse.y));
                }
                onPositionChanged: function (mouse) {
                    root.addDigit(root.digitAt(mouse.x, mouse.y));
                }
                onReleased: root.submitPattern()
                onCanceled: root.pattern = ""
            }
        }

        Label {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: root.pattern.length > 0 ? root.pattern.replace(/./g, "\u25cf") : " "
        }

        Button {
            Layout.alignment: Qt.AlignHCenter
            text: "Clear"
            enabled: root.pattern.length > 0
            onClicked: root.pattern = ""
        }
    }
}
