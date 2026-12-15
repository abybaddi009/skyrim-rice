import QtQuick
import Quickshell
import Quickshell.Io
import "../Core"

Item {
    id: root

    property bool micInUse: false
    property bool micMuted: false
    property bool micAvailable: false
    property bool micBusy: false

    readonly property string probeScript: `
used=0
if command -v pactl >/dev/null 2>&1 &&
   outputs=$(timeout 2 pactl list short source-outputs 2>/dev/null); then
  [ -n "$outputs" ] && used=1
elif command -v pw-dump >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
  if timeout 2 pw-dump 2>/dev/null |
     jq -e 'any(.[]; .type == "PipeWire:Interface:Node" and .info.props["media.class"] == "Stream/Input/Audio")' >/dev/null 2>&1; then
    used=1
  fi
fi
vol=$(timeout 2 wpctl get-volume @DEFAULT_AUDIO_SOURCE@ 2>/dev/null || true)
muted=0
available=0
if [ -n "$vol" ]; then
  available=1
  case "$vol" in
    *MUTED*) muted=1 ;;
  esac
fi
printf 'used:%s\nmuted:%s\navailable:%s\n' "$used" "$muted" "$available"
`

    visible: root.micInUse
    implicitHeight: Theme.barHeight
    implicitWidth: root.micInUse ? 22 : 0

    function applyState(out) {
        var values = {}
        var lines = String(out || "").split("\n")
        for (var i = 0; i < lines.length; ++i) {
            var line = lines[i]
            var idx = line.indexOf(":")
            if (idx > 0) {
                values[line.slice(0, idx).trim()] = line.slice(idx + 1).trim()
            }
        }
        if (root.micBusy) {
            return
        }
        root.micAvailable = values.available === "1"
        root.micInUse = values.used === "1"
        if (root.micAvailable) {
            root.micMuted = values.muted === "1"
        }
    }

    function probe() {
        if (probeProc.running) {
            return
        }
        probeProc.command = ["timeout", "3", "bash", "-c", root.probeScript]
        probeProc.running = true
    }

    function toggleMute() {
        if (!root.micAvailable || root.micBusy || muteProc.running) {
            return
        }
        root.micBusy = true
        root.micMuted = !root.micMuted
        muteProc.command = ["timeout", "4", "wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"]
        muteProc.running = true
    }

    Component.onCompleted: root.probe()

    Timer {
        interval: 1000
        repeat: true
        running: true
        onTriggered: root.probe()
    }

    Process {
        id: probeProc
        stdout: StdioCollector {
            id: probeOut
            waitForEnd: true
        }
        stderr: StdioCollector {
            id: probeErr
            waitForEnd: true
        }
        onExited: function(exitCode, exitStatus) {
            root.applyState(probeOut.text)
        }
    }

    Process {
        id: muteProc
        stdout: StdioCollector {
            id: muteOut
            waitForEnd: true
        }
        stderr: StdioCollector {
            id: muteErr
            waitForEnd: true
        }
        onExited: function(exitCode, exitStatus) {
            root.micBusy = false
            root.probe()
        }
    }

    Rectangle {
        anchors.fill: parent
        anchors.topMargin: 4
        anchors.bottomMargin: 4
        color: micMouse.containsMouse
            ? Qt.rgba(Theme.steel.r, Theme.steel.g, Theme.steel.b, 0.12)
            : "transparent"
    }

    Image {
        anchors.centerIn: parent
        width: 16
        height: 16
        source: Paths.fileUrl(Paths.asset(root.micMuted ? "ui/mic-muted-24.png" : "ui/mic-24.png"))
        sourceSize.width: 16
        sourceSize.height: 16
        fillMode: Image.PreserveAspectFit
        smooth: true
        opacity: root.micAvailable ? 1.0 : 0.5
    }

    MouseArea {
        id: micMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton
        enabled: root.micAvailable && !root.micBusy
        onClicked: root.toggleMute()
    }
}
