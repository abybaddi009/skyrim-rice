pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Keep-awake state. One logind inhibitor blocks hypridle's idle timeout and
// lid-close suspend while enabled.
Singleton {
    id: root

    property bool enabled: false

    function toggle() {
        enabled = !enabled
    }

    Process {
        command: [
            "systemd-inhibit",
            "--what=idle:handle-lid-switch",
            "--who=Quickshell caffeine",
            "--why=Skyrim keep-awake is active",
            "sleep", "infinity"
        ]
        running: root.enabled
    }
}
