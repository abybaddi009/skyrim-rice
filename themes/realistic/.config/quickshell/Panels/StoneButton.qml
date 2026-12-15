import QtQuick
import "../Core"

Rectangle {
    id: root

    property string label: ""
    property int fontSize: 10
    property string fontFamily: Theme.fontBody
    property real letterSpacing: 1.2
    property bool enabled: true
    property bool highlighted: false
    signal triggered()

    implicitWidth: Math.max(24, buttonText.implicitWidth + 16)
    implicitHeight: 22
    radius: 0
    color: enabled && buttonMouse.containsMouse
        ? Qt.rgba(Theme.gold.r, Theme.gold.g, Theme.gold.b, 0.14)
        : "transparent"
    border.width: 1
    border.color: !enabled
        ? Qt.rgba(Theme.steelShadow.r, Theme.steelShadow.g, Theme.steelShadow.b, 0.5)
        : (buttonMouse.containsMouse || highlighted ? Theme.gold : Theme.steelShadow)
    opacity: enabled ? 1.0 : 0.4

    Text {
        id: buttonText
        anchors.centerIn: parent
        text: root.label
        color: root.highlighted || buttonMouse.containsMouse ? Theme.gold : Theme.steel
        font.family: root.fontFamily
        font.pixelSize: root.fontSize
        font.weight: Font.DemiBold
        font.letterSpacing: root.letterSpacing
    }

    MouseArea {
        id: buttonMouse
        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton
        onClicked: root.triggered()
    }
}
