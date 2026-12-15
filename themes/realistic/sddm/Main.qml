// ~/.config/sddm/themes/skyrim-realistic/Main.qml - SKYRIM RICE
//
// Login surface for the realistic pass. It mirrors themes/realistic's
// lock screen: the same Oswald clock, Tamrielic date, steel password channel,
// ember caps lock cue, and the live lock video frames cross-faded at 1 fps.
// The greeter runs as the sddm user, so it cannot run the hold/date scripts;
// the Tamrielic date is computed here from the same 360-day rule.

import QtQuick
import QtQuick.Window
import SddmComponents 2.0
import "frames.js" as FrameList

Rectangle {
    id: root

    width: Screen.width
    height: Screen.height
    color: "#0a1218"

    readonly property real s: Math.min(1, height / 1080)
    readonly property var frames: FrameList.frames || []
    readonly property bool animated: frames.length > 1
    readonly property color parchment: "#e6dccb"
    readonly property color steel: "#8b99a5"
    readonly property color ember: "#d98e5c"

    readonly property var months: [
        "Morning Star", "Sun's Dawn", "First Seed", "Rain's Hand",
        "Second Seed", "Mid Year", "Sun's Height", "Last Seed",
        "Hearthfire", "Frostfall", "Sun's Dusk", "Evening Star"
    ]

    property string timeText: Qt.formatTime(new Date(), "hh:mm")
    property string dateText: tamrielDate(false)
    property string errorText: ""
    property bool loggingIn: false
    property int currentFrame: 0
    property bool aIsCurrent: true
    property bool fading: false

    property string userName: userList.currentItem
                             ? userList.currentItem.userName
                             : (userModel.lastUser || "")
    property string displayName: userList.currentItem
                                ? (userList.currentItem.realName || userList.currentItem.userName)
                                : (userModel.lastUser || "")

    TextConstants { id: textConstants }

    FontLoader { id: oswald; source: "fonts/Oswald.ttf" }
    FontLoader { id: cinzel; source: "fonts/Cinzel.ttf" }

    function ordinal(n) {
        var mod100 = n % 100
        if (mod100 >= 10 && mod100 <= 20)
            return n + "th"
        var mod10 = n % 10
        return n + (mod10 === 1 ? "st" : mod10 === 2 ? "nd" : mod10 === 3 ? "rd" : "th")
    }

    function tamrielDate(short) {
        var now = new Date()
        var year = now.getFullYear()
        var dayOfYear = Math.floor(
            (Date.UTC(year, now.getMonth(), now.getDate()) - Date.UTC(year, 0, 1)) / 86400000
        ) + 1
        var day = Math.floor(dayOfYear * 360 / 366) % 30 + 1
        var month = Math.floor(dayOfYear * 12 / 366) % 12
        var name = root.months[month]
        if (short)
            return (day < 10 ? "0" + day : "" + day) + " " + name.toUpperCase() + " · 4E 201"
        return ordinal(day) + " of " + name + ", 4E 201"
    }

    function cycleUser() {
        if (userList.count < 2)
            return
        userList.currentIndex = (userList.currentIndex + 1) % userList.count
        password.forceActiveFocus()
    }

    function cycleSession(step) {
        if (sessionList.count < 1)
            return
        var delta = step === undefined ? 1 : step
        sessionList.currentIndex = (sessionList.currentIndex + delta + sessionList.count) % sessionList.count
        password.forceActiveFocus()
    }

    function doLogin() {
        if (loggingIn)
            return
        var name = userName
        if (name.length === 0) {
            password.forceActiveFocus()
            return
        }
        errorText = ""
        loggingIn = true
        sddm.login(name, password.text, sessionList.currentIndex)
    }

    function advanceFrame() {
        if (!root.animated || root.fading)
            return
        var incoming = root.aIsCurrent ? frameB : frameA
        var outgoing = root.aIsCurrent ? frameA : frameB
        if (incoming.status !== Image.Ready)
            return
        incoming.z = 1
        outgoing.z = 0
        incoming.opacity = 0
        fadeIn.target = incoming
        fadeIn.start()
    }

    function finishFrameFade() {
        var incoming = root.aIsCurrent ? frameB : frameA
        var outgoing = root.aIsCurrent ? frameA : frameB
        root.aIsCurrent = !root.aIsCurrent
        root.currentFrame = (root.currentFrame + 1) % root.frames.length
        outgoing.opacity = 0
        outgoing.z = 0
        outgoing.source = "frames/" + root.frames[(root.currentFrame + 1) % root.frames.length]
        incoming.z = 0
        root.fading = false
    }

    // The lock reloads one 1 fps frame and dissolves it over 0.5 s. These two
    // images alternate so the next frame is decoded before the fade starts;
    // frames.js is empty when the installer could not extract the video, in
    // which case background.png remains visible.
    Image {
        id: staticBackground
        anchors.fill: parent
        source: root.animated ? "" : (config.background || "background.png")
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
        visible: !root.animated
    }

    Image {
        id: frameA
        anchors.fill: parent
        source: root.animated ? "frames/" + root.frames[0] : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: false
        cache: false
        smooth: true
        opacity: root.animated ? 1 : 0
    }

    Image {
        id: frameB
        anchors.fill: parent
        source: root.animated ? "frames/" + root.frames[1 % root.frames.length] : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: false
        cache: false
        smooth: true
        opacity: 0
    }

    NumberAnimation {
        id: fadeIn
        property: "opacity"
        from: 0
        to: 1
        duration: 500
        easing.type: Easing.Linear
        onStarted: root.fading = true
        onFinished: root.finishFrameFade()
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.animated
        onTriggered: root.advanceFrame()
    }

    // Cinematic vignette; keeps the clock and the lower stack legible over
    // the lock frame without flattening the painting.
    Rectangle {
        anchors.fill: parent
        z: 2
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.28) }
            GradientStop { position: 0.30; color: "transparent" }
            GradientStop { position: 0.68; color: "transparent" }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.55) }
        }
    }

    Text {
        id: clock
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -418 * root.s
        text: root.timeText
        font.family: oswald.name
        font.pixelSize: 76 * root.s
        color: root.parchment
        z: 3

        Text {
            anchors.fill: parent
            anchors.leftMargin: 2 * root.s
            anchors.topMargin: 2 * root.s
            text: parent.text
            font.family: oswald.name
            font.pixelSize: 76 * root.s
            color: Qt.rgba(0, 0, 0, 0.55)
            z: -1
        }
    }

    Text {
        id: dateLabel
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 334 * root.s
        text: root.dateText
        font.family: oswald.name
        font.pixelSize: 16 * root.s
        color: root.steel
        z: 3

        Text {
            anchors.fill: parent
            anchors.leftMargin: 2 * root.s
            anchors.topMargin: 2 * root.s
            text: parent.text
            font.family: oswald.name
            font.pixelSize: 16 * root.s
            color: Qt.rgba(0, 0, 0, 0.55)
            z: -1
        }
    }

    // The lock has only a password channel; the greeter adds the Dragonborn
    // name above it. Click (or Up/Down in the field) cycles users.
    Item {
        id: userRow
        width: 440 * root.s
        height: userLabel.implicitHeight
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 378 * root.s
        z: 3

        Text {
            id: userLabel
            anchors.centerIn: parent
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: (userList.count > 1 ? "‹  " : "")
                  + "DRAGONBORN · " + (root.displayName.length > 0 ? root.displayName.toUpperCase() : "—")
                  + (userList.count > 1 ? "  ›" : "")
            font.family: oswald.name
            font.pixelSize: 13 * root.s
            font.letterSpacing: 2 * root.s
            color: userMouse.containsMouse && userList.count > 1 ? root.ember : root.steel
        }

        MouseArea {
            id: userMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: userList.count > 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: root.cycleUser()
        }
    }

    Rectangle {
        id: passwordFrame
        width: 280 * root.s
        height: 42 * root.s
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 422 * root.s
        color: Qt.rgba(10 / 255, 18 / 255, 24 / 255, 0.85)
        radius: 0
        border.width: 2 * root.s
        border.color: keyboard.capsLock
                      ? root.ember
                      : (password.activeFocus ? "#b8b0a0" : root.steel)
        z: 3

        TextInput {
            id: password
            anchors.fill: parent
            anchors.leftMargin: 14 * root.s
            anchors.rightMargin: 84 * root.s
            verticalAlignment: TextInput.AlignVCenter
            font.family: oswald.name
            font.pixelSize: 16 * root.s
            font.letterSpacing: 4 * root.s
            color: root.parchment
            echoMode: TextInput.Password
            passwordCharacter: "•"
            selectByMouse: true
            readOnly: root.loggingIn
            clip: true

            onAccepted: root.doLogin()
            onTextChanged: if (root.errorText !== "") root.errorText = ""

            Keys.onPressed: {
                if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
                    root.cycleUser()
                    event.accepted = true
                } else if (event.key === Qt.Key_Tab) {
                    root.cycleSession(1)
                    event.accepted = true
                } else if (event.key === Qt.Key_Backtab) {
                    root.cycleSession(-1)
                    event.accepted = true
                }
            }
        }

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 14 * root.s
            anchors.verticalCenter: parent.verticalCenter
            text: "Speak, Dragonborn"
            font.family: cinzel.name
            font.pixelSize: 16 * root.s
            color: root.steel
            visible: password.text.length === 0
        }

        Text {
            id: enterLabel
            anchors.right: parent.right
            anchors.rightMargin: 14 * root.s
            anchors.verticalCenter: parent.verticalCenter
            text: root.loggingIn ? "CHECKING" : "ENTER"
            font.family: oswald.name
            font.pixelSize: 11 * root.s
            font.letterSpacing: 2 * root.s
            color: enterMouse.containsMouse ? root.parchment : root.ember
            opacity: password.activeFocus || enterMouse.containsMouse ? 1.0 : 0.6
        }

        MouseArea {
            id: enterMouse
            anchors.fill: enterLabel
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.doLogin()
        }

        MouseArea {
            anchors.fill: parent
            z: -1
            onClicked: password.forceActiveFocus()
        }
    }

    Text {
        id: status
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 470 * root.s
        width: 440 * root.s
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: root.errorText !== ""
              ? root.errorText
              : (keyboard.capsLock ? "CAPS LOCK" : "")
        font.family: oswald.name
        font.pixelSize: 13 * root.s
        font.letterSpacing: 2 * root.s
        color: root.ember
        z: 3
    }

    // Session and power live at the screen edge, as they do on most greeters;
    // the centred lock stack keeps its geometry.
    Item {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 32 * root.s
        anchors.rightMargin: 32 * root.s
        anchors.bottomMargin: 22 * root.s
        height: 20 * root.s
        z: 3

        Item {
            id: sessionItem
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: sessionLabel.implicitWidth
            height: sessionLabel.implicitHeight

            Text {
                id: sessionLabel
                text: "SESSION · " + (sessionList.currentItem
                                      ? sessionList.currentItem.sName.toUpperCase()
                                      : "—")
                      + (sessionList.count > 1 ? "  ‹ ›" : "")
                font.family: oswald.name
                font.pixelSize: 12 * root.s
                font.letterSpacing: 2 * root.s
                color: sessionMouse.containsMouse && sessionList.count > 1 ? root.ember : root.steel
            }

            MouseArea {
                id: sessionMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: sessionList.count > 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.cycleSession(1)
            }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 22 * root.s

            Item {
                width: sleepLabel.implicitWidth
                height: sleepLabel.implicitHeight
                visible: sddm.canSuspend

                Text {
                    id: sleepLabel
                    text: "SLEEP"
                    font.family: oswald.name
                    font.pixelSize: 12 * root.s
                    font.letterSpacing: 2 * root.s
                    color: sleepMouse.containsMouse ? root.ember : root.steel
                }
                MouseArea {
                    id: sleepMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: sddm.suspend()
                }
            }

            Item {
                width: rebootLabel.implicitWidth
                height: rebootLabel.implicitHeight
                visible: sddm.canReboot

                Text {
                    id: rebootLabel
                    text: "RESTART"
                    font.family: oswald.name
                    font.pixelSize: 12 * root.s
                    font.letterSpacing: 2 * root.s
                    color: rebootMouse.containsMouse ? root.ember : root.steel
                }
                MouseArea {
                    id: rebootMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: sddm.reboot()
                }
            }

            Item {
                width: powerLabel.implicitWidth
                height: powerLabel.implicitHeight
                visible: sddm.canPowerOff

                Text {
                    id: powerLabel
                    text: "SHUT DOWN"
                    font.family: oswald.name
                    font.pixelSize: 12 * root.s
                    font.letterSpacing: 2 * root.s
                    color: powerMouse.containsMouse ? root.ember : root.steel
                }
                MouseArea {
                    id: powerMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: sddm.powerOff()
                }
            }
        }
    }

    // The hidden models supply the last user and session names without adding
    // any visible list chrome.
    ListView {
        id: userList
        model: userModel
        width: 1
        height: 1
        visible: false
        currentIndex: userModel.lastIndex >= 0 ? userModel.lastIndex : 0

        delegate: Item {
            property string userName: model.name || ""
            property string realName: model.realName || ""
        }
    }

    ListView {
        id: sessionList
        model: sessionModel
        width: 1
        height: 1
        visible: false
        currentIndex: sessionModel.lastIndex >= 0 ? sessionModel.lastIndex : 0

        delegate: Item {
            property string sName: model.name || ""
        }
    }

    Connections {
        target: sddm

        onLoginFailed: {
            password.text = ""
            root.loggingIn = false
            root.errorText = textConstants.loginFailed
            password.forceActiveFocus()
        }

        onInformationMessage: {
            root.loggingIn = false
            root.errorText = message
            password.forceActiveFocus()
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: true
        onTriggered: {
            root.timeText = Qt.formatTime(new Date(), "hh:mm")
            root.dateText = root.tamrielDate(false)
        }
    }

    Timer {
        interval: 250
        running: true
        onTriggered: password.forceActiveFocus()
    }
}
