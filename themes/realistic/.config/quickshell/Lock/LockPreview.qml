import QtQuick
import Quickshell
import Quickshell.Wayland
import "../Core"

// SKYRIM_LOCK_PREVIEW=1: full-screen opaque layer overlay rendering the
// exact LockView without a WlSessionLock. Esc hides the preview only; it
// never clears ShellState.locked and cannot unlock a real session lock.
PanelWindow {
    id: root

    anchors {
        top: true
        left: true
        right: true
        bottom: true
    }
    color: Theme.night
    exclusiveZone: -1
    visible: true
    focusable: true

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "skyrim-lock-preview"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    function closePreview() {
        root.visible = false
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.visible
        onActivated: root.closePreview()
    }

    Loader {
        id: viewLoader
        anchors.fill: parent
        active: root.visible
        sourceComponent: Component {
            LockView {
                anchors.fill: parent
            }
        }
    }
}
