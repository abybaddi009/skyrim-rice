import QtQuick
import Quickshell
import Quickshell.Wayland
import "../Core"

PanelWindow {
    id: osdRoot

    anchors {
        bottom: true
    }
    margins {
        bottom: 128
    }
    implicitWidth: 380
    implicitHeight: 88
    color: "transparent"
    exclusiveZone: 0
    focusable: false
    visible: windowVisible

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "skyrim-osd"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    property bool shown: false
    property bool windowVisible: false
    property string kind: "volume"
    property string rawValue: "0"

    readonly property bool micKind: kind === "microphone" || kind === "microphone-muted"
    readonly property bool muted: kind === "volume-muted" || kind === "microphone-muted"
    readonly property real percent: {
        var n = parseFloat(String(rawValue).replace("%", ""))
        if (isNaN(n)) {
            return 0
        }
        return Math.max(0, Math.min(100, n))
    }
    readonly property int percentInt: Math.round(percent)
    readonly property real fillRatio: {
        if (kind === "microphone") {
            return 1
        }
        if (kind === "microphone-muted") {
            return 0
        }
        return percent / 100
    }
    readonly property string labelText: {
        if (kind === "brightness") {
            return "BRIGHTNESS"
        }
        if (micKind) {
            return "MICROPHONE"
        }
        return "VOLUME"
    }
    readonly property string valueText: {
        if (micKind) {
            return muted ? "MUTED" : "LIVE"
        }
        if (muted) {
            return "MUTED " + percentInt + "%"
        }
        return percentInt + "%"
    }
    readonly property color accentColor: muted
        ? Theme.ember
        : (micKind ? Theme.teal : Theme.gold)
    readonly property string iconSource: {
        if (kind === "microphone") {
            return Paths.fileUrl(Paths.asset("ui/mic-24.png"))
        }
        if (kind === "microphone-muted") {
            return Paths.fileUrl(Paths.asset("ui/mic-muted-24.png"))
        }
        if (kind === "brightness") {
            return Paths.fileUrl(Paths.asset("ui/brightness-24.png"))
        }
        return Paths.fileUrl(Paths.waybarIcon("volume.png"))
    }

    function showOsd(kindName, value) {
        var candidate = (kindName === undefined || kindName === null) ? "" : String(kindName)
        if (["volume", "volume-muted", "microphone", "microphone-muted", "brightness"].indexOf(candidate) < 0) {
            return
        }
        osdRoot.kind = candidate
        osdRoot.rawValue = (value === undefined || value === null) ? "" : String(value)
        fadeOutTimer.stop()
        osdRoot.windowVisible = true
        osdRoot.shown = true
        hideTimer.restart()
    }

    Timer {
        id: hideTimer
        interval: 1400
        repeat: false
        onTriggered: {
            osdRoot.shown = false
            fadeOutTimer.restart()
        }
    }

    Timer {
        id: fadeOutTimer
        interval: Theme.motionDuration + 30
        repeat: false
        onTriggered: {
            if (!osdRoot.shown) {
                osdRoot.windowVisible = false
            }
        }
    }

    Item {
        id: panel
        anchors.fill: parent
        opacity: osdRoot.shown ? 1 : 0
        Behavior on opacity {
            NumberAnimation {
                duration: Theme.motionDuration
                easing.type: Theme.motionEase
            }
        }

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(Theme.deep.r, Theme.deep.g, Theme.deep.b, 0.96)
            radius: 0
        }

        BorderImage {
            anchors.fill: parent
            source: Paths.fileUrl(Paths.themeRoot + "/.config/swaync/stone-edge.png")
            border.left: 1
            border.right: 1
            border.top: 1
            border.bottom: 1
            horizontalTileMode: BorderImage.Repeat
            verticalTileMode: BorderImage.Repeat
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 1
            anchors.rightMargin: 1
            anchors.topMargin: 1
            height: 1
            color: Qt.rgba(Theme.steel.r, Theme.steel.g, Theme.steel.b, 0.18)
        }

        Item {
            id: header
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            anchors.topMargin: 14
            height: 26

            Image {
                id: kindIcon
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 24
                height: 24
                source: osdRoot.iconSource
                sourceSize.width: 24
                sourceSize.height: 24
                fillMode: Image.PreserveAspectFit
                smooth: true
                opacity: osdRoot.muted ? 0.72 : 1.0
            }

            Rectangle {
                visible: osdRoot.kind === "volume-muted"
                anchors.centerIn: kindIcon
                width: 28
                height: 1
                rotation: -45
                color: Theme.ember
            }

            Text {
                id: osdLabel
                anchors.left: kindIcon.right
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                text: osdRoot.labelText
                color: Theme.parchment
                font.family: Theme.fontBody
                font.pixelSize: 12
                font.weight: Font.Medium
                font.letterSpacing: 2.4
            }

            Text {
                id: valueLabel
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: osdRoot.valueText
                color: osdRoot.accentColor
                font.family: Theme.fontBody
                font.pixelSize: 15
                font.weight: Font.DemiBold
                font.letterSpacing: 1.2
            }
        }

        Item {
            id: barTrack
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            anchors.top: parent.top
            anchors.topMargin: 54
            height: 12

            readonly property int segCount: 24
            readonly property real segGap: 3
            readonly property real segWidth: (width - (segCount - 1) * segGap) / segCount
            property int filledCount: Math.round(osdRoot.fillRatio * segCount)

            Repeater {
                model: barTrack.segCount

                delegate: Rectangle {
                    id: segment
                    required property int index

                    x: index * (barTrack.segWidth + barTrack.segGap)
                    y: 0
                    width: barTrack.segWidth
                    height: barTrack.height
                    radius: 0
                    color: index < barTrack.filledCount ? osdRoot.accentColor : Theme.steelShadow
                    opacity: index < barTrack.filledCount ? 0.96 : 0.55
                }
            }
        }
    }
}
