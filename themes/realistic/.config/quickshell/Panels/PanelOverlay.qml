import QtQuick
import Quickshell
import Quickshell.Wayland
import "../Core"

PanelWindow {
    id: overlay

    readonly property bool isCalendar: ShellState.activePanel === "calendar"
    readonly property bool isControl: ShellState.activePanel === "control-center"
    readonly property bool isMedia: ShellState.activePanel === "media"
    readonly property bool isAtlas: ShellState.activePanel === "atlas"
    readonly property bool isJournal: ShellState.activePanel === "journal"
    readonly property bool active: isCalendar || isControl || isMedia || isAtlas || isJournal

    anchors {
        top: true
        left: true
        right: true
        bottom: true
    }
    color: "transparent"
    exclusiveZone: -1
    visible: active
    focusable: active

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "skyrim-panels"
    WlrLayershell.keyboardFocus: active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    function shiftCalendar(delta) {
        if (isCalendar) {
            calendarPanel.shiftMonth(delta)
        }
    }

    function journalState() {
        return journalPanel.stateJson()
    }

    Connections {
        target: ShellState
        function onActivePanelChanged() {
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
            if (overlay.isJournal) {
                journalPanel.focusInput()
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
