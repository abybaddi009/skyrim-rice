import QtQuick
import Quickshell
import Quickshell.Io
import "Core"
import "Bar"
import "Overlays"
import "Panels"

ShellRoot {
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

        function getState(): string {
            return JSON.stringify({
                panel: ShellState.activePanel,
                journalMode: ShellState.journalMode,
                controlView: ShellState.controlView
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
}
