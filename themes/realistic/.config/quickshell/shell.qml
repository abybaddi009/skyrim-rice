pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "Core"
import "Bar"
import "Overlays"
import "Panels"
import "Lock"

ShellRoot {
    component Shortcut: GlobalShortcut {
        appid: "quickshell"
    }

    // In-process Hyprland global shortcuts: no qs ipc subprocess per key.
    Shortcut { name: "journal-apps";      onPressed: ShellState.openJournal("drun") }
    Shortcut { name: "journal-windows";   onPressed: ShellState.openJournal("windows") }
    Shortcut { name: "journal-shouts";    onPressed: ShellState.openJournal("shouts") }
    Shortcut { name: "journal-keys";      onPressed: ShellState.openJournal("keys") }
    Shortcut { name: "clipboard";         onPressed: ShellState.togglePanel("clipboard") }
    Shortcut { name: "control-center";    onPressed: ShellState.togglePanel("control-center") }
    Shortcut { name: "calendar";          onPressed: ShellState.togglePanel("calendar") }
    Shortcut { name: "atlas";             onPressed: ShellState.openPanel("atlas") }
    Shortcut { name: "lock";              onPressed: ShellState.lock() }
    Shortcut { name: "toggle-caffeine";   onPressed: Caffeine.toggle() }

    IpcHandler {
        target: "skyrim"

        function openPanel(name: string): void {
            ShellState.openPanel(name)
        }

        function togglePanel(name: string): void {
            ShellState.togglePanel(name)
        }

        function closePanel(): void {
            ShellState.closePanel()
        }

        function openJournal(mode: string): void {
            ShellState.openJournal(mode)
        }

        function journalQuery(text: string): void {
            ShellState.journalQuery(text)
        }

        function journalMove(delta: int): void {
            ShellState.journalMove(delta)
        }

        function journalActivate(): void {
            ShellState.journalActivate()
        }

        function journalState(): string {
            return panels.journalState()
        }

        function clipboardState(): string {
            return panels.clipboardState()
        }

        function clipboardQuery(text: string): void {
            panels.clipboardQuery(text)
        }

        function clipboardMove(delta: int): void {
            panels.clipboardMove(delta)
        }

        function clipboardActivate(): void {
            panels.clipboardActivate()
        }

        function clipboardAction(action: string): void {
            panels.clipboardAction(action)
        }

        function setControlView(view: string): void {
            ShellState.setControlView(view)
        }

        function calendarShift(delta: int): void {
            panels.shiftCalendar(delta)
        }

        function atlasSelect(index: int): void {
            ShellState.atlasSelect(index)
        }

        function atlasCycleFit(): void {
            ShellState.atlasCycleFit()
        }

        function atlasApply(): void {
            ShellState.atlasApply()
        }

        function atlasBrowse(): void {
            ShellState.atlasBrowse()
        }

        function atlasClose(): void {
            ShellState.atlasClose()
        }

        function lock(): void {
            ShellState.lock()
        }

        // hypridle around DPMS off/on: true = display on.
        function lockDisplay(on: bool): void {
            LockController.displayOff = !on
        }

        function toggleCaffeine(): void {
            Caffeine.toggle()
        }

        function getState(): string {
            var journal = {}
            try {
                journal = JSON.parse(panels.journalState())
            } catch (e) {
                journal = { open: false, query: "", results: 0, selected: -1 }
            }
            var clipboard = {}
            try {
                clipboard = JSON.parse(panels.clipboardState())
            } catch (e) {
                clipboard = { open: false, query: "", results: 0, selected: -1 }
            }
            return JSON.stringify({
                panel: ShellState.activePanel,
                journalMode: ShellState.journalMode,
                controlView: ShellState.controlView,
                locked: ShellState.locked,
                caffeine: Caffeine.enabled,
                journalQuery: journal.query || "",
                journalResults: journal.results || 0,
                journalSelected: journal.selected === undefined ? -1 : journal.selected,
                clipboardOpen: clipboard.open === true,
                clipboardQuery: clipboard.query || "",
                clipboardResults: clipboard.results || 0,
                clipboardSelected: clipboard.selected === undefined ? -1 : clipboard.selected,
                clipboardSettings: clipboard.settings === true
            })
        }

        function showOsd(kind: string, value: string): void {
            osd.showOsd(kind, value)
        }
    }

    Bar {}
    Osd {
        id: osd
    }
    Notifications {}
    PanelOverlay {
        id: panels
    }

    Loader {
        id: sessionLockLoader
        active: !LockController.previewMode
        sourceComponent: Component {
            WlSessionLock {
                locked: ShellState.locked
                surface: Component {
                    WlSessionLockSurface {
                        color: Theme.night
                        LockView {
                            anchors.fill: parent
                        }
                    }
                }
            }
        }
    }

    Loader {
        id: previewLoader
        active: LockController.previewMode
        sourceComponent: Component {
            LockPreview {}
        }
    }
}
