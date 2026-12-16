import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../Core"
import "../Clipboard"

PanelWindow {
    id: overlay

    readonly property bool isCalendar: ShellState.activePanel === "calendar"
    readonly property bool isControl: ShellState.activePanel === "control-center"
    readonly property bool isMedia: ShellState.activePanel === "media"
    readonly property bool isAtlas: ShellState.activePanel === "atlas"
    readonly property bool isJournal: ShellState.activePanel === "journal"
    readonly property bool isClipboard: ShellState.activePanel === "clipboard"
    readonly property bool active: isCalendar || isControl || isMedia || isAtlas || isJournal || isClipboard
    // Keyboard-driven panels and the control center/calendar capture the
    // keyboard while open so their focused controls can be traversed with
    // Tab and activated with Space/Enter; Escape closes them. The media pane
    // stays non-modal and leaves focus with the active window.
    readonly property bool wantsKeyboard: isJournal || isClipboard || isAtlas
        || isCalendar || isControl

    property bool clipboardPositioned: false
    property real clipboardX: 0
    property real clipboardY: 0

    anchors {
        top: true
        left: true
        right: true
        bottom: true
    }
    color: "transparent"
    exclusiveZone: -1
    visible: active

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "skyrim-panels"
    WlrLayershell.keyboardFocus: active && wantsKeyboard
        ? WlrKeyboardFocus.Exclusive
        : WlrKeyboardFocus.None

    function shiftCalendar(delta) {
        if (isCalendar) {
            calendarPanel.shiftMonth(delta)
        }
    }

    function journalState() {
        return journalPanel.stateJson()
    }

    function clipboardState() {
        return clipboardPanel.stateJson()
    }

    function requestClipboardCursor() {
        overlay.clipboardPositioned = false
        if (cursorProc.running) {
            cursorProc.queued = true
            return
        }
        cursorProc.queued = false
        cursorProc.running = true
    }

    function applyCursorReport(text, exitCode) {
        if (!overlay.isClipboard) {
            return
        }
        var hasCursor = false
        var gx = 0
        var gy = 0
        if (exitCode === 0) {
            try {
                var parsed = JSON.parse(String(text || ""))
                gx = Number(parsed.x)
                gy = Number(parsed.y)
                hasCursor = isFinite(gx) && isFinite(gy)
            } catch (error) {
                hasCursor = false
            }
        }
        overlay.placeClipboard(hasCursor, gx, gy)
    }

    function placeClipboard(hasCursor, gx, gy) {
        var screens = Quickshell.screens || []
        var target = null
        if (hasCursor) {
            for (var i = 0; i < screens.length; ++i) {
                var candidate = screens[i]
                if (gx >= candidate.x && gy >= candidate.y
                        && gx < candidate.x + candidate.width
                        && gy < candidate.y + candidate.height) {
                    target = candidate
                    break
                }
            }
        }
        if (!target && overlay.screen) {
            target = overlay.screen
        }
        if (!target && screens.length > 0) {
            target = screens[0]
        }
        if (!target) {
            overlay.clipboardX = 0
            overlay.clipboardY = 0
            overlay.clipboardPositioned = true
            return
        }
        if (overlay.screen !== target) {
            overlay.screen = target
        }
        var margin = 8
        var panelWidth = clipboardPanel.width
        var panelHeight = clipboardPanel.height
        var x = Math.round((target.width - panelWidth) / 2)
        var y = Theme.barHeight + 8
        if (hasCursor) {
            var localX = gx - target.x
            var localY = gy - target.y
            x = localX + margin
            if (x + panelWidth + margin > target.width) {
                var flippedX = localX - panelWidth - margin
                x = flippedX >= margin
                    ? flippedX
                    : Math.max(margin, target.width - panelWidth - margin)
            }
            y = localY + margin
            if (y + panelHeight + margin > target.height) {
                var flippedY = localY - panelHeight - margin
                y = flippedY >= margin
                    ? flippedY
                    : Math.max(margin, target.height - panelHeight - margin)
            }
        }
        overlay.clipboardX = Math.max(margin, Math.min(x, Math.max(margin, target.width - panelWidth - margin)))
        overlay.clipboardY = Math.max(margin, Math.min(y, Math.max(margin, target.height - panelHeight - margin)))
        overlay.clipboardPositioned = true
    }

    onClipboardPositionedChanged: {
        if (overlay.isClipboard && overlay.clipboardPositioned) {
            focusTimer.restart()
        }
    }

    Process {
        id: cursorProc
        property bool queued: false
        command: ["hyprctl", "cursorpos", "-j"]
        stdout: StdioCollector {
            id: cursorOut
            waitForEnd: true
        }
        onExited: function(exitCode, exitStatus) {
            if (overlay.isClipboard) {
                overlay.applyCursorReport(cursorOut.text, exitCode)
            }
            if (cursorProc.queued) {
                cursorProc.queued = false
                if (overlay.isClipboard) {
                    overlay.clipboardPositioned = false
                    cursorProc.running = true
                }
            }
        }
    }

    function clipboardQuery(text) {
        if (isClipboard) {
            clipboardPanel.setQuery(text)
        }
    }

    function clipboardMove(delta) {
        if (isClipboard) {
            clipboardPanel.moveSelection(delta)
        }
    }

    function clipboardActivate() {
        if (isClipboard) {
            clipboardPanel.activateSelected()
        }
    }

    function clipboardAction(action) {
        if (!isClipboard) {
            return
        }
        var name = String(action || "")
        if (name === "copy") {
            clipboardPanel.copySelected()
        } else if (name === "paste") {
            clipboardPanel.pasteSelected()
        } else if (name === "pin") {
            clipboardPanel.togglePinSelected()
        } else if (name === "delete") {
            clipboardPanel.deleteSelected()
        } else if (name === "clear") {
            clipboardPanel.clearHistory()
        } else if (name === "settings") {
            clipboardPanel.toggleSettings()
        }
    }

    Connections {
        target: ShellState
        function onActivePanelChanged() {
            if (overlay.isClipboard) {
                overlay.requestClipboardCursor()
            }
            if (overlay.active) {
                focusTimer.restart()
            }
        }
    }

    Timer {
        id: focusTimer
        interval: 30
        repeat: false
        onTriggered: {
            if (overlay.isClipboard) {
                clipboardPanel.focusInput()
            } else if (overlay.isJournal) {
                journalPanel.focusInput()
            } else if (overlay.isCalendar) {
                calendarPanel.focusFirst()
            } else if (overlay.isControl) {
                controlPanel.focusFirst()
            } else {
                focusSink.forceActiveFocus()
            }
        }
    }

    Shortcut {
        sequence: "Escape"
        enabled: overlay.active && !overlay.isAtlas
        onActivated: ShellState.closePanel()
    }

    Item {
        id: focusSink
        anchors.fill: parent
        focus: true

        Keys.onPressed: function(event) {
            if (overlay.isAtlas) {
                atlasPanel.handleKey(event)
                event.accepted = true
                return
            }
            if (event.key === Qt.Key_Escape) {
                ShellState.closePanel()
                event.accepted = true
            }
        }

        // Click outside the panel closes it.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            hoverEnabled: false
            onClicked: ShellState.closePanel()
        }

        Item {
            id: panelHost
            anchors.top: parent.top
            anchors.topMargin: Theme.barHeight + 8
            anchors.right: parent.right
            anchors.rightMargin: 10
            visible: overlay.isCalendar || overlay.isControl
            width: overlay.isCalendar ? calendarPanel.width : controlPanel.width
            height: overlay.isCalendar ? calendarPanel.height : controlPanel.desiredHeight
            opacity: overlay.active ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation {
                    duration: 140
                    easing.type: Theme.motionEase
                }
            }

            transform: Translate {
                y: overlay.active ? 0 : -6
                Behavior on y {
                    NumberAnimation {
                        duration: Theme.motionDuration
                        easing.type: Theme.motionEase
                    }
                }
            }

            CalendarPanel {
                id: calendarPanel
                anchors.fill: parent
                visible: overlay.isCalendar
            }

            ControlCenterPanel {
                id: controlPanel
                anchors.fill: parent
                visible: overlay.isControl
            }
        }

        Item {
            id: mediaHost
            anchors.top: parent.top
            anchors.topMargin: Theme.barHeight + 8
            anchors.horizontalCenter: parent.horizontalCenter
            width: mediaPanel.width
            height: mediaPanel.height
            visible: overlay.isMedia
            opacity: overlay.isMedia ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation {
                    duration: 140
                    easing.type: Theme.motionEase
                }
            }

            transform: Translate {
                y: overlay.isMedia ? 0 : -6
                Behavior on y {
                    NumberAnimation {
                        duration: Theme.motionDuration
                        easing.type: Theme.motionEase
                    }
                }
            }

            MediaPanel {
                id: mediaPanel
                anchors.fill: parent
                visible: overlay.isMedia
            }
        }

        Item {
            id: clipboardHost
            x: overlay.clipboardX
            y: overlay.clipboardY
            width: clipboardPanel.width
            height: clipboardPanel.height
            visible: overlay.isClipboard
            opacity: overlay.isClipboard && overlay.clipboardPositioned ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation {
                    duration: 140
                    easing.type: Theme.motionEase
                }
            }

            ClipboardPanel {
                id: clipboardPanel
                anchors.fill: parent
                visible: overlay.isClipboard
            }
        }

        AtlasPanel {
            id: atlasPanel
            anchors.fill: parent
            visible: overlay.isAtlas
        }

        JournalPanel {
            id: journalPanel
            anchors.fill: parent
            visible: overlay.isJournal
        }
    }
}
