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
            var journal = {}
            try {
                journal = JSON.parse(panels.journalState())
            } catch (e) {
                journal = { open: false, query: "", results: 0, selected: -1 }
            }
            return JSON.stringify({
                panel: ShellState.activePanel,
                journalMode: ShellState.journalMode,
                controlView: ShellState.controlView,
                journalQuery: journal.query || "",
                journalResults: journal.results || 0,
                journalSelected: journal.selected === undefined ? -1 : journal.selected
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
