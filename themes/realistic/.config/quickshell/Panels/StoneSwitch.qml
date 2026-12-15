import QtQuick
import "../Core"

Item {
    id: root

    property bool checked: false
    property bool enabled: true
    signal toggled(bool value)

    implicitWidth: 38
    implicitHeight: 20
    width: 38
    height: 20
    opacity: enabled ? 1.0 : 0.35

    Rectangle {
        anchors.fill: parent
        radius: 0
        color: root.checked ? Theme.gold : Theme.night
        border.width: 1
        border.color: root.checked
            ? Theme.gold
            : (switchMouse.containsMouse ? Theme.steel : Theme.steelShadow)

        Rectangle {
            width: 14
            height: 14
            y: 2
            x: root.checked ? parent.width - width - 2 : 2
            radius: 0
            color: root.checked ? Theme.night : Theme.steel
            Behavior on x {
                NumberAnimation {
                    duration: Theme.motionDuration
                    easing.type: Theme.motionEase
                }
            }
        }
    }

    MouseArea {
        id: switchMouse
        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton
        onClicked: root.toggled(!root.checked)
    }
}
