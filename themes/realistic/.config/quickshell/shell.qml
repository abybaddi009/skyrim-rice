import QtQuick
import Quickshell
import Quickshell.Io
import "Core"
import "Bar"
import "Overlays"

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
}
