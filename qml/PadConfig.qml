/*
    SPDX-License-Identifier: GPL-3.0-only
*/

import QtQuick

QtObject {
    // Use "pattern" for swipe input or "pin" for individual buttons.
    property string inputMode: "pattern"

    // Both input modes emit the same pin:<digits> authentication token.
    property int minimumLength: 4

    // Shared panel appearance.
    property int panelRadius: 16
    property color panelColor: "#66000000"
    property color panelBorderColor: "#44ffffff"

    // Pattern pad size and node layout.
    property int patternWidth: 540
    property int patternHeight: 630
    property int patternNodeSize: 64
    property int patternNodeSpacing: 142

    // Pattern visualization. Set any option to false to disable it.
    property bool showConnectionLines: true
    property bool showFingerLine: true
    property bool showSelectedNodes: true
    property color patternLineColor: "#ccffffff"
    property color selectedNodeColor: "#66ffffff"
    property color selectedNodeBorderColor: "#ffffffff"
    property color idleNodeColor: "#22000000"
    property color idleNodeBorderColor: "#66ffffff"

    // PIN pad size and button layout.
    property int pinWidth: 220
    property int pinHeight: 330
    property int pinButtonSize: 56
    property int pinButtonSpacing: 8
}
