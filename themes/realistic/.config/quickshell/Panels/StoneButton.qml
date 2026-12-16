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
    activeFocusOnTab: enabled
    color: enabled && (buttonMouse.containsMouse || activeFocus)
        ? Qt.rgba(Theme.gold.r, Theme.gold.g, Theme.gold.b, 0.14)
        : "transparent"
    border.width: activeFocus ? 2 : 1
    border.color: !enabled
        ? Qt.rgba(Theme.steelShadow.r, Theme.steelShadow.g, Theme.steelShadow.b, 0.5)
        : (buttonMouse.containsMouse || highlighted || activeFocus ? Theme.gold : Theme.steelShadow)
    opacity: enabled ? 1.0 : 0.4

    Keys.onPressed: function(event) {
        if (!root.enabled) {
            return
        }
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            root.triggered()
            event.accepted = true
        }
    }

    Text {
        id: buttonText
        anchors.centerIn: parent
        text: root.label
        color: root.highlighted || buttonMouse.containsMouse || root.activeFocus ? Theme.gold : Theme.steel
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
        onClicked: {
            root.forceActiveFocus()
            root.triggered()
        }
    }
}
