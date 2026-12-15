import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import "../Core"

Item {
    id: root

    readonly property var players: (Mpris.players && Mpris.players.values) ? Mpris.players.values : []
    readonly property var player: players.length > 0 ? players[0] : null
    readonly property bool hasPlayer: player !== null

    readonly property string trackText: {
        if (!player) {
            return ""
        }
        var title = player.trackTitle ? String(player.trackTitle) : ""
        var artist = player.trackArtist ? String(player.trackArtist) : ""
        if (title === "" && artist === "") {
            return player.identity ? String(player.identity) : "Media"
        }
        if (artist !== "" && title !== "") {
            return artist + " · " + title
        }
        return artist !== "" ? artist : title
    }

    property bool hovered: false

    visible: hasPlayer
    implicitHeight: Theme.barHeight
    implicitWidth: hasPlayer ? row.implicitWidth : 0

    Row {
        id: row
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: (root.player && root.player.isPlaying) ? ">" : "||"
            color: Theme.gold
            font.family: Theme.fontBody
            font.pixelSize: 10
            font.weight: Font.DemiBold
            font.letterSpacing: 1
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 170)
            text: root.trackText
            color: root.hovered ? Theme.parchment : Theme.steel
            font.family: Theme.fontBody
            font.pixelSize: 11
            font.letterSpacing: 1
            elide: Text.ElideRight
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton

        onEntered: root.hovered = true
        onExited: root.hovered = false
        onClicked: {
            if (root.player && root.player.canTogglePlaying) {
                root.player.togglePlaying()
            }
        }
    }
}
