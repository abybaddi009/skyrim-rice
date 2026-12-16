pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import "../Core"

// Single shared lock state: frame loop, clock/date, caps LED cue, and PAM.
// LockView instances on every locked screen (and the safe preview overlay)
// all read from this one controller so timers and authentication are never
// duplicated. No IPC method unlocks; only a successful PAM conversation
// clears ShellState.locked.
QtObject {
    id: root

    readonly property bool previewMode: String(Quickshell.env("SKYRIM_LOCK_PREVIEW") || "") === "1"
    readonly property string pamUser: String(Quickshell.env("USER") || "")

    property int activeViewCount: 0
    readonly property bool active: activeViewCount > 0

    property var frames: []
    property bool framesScanned: false
    property int frameIndex: 0
    property string frameA: ""
    property string frameB: ""
    property bool frontA: true
    readonly property bool hasFrames: frames.length > 0 && frameA !== ""

    property string clockText: "--:--"
    property string dateText: ""

    property string capsCue: ""

    property bool authBusy: false
    property bool ignoringPam: false
    property string authState: "idle"
    property string authMessage: ""
    property bool responseSent: false

    // hypridle sets this around DPMS off/on: stop the lock's timers and frame
    // loop while the panel is dark, then resume on wake.
    property bool displayOff: false
    onDisplayOffChanged: {
        if (!root.active) {
            return
        }
        if (root.displayOff) {
            root.clockTimer.stop()
            root.frameTimer.stop()
            root.capsTimer.stop()
            if (root.capsProc.running) {
                root.capsProc.running = false
            }
            root.capsCue = ""
        } else {
            root.updateClock()
            root.clockTimer.start()
            if (root.frames.length > 1) {
                root.frameTimer.restart()
            }
            root.pollCaps()
            root.capsTimer.start()
        }
    }

    signal responseRequested()
    signal authFailed()
    signal authSucceeded()
    signal resetInput()

    function registerView() {
        activeViewCount += 1
        if (activeViewCount === 1) {
            startActive()
        }
    }

    function unregisterView() {
        if (activeViewCount > 0) {
            activeViewCount -= 1
        }
        if (activeViewCount === 0) {
            stopActive()
        }
    }

    function startActive() {
        frames = []
        framesScanned = false
        frameIndex = 0
        frameA = ""
        frameB = ""
        frontA = true
        capsCue = ""
        responseSent = false
        authBusy = false
        ignoringPam = false
        authState = "idle"
        authMessage = ""
        updateClock()
        if (!displayOff) {
            clockTimer.start()
            capsTimer.start()
            pollCaps()
        }
        scanFrames()
    }

    function stopActive() {
        clockTimer.stop()
        frameTimer.stop()
        capsTimer.stop()
        if (capsProc.running) {
            capsProc.running = false
        }
        capsCue = ""
        frames = []
        framesScanned = false
        frameIndex = 0
        frameA = ""
        frameB = ""
        frontA = true
        abortAuth()
        resetInput()
    }

    function updateClock() {
        var now = new Date()
        var hours = now.getHours()
        var minutes = now.getMinutes()
        clockText = (hours < 10 ? "0" : "") + hours + ":" + (minutes < 10 ? "0" : "") + minutes
        dateText = tamrielDate(now)
    }

    function ordinal(n) {
        var mod100 = n % 100
        if (mod100 >= 10 && mod100 <= 20) {
            return n + "th"
        }
        var mod10 = n % 10
        return n + (mod10 === 1 ? "st" : mod10 === 2 ? "nd" : mod10 === 3 ? "rd" : "th")
    }

    // Mirrors scripts/skyrim-date.py: 360-day year, 30-day months, 4E 201.
    function tamrielDate(now) {
        var months = [
            "Morning Star", "Sun's Dawn", "First Seed", "Rain's Hand",
            "Second Seed", "Mid Year", "Sun's Height", "Last Seed",
            "Hearthfire", "Frostfall", "Sun's Dusk", "Evening Star"
        ]
        var year = now.getFullYear()
        var dayOfYear = Math.floor(
            (Date.UTC(year, now.getMonth(), now.getDate()) - Date.UTC(year, 0, 1)) / 86400000
        ) + 1
        var day = Math.floor(dayOfYear * 360 / 366) % 30 + 1
        var month = Math.floor(dayOfYear * 12 / 366) % 12
        return ordinal(day) + " of " + months[month] + ", 4E 201"
    }

    function scanFrames() {
        if (framesScan.running) {
            return
        }
        framesScanned = false
        framesScan.command = [
            "sh", "-c",
            "find \"$1\" -maxdepth 1 -type f -name '*.jpg' -printf '%f\\n' 2>/dev/null | LC_ALL=C sort",
            "skyrim-lockframes",
            Paths.lockframesDir
        ]
        framesScan.running = true
    }

    function advanceFrame() {
        if (!root.active || frames.length < 2) {
            return
        }
        var next = frames[frameIndex % frames.length]
        frameIndex = (frameIndex + 1) % frames.length
        if (frontA) {
            frameB = next
            frontA = false
        } else {
            frameA = next
            frontA = true
        }
    }

    function pollCaps() {
        if (!root.active || capsProc.running) {
            return
        }
        capsProc.command = ["bash", Paths.script("caps-lock.sh")]
        capsProc.running = true
    }

    function submitPassword() {
        if (authBusy || pam.active) {
            return
        }
        authBusy = true
        ignoringPam = false
        responseSent = false
        authState = "authenticating"
        authMessage = "AUTHENTICATING..."
        var started = pam.start()
        if (!started) {
            authBusy = false
            authState = "error"
            authMessage = "PAM UNAVAILABLE"
            authFailed()
        }
    }

    // The password is never stored here: LockView reads it from its input
    // field and hands it straight to PAM for the pending prompt.
    function respondPassword(password) {
        if (!authBusy || responseSent || !pam.responseRequired) {
            return
        }
        responseSent = true
        pam.respond(String(password))
    }

    function clearFailure() {
        if (authState === "denied" || authState === "maxTries" || authState === "error") {
            authState = "idle"
            authMessage = ""
        }
    }

    function abortAuth() {
        ignoringPam = true
        responseSent = false
        authBusy = false
        if (pam.active) {
            pam.abort()
        }
        authState = "idle"
        authMessage = ""
    }

    // PAM can be left unanswered when a suspend or VT switch tears down the
    // console conversation. Give up after 25 s so the channel is not stuck.
    function authTimedOut() {
        if (!root.authBusy) {
            return
        }
        root.ignoringPam = true
        if (pam.active) {
            pam.abort()
        }
        root.responseSent = false
        root.authBusy = false
        root.authState = "error"
        root.authMessage = "AUTHENTICATION TIMED OUT"
        root.authFailed()
    }

    function handleCompleted(result) {
        if (!authBusy || ignoringPam) {
            return
        }
        authBusy = false
        responseSent = false
        if (result === PamResult.Success) {
            authState = "success"
            authMessage = "ACCESS GRANTED"
            authSucceeded()
            if (!root.previewMode && ShellState.locked) {
                ShellState.locked = false
            }
        } else if (result === PamResult.MaxTries) {
            authState = "maxTries"
            authMessage = "TOO MANY ATTEMPTS"
            authFailed()
        } else if (result === PamResult.Error) {
            authState = "error"
            authMessage = "PAM UNAVAILABLE"
            authFailed()
        } else {
            authState = "denied"
            authMessage = "WRONG PASSWORD"
            authFailed()
        }
    }

    property Timer clockTimer: Timer {
        interval: 1000
        repeat: true
        running: false
        onTriggered: root.updateClock()
    }

    property Timer frameTimer: Timer {
        interval: 1000
        repeat: true
        running: false
        onTriggered: root.advanceFrame()
    }

    property Timer capsTimer: Timer {
        interval: 200
        repeat: true
        running: false
        onTriggered: root.pollCaps()
    }

    property Timer authTimer: Timer {
        interval: 25000
        repeat: false
        running: root.authBusy
        onTriggered: root.authTimedOut()
    }

    // Failure text fades back to the clean prompt after a few seconds.
    property Timer failureTimer: Timer {
        interval: 4000
        repeat: false
        running: root.authState === "denied"
            || root.authState === "maxTries"
            || root.authState === "error"
        onTriggered: root.clearFailure()
    }

    property Process framesScan: Process {
        stdout: StdioCollector {
            id: framesOut
            waitForEnd: true
        }
        stderr: StdioCollector {
            id: framesErr
            waitForEnd: true
        }
        onExited: function(exitCode, exitStatus) {
            if (!root.active) {
                return
            }
            var list = []
            if (exitCode === 0) {
                var raw = String(framesOut.text || "")
                var lines = raw.split("\n")
                for (var i = 0; i < lines.length; ++i) {
                    var name = lines[i].trim()
                    if (name !== "" && /\.jpg$/i.test(name)) {
                        list.push(Paths.lockframesDir + "/" + name)
                    }
                }
            }
            root.frames = list
            root.framesScanned = true
            if (list.length > 0) {
                root.frameA = list[0]
                root.frameB = ""
                root.frontA = true
                root.frameIndex = list.length > 1 ? 1 : 0
                if (list.length > 1 && !root.displayOff) {
                    root.frameTimer.restart()
                }
            } else {
                root.frameTimer.stop()
            }
        }
    }

    property Process capsProc: Process {
        stdout: StdioCollector {
            id: capsOut
            waitForEnd: true
        }
        stderr: StdioCollector {
            id: capsErr
            waitForEnd: true
        }
        onExited: function(exitCode, exitStatus) {
            if (!root.active) {
                root.capsCue = ""
                return
            }
            root.capsCue = String(capsOut.text || "").trim()
        }
    }

    property PamContext pamContext: PamContext {
        id: pam

        config: "hyprlock"
        user: root.pamUser

        onPamMessage: function() {
            if (root.authBusy && pam.responseRequired) {
                root.responseSent = false
                root.responseRequested()
            }
        }

        onCompleted: function(result) {
            root.handleCompleted(result)
        }

        onError: function(error) {
            if (!root.authBusy || root.ignoringPam) {
                return
            }
            root.authBusy = false
            root.responseSent = false
            root.authState = "error"
            root.authMessage = "PAM UNAVAILABLE"
            root.authFailed()
        }
    }
}
