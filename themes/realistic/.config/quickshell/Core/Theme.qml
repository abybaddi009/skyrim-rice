pragma Singleton
import QtQuick

QtObject {
    readonly property color night: "#070b0f"
    readonly property color deep: "#101c23"
    readonly property color slate: "#1a2630"
    readonly property color steelShadow: "#2f3f4a"
    readonly property color steel: "#8b99a5"
    readonly property color stone: "#7f989c"
    readonly property color bronze: "#b8975a"
    readonly property color gold: "#c9a86a"
    readonly property color parchment: "#e6dccb"
    readonly property color teal: "#6fd0b8"
    readonly property color ember: "#d98e5c"

    readonly property string fontDisplay: "Cinzel"
    readonly property string fontBody: "Oswald"
    readonly property string fontAccent: "EB Garamond"

    readonly property int barHeight: 32
    readonly property int ruleWidth: 1
    readonly property int panelPadding: 12
    readonly property int motionDuration: 180
    readonly property int motionEase: Easing.OutCubic
}
