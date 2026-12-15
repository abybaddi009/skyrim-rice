import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import "../Core"

Item {
    id: root

    readonly property var players: (Mpris.players && Mpris.players.values) ? Mpris.players.values : []
    readonly property var player: players.length > 0 ? players[0] : null
    readonly property bool hasPlayer: player !== null
    readonly property bool playing: hasPlayer && player.isPlaying

    property int tick: 0
    property bool hovered: false

    visible: playing
    implicitHeight: Theme.barHeight
    implicitWidth: playing ? 42 : 0

    Rectangle {
        anchors.fill: parent
        anchors.topMargin: 4
        anchors.bottomMargin: 4
        color: root.hovered
            ? Qt.rgba(Theme.steel.r, Theme.steel.g, Theme.steel.b, 0.12)
            : "transparent"
    }

    Row {
        id: bars
        anchors.centerIn: parent
        height: 16
        spacing: 2

        Repeater {
            model: 10

            Item {
                width: 2
                height: 16

                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: root.playing
                        ? Math.max(2, Math.min(15, Math.round(
                            2 + (Math.abs(Math.sin(root.tick * 0.55 + index * 0.9)) * 0.65 +
                                 Math.abs(Math.sin(root.tick * 0.31 + index * 1.7)) * 0.35) * 13
                        )))
                        : 3 + ((index * 7) % 5)
                    color: root.playing ? Theme.gold : Theme.steel
                    opacity: root.playing ? 1.0 : 0.65

                    Behavior on height {
                        NumberAnimation {
                            duration: 70
                            easing.type: Easing.OutQuad
                        }
                    }
                }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.PointingHandCursor
        onEntered: root.hovered = true
        onExited: root.hovered = false
        onClicked: ShellState.togglePanel("media")
    }

    Timer {
        interval: 110
        repeat: true
        running: root.playing
        onTriggered: root.tick += 1
    }
}
