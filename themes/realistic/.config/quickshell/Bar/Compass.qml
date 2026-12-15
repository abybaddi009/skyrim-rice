import QtQuick
import Quickshell
import "../Core"

Item {
    id: root

    property var holds: Holds.holds
    property int activeWorkspace: Holds.activeWorkspace
    property int hoveredId: -1
    property int hoverLabelWidth: 84
    readonly property var romanNumerals: ["I", "II", "III", "IV", "V", "VI", "VII", "VIII"]

    function romanFor(id) {
        var n = Number(id)
        if (isFinite(n) && n >= 1 && n <= romanNumerals.length) {
            return romanNumerals[Math.round(n) - 1]
        }
        return String(id === undefined || id === null ? "" : id)
    }

    implicitHeight: Theme.barHeight
    implicitWidth: ticks.implicitWidth + hoverLabelWidth + 8

    Row {
        id: ticks
        anchors.verticalCenter: parent.verticalCenter
        spacing: 0

        Repeater {
            model: root.holds

            delegate: Item {
                id: cell
                required property var modelData

                readonly property bool active: Number(modelData.id) === Number(root.activeWorkspace)
                readonly property bool hovered: mouse.containsMouse

                width: 34
                height: Theme.barHeight

                Rectangle {
                    anchors.fill: parent
                    color: cell.hovered
                        ? Qt.rgba(Theme.bronze.r, Theme.bronze.g, Theme.bronze.b, 0.14)
                        : "transparent"
                }

                Rectangle {
                    visible: cell.active
                    width: 4
                    height: 4
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: 5
                    rotation: 45
                    color: Theme.gold
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: cell.active ? 2 : 1
                    text: root.romanFor(cell.modelData.id)
                    color: cell.active
                        ? Theme.gold
                        : (cell.hovered ? Theme.parchment : Theme.steel)
                    font.family: Theme.fontBody
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1
                    font.capitalization: Font.AllUppercase
                }

                Rectangle {
                    visible: cell.active
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 3
                    width: 22
                    height: 1
                    color: Theme.stone
                }

                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton

                    onClicked: Holds.activateWorkspace(cell.modelData.id)
                    onEntered: root.hoveredId = Number(cell.modelData.id)
                    onExited: {
                        if (root.hoveredId === Number(cell.modelData.id)) {
                            root.hoveredId = -1
                        }
                    }
                }
            }
        }
    }

    Item {
        anchors.left: ticks.right
        anchors.leftMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        width: root.hoverLabelWidth
        height: root.height

        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            text: {
                var hovered = root.hoveredId > 0 ? Holds.holdById(root.hoveredId) : null
                return hovered ? String(hovered.hold || "") : ""
            }
            color: Theme.bronze
            font.family: Theme.fontDisplay
            font.pixelSize: 9
            font.weight: Font.DemiBold
            font.letterSpacing: 1.5
            elide: Text.ElideRight
        }
    }
}
