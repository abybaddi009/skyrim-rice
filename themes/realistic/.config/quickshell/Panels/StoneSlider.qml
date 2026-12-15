import QtQuick
import "../Core"

Item {
    id: root

    property real value: 0
    property real from: 0
    property real to: 100
    property bool enabled: true
    signal moved(real value)

    implicitHeight: 16
    height: 16
    opacity: enabled ? 1.0 : 0.4

    readonly property real ratio: Math.max(0, Math.min(1, (value - from) / Math.max(1, to - from)))

    function setFromX(px) {
        var r = Math.max(0, Math.min(1, px / Math.max(1, width)))
        var next = Math.round(root.from + r * (root.to - root.from))
        if (next !== root.value) {
            root.moved(next)
        }
    }

    Rectangle {
        id: track
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: 14
        radius: 0
        color: Theme.night
        border.width: 1
        border.color: sliderMouse.containsMouse || sliderMouse.pressed ? Theme.gold : Theme.steelShadow

        Rectangle {
            x: 1
            y: 1
            height: parent.height - 2
            width: Math.max(0, Math.min(parent.width - 2, root.ratio * (parent.width - 2)))
            radius: 0
            color: Theme.gold
        }
    }

    Rectangle {
        width: 5
        height: 14
        anchors.verticalCenter: parent.verticalCenter
        x: Math.max(0, Math.min(root.width - width, 1 + root.ratio * (root.width - 2) - width / 2))
        radius: 0
        color: sliderMouse.containsMouse || sliderMouse.pressed ? Theme.parchment : Theme.steel
        border.width: 1
        border.color: Theme.night
    }

    MouseArea {
        id: sliderMouse
        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton
        preventStealing: true
        onPressed: root.setFromX(mouse.x)
        onPositionChanged: {
            if (pressed) {
                root.setFromX(mouse.x)
            }
        }
    }
}
