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
    property bool showConnectionLines: true
    property bool showFingerLine: true
    property bool showSelectedNodes: true
    property int nodeSize: 64
    property int nodeSpacing: 142
    property int panelRadius: 16
    property color panelColor: "#66000000"
    property color panelBorderColor: "#44ffffff"
    property color lineColor: "#ccffffff"
    property color selectedNodeColor: "#66ffffff"
    property color selectedNodeBorderColor: "#ffffffff"
    property color idleNodeColor: "#22000000"
    property color idleNodeBorderColor: "#66ffffff"
    property real pointerX: 0
    property real pointerY: 0
    property bool pointerActive: false

    signal closed()
    signal done(string token)

    implicitWidth: 540
    implicitHeight: 630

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
        if (digit !== "" && digit !== pattern.charAt(pattern.length - 1)) {
            pattern += digit;
            patternCanvas.requestPaint();
        }
    }

    function nodeCenter(digit) {
        const index = Number(digit) - 1;
        const column = index % 3;
        const row = Math.floor(index / 3);

        return Qt.point(
            column * (nodeSize + nodeSpacing) + nodeSize / 2,
            row * (nodeSize + nodeSpacing) + nodeSize / 2
        );
    }

    function submitPattern() {
        pointerActive = false;
        patternCanvas.requestPaint();

        if (pattern.length >= minLength) {
            done("pin:" + pattern);
            pattern = "";
            patternCanvas.requestPaint();
        }
    }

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

            Canvas {
                id: patternCanvas

                anchors.fill: parent
                z: 0

                onPaint: {
                    const ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    ctx.lineWidth = Math.max(4, root.nodeSize / 8);
                    ctx.lineCap = "round";
                    ctx.lineJoin = "round";
                    ctx.strokeStyle = root.lineColor;

                    if (root.showConnectionLines && root.pattern.length > 1) {
                        ctx.beginPath();
                        let point = root.nodeCenter(root.pattern.charAt(0));
                        ctx.moveTo(point.x, point.y);

                        for (let index = 1; index < root.pattern.length; index++) {
                            point = root.nodeCenter(root.pattern.charAt(index));
                            ctx.lineTo(point.x, point.y);
                        }

                        ctx.stroke();
                    }

                    if (root.showFingerLine && root.pointerActive && root.pattern.length > 0) {
                        const lastPoint = root.nodeCenter(root.pattern.charAt(root.pattern.length - 1));
                        ctx.beginPath();
                        ctx.moveTo(lastPoint.x, lastPoint.y);
                        ctx.lineTo(root.pointerX, root.pointerY);
                        ctx.stroke();
                    }
                }
            }

            Repeater {
                model: 9

                Rectangle {
                    readonly property string digit: String(index + 1)
                    readonly property bool selected: root.showSelectedNodes && root.pattern.indexOf(digit) !== -1

                    width: root.nodeSize
                    height: root.nodeSize
                    z: 1
                    radius: width / 2
                    x: (index % 3) * (root.nodeSize + root.nodeSpacing)
                    y: Math.floor(index / 3) * (root.nodeSize + root.nodeSpacing)
                    color: selected ? root.selectedNodeColor : root.idleNodeColor
                    border.color: selected ? root.selectedNodeBorderColor : root.idleNodeBorderColor
                    border.width: selected ? 2 : 1

                    Label {
                        anchors.centerIn: parent
                        text: digit
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                z: 2
                onPressed: function (mouse) {
                    root.pattern = "";
                    root.pointerX = mouse.x;
                    root.pointerY = mouse.y;
                    root.pointerActive = true;
                    root.addDigit(root.digitAt(mouse.x, mouse.y));
                    patternCanvas.requestPaint();
                }
                onPositionChanged: function (mouse) {
                    root.pointerX = mouse.x;
                    root.pointerY = mouse.y;
                    root.addDigit(root.digitAt(mouse.x, mouse.y));
                    patternCanvas.requestPaint();
                }
                onReleased: root.submitPattern()
                onCanceled: {
                    root.pattern = "";
                    root.pointerActive = false;
                    patternCanvas.requestPaint();
                }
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
