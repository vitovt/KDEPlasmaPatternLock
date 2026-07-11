/*
    SPDX-License-Identifier: GPL-3.0-only
*/

import QtQuick

Item {
    id: root

    readonly property bool centered: settings.inputMode !== "pin"

    signal closed()
    signal done(string token)

    implicitWidth: padLoader.item ? padLoader.item.implicitWidth : 0
    implicitHeight: padLoader.item ? padLoader.item.implicitHeight : 0

    PadConfig {
        id: settings
    }

    Loader {
        id: padLoader

        anchors.fill: parent
        sourceComponent: root.centered ? patternPadComponent : pinPadComponent
    }

    Connections {
        target: padLoader.item

        function onClosed() {
            root.closed();
        }

        function onDone(token) {
            root.done(token);
        }
    }

    Component {
        id: patternPadComponent

        PatternPad {
            implicitWidth: settings.patternWidth
            implicitHeight: settings.patternHeight
            minLength: settings.minimumLength
            nodeSize: settings.patternNodeSize
            nodeSpacing: settings.patternNodeSpacing
            showConnectionLines: settings.showConnectionLines
            showFingerLine: settings.showFingerLine
            showSelectedNodes: settings.showSelectedNodes
            panelRadius: settings.panelRadius
            panelColor: settings.panelColor
            panelBorderColor: settings.panelBorderColor
            lineColor: settings.patternLineColor
            selectedNodeColor: settings.selectedNodeColor
            selectedNodeBorderColor: settings.selectedNodeBorderColor
            idleNodeColor: settings.idleNodeColor
            idleNodeBorderColor: settings.idleNodeBorderColor
        }
    }

    Component {
        id: pinPadComponent

        PinPad {
            implicitWidth: settings.pinWidth
            implicitHeight: settings.pinHeight
            minLength: settings.minimumLength
            buttonSize: settings.pinButtonSize
            buttonSpacing: settings.pinButtonSpacing
            panelRadius: settings.panelRadius
            panelColor: settings.panelColor
            panelBorderColor: settings.panelBorderColor
        }
    }
}
