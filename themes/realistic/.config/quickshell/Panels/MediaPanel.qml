import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import "../Core"
import "../Components"

Item {
    id: root

    width: 412
    height: 214

    readonly property bool panelVisible: ShellState.activePanel === "media"
    readonly property var players: (Mpris.players && Mpris.players.values) ? Mpris.players.values : []
    readonly property var player: {
        var list = players
        for (var i = 0; i < list.length; ++i) {
            if (list[i] && list[i].isPlaying) {
                return list[i]
            }
        }
        return list.length > 0 ? list[0] : null
    }
    readonly property bool hasPlayer: player !== null
    readonly property bool canPlay: hasPlayer && player.canPlay
    readonly property bool canPause: hasPlayer && player.canPause
    readonly property bool canStop: hasPlayer && player.canControl
    readonly property bool canNext: hasPlayer && player.canGoNext
    readonly property bool volumeSupported: hasPlayer && player.volumeSupported
    readonly property bool volumeEnabled: hasPlayer && player.canControl && player.volumeSupported
    readonly property real trackLength: (hasPlayer && player.lengthSupported && player.length > 0)
        ? player.length
        : 0
    readonly property bool seekEnabled: hasPlayer && player.canSeek
        && player.positionSupported && trackLength > 0

    readonly property string titleText: {
        if (!hasPlayer) {
            return "No media"
        }
        if (player.trackTitle && String(player.trackTitle) !== "") {
            return String(player.trackTitle)
        }
        return player.identity ? String(player.identity) : "Media"
    }
    readonly property string artistText: {
        if (!hasPlayer) {
            return ""
        }
        var artist = player.trackArtist ? String(player.trackArtist) : ""
        var album = player.trackAlbum ? String(player.trackAlbum) : ""
        if (artist !== "" && album !== "") {
            return artist + " · " + album
        }
        return artist !== "" ? artist : album
    }

    property bool seeking: false
    property real seekPreview: 0
    property bool volumeDragging: false
    property real volumePreview: 0

    readonly property real volumeLevel: hasPlayer
        ? Math.max(0, Math.min(1, player.volume))
        : 0
    readonly property real displayVolume: volumeDragging ? volumePreview : volumeLevel
    readonly property string volumeText: volumeSupported
        ? Math.round(displayVolume * 100) + "%"
        : "--"
    readonly property real displayPosition: {
        if (!hasPlayer || !player.positionSupported) {
            return 0
        }
        if (seeking) {
            return trackLength > 0 ? Math.max(0, Math.min(trackLength, seekPreview * trackLength)) : 0
        }
        var state = player.playbackState
        if (state === MprisPlaybackState.Stopped) {
            return 0
        }
        var position = player.position
        if (trackLength > 0) {
            return Math.max(0, Math.min(trackLength, position))
        }
        return Math.max(0, position)
    }
    readonly property real playbackRatio: {
        if (!seekEnabled) {
            return 0
        }
        if (seeking) {
            return Math.max(0, Math.min(1, seekPreview))
        }
        return trackLength > 0 ? Math.max(0, Math.min(1, displayPosition / trackLength)) : 0
    }

    function formatTime(seconds) {
        var value = Number(seconds)
        if (!isFinite(value) || value < 0) {
            return "0:00"
        }
        var total = Math.floor(value)
        var hrs = Math.floor(total / 3600)
        var mins = Math.floor((total % 3600) / 60)
        var secs = total % 60
        var secText = secs < 10 ? "0" + secs : String(secs)
        if (hrs > 0) {
            var minText = mins < 10 ? "0" + mins : String(mins)
            return hrs + ":" + minText + ":" + secText
        }
        return mins + ":" + secText
    }

    function playTrack() {
        if (root.canPlay) {
            root.player.play()
        }
    }

    function pauseTrack() {
        if (root.canPause) {
            root.player.pause()
        }
    }

    function stopTrack() {
        if (root.canStop) {
            root.player.stop()
        }
    }

    function nextTrack() {
        if (root.canNext) {
            root.player.next()
        }
    }

    function seekToFraction(fraction) {
        if (!root.seekEnabled) {
            return
        }
        var ratio = Math.max(0, Math.min(1, fraction))
        root.player.position = ratio * root.trackLength
    }

    function setVolumeFraction(fraction) {
        if (!root.volumeEnabled) {
            return
        }
        root.player.volume = Math.max(0, Math.min(1, fraction))
    }

    component MediaButton: Item {
        id: button
        property string glyph: ""
        property bool active: true
        property bool highlight: false
        signal activated()

        width: 30
        height: 28
        opacity: active ? 1.0 : 0.35

        Rectangle {
            anchors.fill: parent
            anchors.topMargin: 3
            anchors.bottomMargin: 3
            color: mouse.containsMouse && button.active
                ? Qt.rgba(Theme.steel.r, Theme.steel.g, Theme.steel.b, 0.12)
                : "transparent"
        }

        Text {
            anchors.centerIn: parent
            text: button.glyph
            color: mouse.containsMouse && button.active
                ? Theme.gold
                : (button.highlight ? Theme.gold : Theme.steel)
            font.family: Theme.fontBody
            font.pixelSize: 13
            font.weight: Font.DemiBold
            font.letterSpacing: 1
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            enabled: button.active
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: button.activated()
        }
    }

    // Keep the layer surface transparent outside the carved stone silhouette;
    // only fill the interior inside StoneFrame's inner edge.
    Rectangle {
        anchors.fill: parent
        anchors.margins: 22
        color: Theme.night
    }

    // Swallow clicks on blank panel space so they do not reach the outside
    // click-to-close overlay behind it.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: {}
    }

    StoneFrame {
        anchors.fill: parent
        borderWidth: 22
    }

    Item {
        id: content
        anchors.fill: parent
        anchors.leftMargin: 30
        anchors.rightMargin: 30
        anchors.topMargin: 27
        anchors.bottomMargin: 27

        Item {
            id: header
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 18

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "NOW PLAYING"
                color: Theme.gold
                font.family: Theme.fontBody
                font.pixelSize: 10
                font.weight: Font.DemiBold
                font.letterSpacing: 2
            }

            Item {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 20
                height: 18

                Rectangle {
                    anchors.fill: parent
                    color: closeMouse.containsMouse
                        ? Qt.rgba(Theme.steel.r, Theme.steel.g, Theme.steel.b, 0.12)
                        : "transparent"
                }

                Text {
                    anchors.centerIn: parent
                    text: "×"
                    color: closeMouse.containsMouse ? Theme.gold : Theme.steel
                    font.family: Theme.fontBody
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                }

                MouseArea {
                    id: closeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ShellState.closePanel()
                }
            }
        }

        Text {
            id: trackTitle
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: header.bottom
            anchors.topMargin: 6
            text: root.titleText
            color: Theme.parchment
            font.family: Theme.fontBody
            font.pixelSize: 14
            font.weight: Font.DemiBold
            font.letterSpacing: 1
            elide: Text.ElideRight
        }

        Text {
            id: artistText
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: trackTitle.bottom
            anchors.topMargin: 1
            text: root.artistText
            color: Theme.steel
            font.family: Theme.fontAccent
            font.pixelSize: 12
            elide: Text.ElideRight
            visible: text !== ""
        }

        Item {
            id: seekArea
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: artistText.visible ? artistText.bottom : trackTitle.bottom
            anchors.topMargin: 7
            height: 28

            Item {
                id: seekBar
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 16
                enabled: root.seekEnabled
                opacity: root.seekEnabled ? 1.0 : 0.35

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 3
                    color: seekMouse.containsMouse ? Theme.steel : Theme.steelShadow

                    Rectangle {
                        width: parent.width * root.playbackRatio
                        height: parent.height
                        color: Theme.gold
                    }
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    x: Math.max(0, Math.min(seekBar.width - width, root.playbackRatio * (seekBar.width - width)))
                    width: 3
                    height: 11
                    color: root.seeking ? Theme.parchment : Theme.steel
                }

                MouseArea {
                    id: seekMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    preventStealing: true
                    enabled: root.seekEnabled
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

                    function ratioAt(px) {
                        return Math.max(0, Math.min(1, px / Math.max(1, width)))
                    }

                    onPressed: function(mouse) {
                        root.seeking = true
                        root.seekPreview = ratioAt(mouse.x)
                    }

                    onPositionChanged: function(mouse) {
                        if (pressed) {
                            root.seekPreview = ratioAt(mouse.x)
                        }
                    }

                    onReleased: function(mouse) {
                        var ratio = root.seekPreview
                        root.seekToFraction(ratio)
                        root.seeking = false
                    }

                    onCanceled: root.seeking = false
                }
            }

            Text {
                id: elapsed
                anchors.left: parent.left
                anchors.top: seekBar.bottom
                anchors.topMargin: 1
                text: root.formatTime(root.displayPosition)
                color: Theme.steel
                font.family: Theme.fontBody
                font.pixelSize: 9
                font.letterSpacing: 0.8
            }

            Text {
                anchors.right: parent.right
                anchors.top: seekBar.bottom
                anchors.topMargin: 1
                text: root.formatTime(root.trackLength)
                color: Theme.steel
                font.family: Theme.fontBody
                font.pixelSize: 9
                font.letterSpacing: 0.8
            }
        }

        Row {
            id: controls
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: seekArea.bottom
            anchors.topMargin: 5
            spacing: 10

            MediaButton {
                glyph: "\u25B6"
                active: root.canPlay
                highlight: root.hasPlayer && root.player.isPlaying
                onActivated: root.playTrack()
            }

            MediaButton {
                glyph: "❚❚"
                active: root.canPause
                onActivated: root.pauseTrack()
            }

            MediaButton {
                glyph: "\u25A0"
                active: root.canStop
                onActivated: root.stopTrack()
            }

            MediaButton {
                glyph: "\u23ED"
                active: root.canNext
                onActivated: root.nextTrack()
            }
        }

        Row {
            id: volumeRow
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: controls.bottom
            anchors.topMargin: 5
            spacing: 8
            height: 20

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "VOL"
                color: Theme.steel
                font.family: Theme.fontBody
                font.pixelSize: 9
                font.weight: Font.DemiBold
                font.letterSpacing: 1.5
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: 32
                horizontalAlignment: Text.AlignRight
                text: root.volumeText
                color: Theme.steel
                font.family: Theme.fontBody
                font.pixelSize: 10
                font.letterSpacing: 1
            }

            Item {
                id: volumeBar
                anchors.verticalCenter: parent.verticalCenter
                width: 120
                height: 20
                enabled: root.volumeEnabled
                opacity: root.volumeEnabled ? 1.0 : 0.35

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 3
                    color: volumeMouse.containsMouse ? Theme.steel : Theme.steelShadow

                    Rectangle {
                        width: parent.width * (root.volumeSupported ? root.displayVolume : 0)
                        height: parent.height
                        color: Theme.gold
                    }
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    x: Math.max(0, Math.min(volumeBar.width - width,
                        (root.volumeSupported ? root.displayVolume : 0) * (volumeBar.width - width)))
                    width: 3
                    height: 11
                    color: root.volumeDragging ? Theme.parchment : Theme.steel
                }

                MouseArea {
                    id: volumeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    preventStealing: true
                    enabled: root.volumeEnabled
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

                    function ratioAt(px) {
                        return Math.max(0, Math.min(1, px / Math.max(1, width)))
                    }

                    onPressed: function(mouse) {
                        root.volumeDragging = true
                        root.volumePreview = ratioAt(mouse.x)
                        root.setVolumeFraction(root.volumePreview)
                    }

                    onPositionChanged: function(mouse) {
                        if (pressed) {
                            root.volumePreview = ratioAt(mouse.x)
                            root.setVolumeFraction(root.volumePreview)
                        }
                    }

                    onReleased: function(mouse) {
                        root.volumeDragging = false
                    }

                    onCanceled: root.volumeDragging = false
                }
            }
        }
    }

    Timer {
        interval: 500
        repeat: true
        running: root.panelVisible && root.hasPlayer
            && root.player.positionSupported && root.player.isPlaying
        onTriggered: {
            if (root.player) {
                root.player.positionChanged()
            }
        }
    }
}
