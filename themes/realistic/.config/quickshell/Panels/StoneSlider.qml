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
    activeFocusOnTab: enabled
    opacity: enabled ? 1.0 : 0.4

    readonly property real ratio: Math.max(0, Math.min(1, (value - from) / Math.max(1, to - from)))
    readonly property real keyStep: Math.max(1, Math.round((to - from) / 50))

    function setFromX(px) {
        var r = Math.max(0, Math.min(1, px / Math.max(1, width)))
        var next = Math.round(root.from + r * (root.to - root.from))
        if (next !== root.value) {
            root.moved(next)
        }
    }

    function nudge(delta) {
        var next = Math.max(root.from, Math.min(root.to, Math.round(root.value + delta)))
        if (next !== root.value) {
            root.moved(next)
        }
    }

    Keys.onPressed: function(event) {
        if (!root.enabled) {
            return
        }
        if (event.key === Qt.Key_Left || event.key === Qt.Key_Down) {
            root.nudge(-root.keyStep)
            event.accepted = true
        } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Up) {
            root.nudge(root.keyStep)
            event.accepted = true
        } else if (event.key === Qt.Key_PageDown) {
            root.nudge(-root.keyStep * 5)
            event.accepted = true
        } else if (event.key === Qt.Key_PageUp) {
            root.nudge(root.keyStep * 5)
            event.accepted = true
        } else if (event.key === Qt.Key_Home) {
            root.nudge(root.from - root.value)
            event.accepted = true
        } else if (event.key === Qt.Key_End) {
            root.nudge(root.to - root.value)
            event.accepted = true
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
        border.width: root.activeFocus ? 2 : 1
        border.color: sliderMouse.containsMouse || sliderMouse.pressed || root.activeFocus ? Theme.gold : Theme.steelShadow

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
        color: sliderMouse.containsMouse || sliderMouse.pressed || root.activeFocus ? Theme.parchment : Theme.steel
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
        onPressed: function(mouse) {
            root.forceActiveFocus()
            root.setFromX(mouse.x)
        }
        onPositionChanged: {
            if (pressed) {
                root.setFromX(mouse.x)
            }
        }
    }
}
