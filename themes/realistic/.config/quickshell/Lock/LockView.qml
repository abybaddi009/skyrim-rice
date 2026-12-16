import QtQuick
import Quickshell
import "../Core"

// Shared lock rendering. Used both inside each WlSessionLockSurface and by
// the SKYRIM_LOCK_PREVIEW overlay, so the preview proves the real UI.
Item {
    id: root

    readonly property real s: height > 0 ? Math.min(1.0, height / 1080.0) : 1.0
    readonly property string compositePath: {
        var scene = String(Holds.currentScene || "")
        return scene !== "" ? Paths.lockComposite(scene) : ""
    }
    property bool compositeFailed: false
    property bool wordwallFailed: false
    property bool updatingInput: false

    // A suspend removes every keyboard, so Qt drops the window's focus item
    // when its wl_keyboard is destroyed. Reclaim it when the lock surface is
    // still visible; this only sets active focus inside this window and cannot
    // pull focus from another window or monitor.
    readonly property Item windowFocusItem: Window.activeFocusItem
    onWindowFocusItemChanged: {
        if (visible && !windowFocusItem) {
            Qt.callLater(requestFocus)
        }
    }

    onCompositePathChanged: compositeFailed = false

    function clearInput() {
        if (passwordInput.text === "") {
            return
        }
        updatingInput = true
        passwordInput.text = ""
        updatingInput = false
    }

    function requestFocus() {
        if (!visible) {
            return
        }
        passwordInput.forceActiveFocus()
    }

    function submit() {
        if (LockController.authBusy) {
            return
        }
        if (passwordInput.text.length === 0) {
            passwordInput.forceActiveFocus()
            return
        }
        LockController.submitPassword()
    }

    // Base color: final fallback when neither lockframes nor art is present.
    Rectangle {
        anchors.fill: parent
        color: Theme.night
        z: 0
    }

    // Alternating frame layers, 1 fps with a 0.5 s crossfade, matching the
    // Quickshell 1 fps lock frame loop.
    Image {
        id: frameA
        anchors.fill: parent
        source: LockController.frameA !== "" ? Paths.fileUrl(LockController.frameA) : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: false
        cache: false
        smooth: true
        visible: LockController.hasFrames
        opacity: LockController.frontA ? 1.0 : 0.0
        z: 0

        Behavior on opacity {
            NumberAnimation {
                duration: 500
                easing.type: Easing.Linear
            }
        }
    }

    Image {
        id: frameB
        anchors.fill: parent
        source: LockController.frameB !== "" ? Paths.fileUrl(LockController.frameB) : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: false
        cache: false
        smooth: true
        visible: LockController.hasFrames
        opacity: LockController.frontA ? 0.0 : 1.0
        z: 0

        Behavior on opacity {
            NumberAnimation {
                duration: 500
                easing.type: Easing.Linear
            }
        }
    }

    // No lockframes: active hold's lock composite, then the wordwall plate,
    // then the Theme.night base above.
    Image {
        id: compositeImage
        anchors.fill: parent
        source: root.compositePath !== "" && LockController.framesScanned && !LockController.hasFrames
            ? Paths.fileUrl(root.compositePath) : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: false
        cache: false
        smooth: true
        visible: LockController.framesScanned && !LockController.hasFrames
            && root.compositePath !== "" && !root.compositeFailed
        z: 0

        onStatusChanged: {
            if (status === Image.Error) {
                root.compositeFailed = true
            }
        }
    }

    Image {
        id: wordwallImage
        anchors.fill: parent
        source: Paths.fileUrl(Paths.lockWordwall)
        fillMode: Image.PreserveAspectCrop
        asynchronous: false
        cache: false
        smooth: true
        visible: LockController.framesScanned && !LockController.hasFrames
            && (root.compositePath === "" || root.compositeFailed) && !root.wordwallFailed
        z: 0

        onStatusChanged: {
            if (status === Image.Error) {
                root.wordwallFailed = true
            }
        }
    }

    // Full-surface click target and cursor hider.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        hoverEnabled: true
        cursorShape: Qt.BlankCursor
        z: 10
        onClicked: passwordInput.forceActiveFocus()
    }

    // Clock: Cinzel 76, centred at screen centre - 418px (1920x1080).
    Text {
        id: clock
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -418 * root.s
        text: LockController.clockText
        color: Theme.parchment
        font.family: Theme.fontDisplay
        font.pixelSize: 76 * root.s
        z: 3

        Text {
            anchors.fill: parent
            anchors.leftMargin: 2 * root.s
            anchors.topMargin: 2 * root.s
            text: parent.text
            color: Qt.rgba(0, 0, 0, 0.55)
            font.family: parent.font.family
            font.pixelSize: parent.font.pixelSize
            font.weight: parent.font.weight
            font.letterSpacing: parent.font.letterSpacing
            z: -1
        }
    }

    // Active hold, small gold Cinzel just above the Tamrielic date below
    // the centred logo.
    Text {
        id: holdLabel
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 313 * root.s
        text: String(Holds.activeHoldName || "—")
        color: Theme.gold
        font.family: Theme.fontDisplay
        font.pixelSize: 11 * root.s
        font.weight: Font.Medium
        font.letterSpacing: 4 * root.s
        z: 3

        Text {
            anchors.fill: parent
            anchors.leftMargin: 2 * root.s
            anchors.topMargin: 2 * root.s
            text: parent.text
            color: Qt.rgba(0, 0, 0, 0.55)
            font.family: parent.font.family
            font.pixelSize: parent.font.pixelSize
            font.weight: parent.font.weight
            font.letterSpacing: parent.font.letterSpacing
            z: -1
        }
    }

    // Tamrielic date: Oswald 16 steel at screen centre + 334px.
    Text {
        id: dateLabel
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 334 * root.s
        text: LockController.dateText
        color: Theme.steel
        font.family: Theme.fontBody
        font.pixelSize: 16 * root.s
        z: 3

        Text {
            anchors.fill: parent
            anchors.leftMargin: 2 * root.s
            anchors.topMargin: 2 * root.s
            text: parent.text
            color: Qt.rgba(0, 0, 0, 0.55)
            font.family: parent.font.family
            font.pixelSize: parent.font.pixelSize
            font.weight: parent.font.weight
            font.letterSpacing: parent.font.letterSpacing
            z: -1
        }
    }

    // Inline auth state between the date and the channel: gold while
    // authenticating, ember for denial/PAM errors, teal on success.
    Text {
        id: authLabel
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 380 * root.s
        width: Math.min(parent.width - 40, 560 * root.s)
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        visible: text.length > 0
        text: LockController.authMessage
        color: LockController.authState === "success"
            ? Theme.teal
            : (LockController.authState === "authenticating" ? Theme.gold : Theme.ember)
        font.family: Theme.fontBody
        font.pixelSize: 12 * root.s
        font.letterSpacing: 2 * root.s
        z: 3

        Text {
            anchors.fill: parent
            anchors.leftMargin: 2 * root.s
            anchors.topMargin: 2 * root.s
            text: parent.text
            color: Qt.rgba(0, 0, 0, 0.55)
            font.family: parent.font.family
            font.pixelSize: parent.font.pixelSize
            font.weight: parent.font.weight
            font.letterSpacing: parent.font.letterSpacing
            z: -1
        }
    }

    // Stone password channel: 280x42, 2px rule, deep-water 85% fill,
    // square corners; gold focus, teal success, ember failure.
    Rectangle {
        id: channel
        width: 280 * root.s
        height: 42 * root.s
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 422 * root.s
        radius: 0
        color: Qt.rgba(Theme.deep.r, Theme.deep.g, Theme.deep.b, 0.85)
        border.width: Math.max(1, 2 * root.s)
        border.color: {
            if (LockController.authState === "success") {
                return Theme.teal
            }
            if (LockController.authState === "denied"
                    || LockController.authState === "maxTries"
                    || LockController.authState === "error") {
                return Theme.ember
            }
            if (passwordInput.activeFocus || LockController.authState === "authenticating") {
                return Theme.gold
            }
            return Theme.steel
        }
        z: 3

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            onClicked: passwordInput.forceActiveFocus()
        }

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 14 * root.s
            anchors.verticalCenter: parent.verticalCenter
            visible: passwordInput.text.length === 0
            text: "Speak, Dragonborn"
            color: Theme.steel
            font.family: Theme.fontDisplay
            font.pixelSize: 16 * root.s

            Text {
                anchors.fill: parent
                anchors.leftMargin: 2 * root.s
                anchors.topMargin: 2 * root.s
                text: parent.text
                color: Qt.rgba(0, 0, 0, 0.55)
                font.family: parent.font.family
                font.pixelSize: parent.font.pixelSize
                font.weight: parent.font.weight
                font.letterSpacing: parent.font.letterSpacing
                z: -1
            }
        }

        Text {
            anchors.left: passwordInput.left
            anchors.leftMargin: 2 * root.s
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: 2 * root.s
            visible: passwordInput.text.length > 0
            text: Array(passwordInput.text.length + 1).join("•")
            color: Qt.rgba(0, 0, 0, 0.55)
            font.family: Theme.fontBody
            font.pixelSize: 16 * root.s
            font.letterSpacing: 4 * root.s
        }

        TextInput {
            id: passwordInput
            anchors.fill: parent
            anchors.leftMargin: 14 * root.s
            anchors.rightMargin: 14 * root.s
            verticalAlignment: TextInput.AlignVCenter
            font.family: Theme.fontBody
            font.pixelSize: 16 * root.s
            font.letterSpacing: 4 * root.s
            color: Theme.parchment
            echoMode: TextInput.Password
            passwordCharacter: "•"
            selectByMouse: false
            activeFocusOnPress: true
            readOnly: LockController.authBusy
            clip: true
            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhHiddenText
            cursorVisible: activeFocus && !readOnly

            onAccepted: root.submit()
            onTextChanged: {
                if (!root.updatingInput && text.length > 0) {
                    LockController.clearFailure()
                }
            }
        }
    }

    // Caps-lock cue beneath the input, ember Oswald 13, fed by the existing
    // scripts/caps-lock.sh helper (LED with compositor fallback).
    Text {
        id: capsLabel
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 470 * root.s
        text: LockController.capsCue
        visible: text.length > 0
        color: Theme.ember
        font.family: Theme.fontBody
        font.pixelSize: 13 * root.s
        font.letterSpacing: 2 * root.s
        z: 3

        Text {
            anchors.fill: parent
            anchors.leftMargin: 2 * root.s
            anchors.topMargin: 2 * root.s
            text: parent.text
            color: Qt.rgba(0, 0, 0, 0.55)
            font.family: parent.font.family
            font.pixelSize: parent.font.pixelSize
            font.weight: parent.font.weight
            font.letterSpacing: parent.font.letterSpacing
            z: -1
        }
    }

    Timer {
        id: focusTimer
        interval: 40
        repeat: false
        onTriggered: root.requestFocus()
    }

    Connections {
        target: LockController

        function onResponseRequested() {
            if (passwordInput.text.length > 0) {
                LockController.respondPassword(passwordInput.text)
            }
        }

        function onAuthFailed() {
            root.clearInput()
            focusTimer.restart()
        }

        function onAuthSucceeded() {
            root.clearInput()
        }

        function onResetInput() {
            root.clearInput()
        }
    }

    Component.onCompleted: {
        LockController.registerView()
        focusTimer.restart()
    }

    Component.onDestruction: {
        LockController.unregisterView()
    }
}
