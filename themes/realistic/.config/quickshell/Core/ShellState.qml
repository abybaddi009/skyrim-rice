pragma Singleton
import QtQuick

QtObject {
    property string activePanel: ""
    property string journalMode: "drun"
    property string controlView: "home"

    function openPanel(name) {
        activePanel = (name === undefined || name === null) ? "" : String(name)
    }

    function togglePanel(name) {
        var panel = (name === undefined || name === null) ? "" : String(name)
        activePanel = (panel !== "" && activePanel === panel) ? "" : panel
    }

    function closePanel() {
        activePanel = ""
    }

    function openJournal(mode) {
        if (mode !== undefined && mode !== null && String(mode) !== "") {
            journalMode = String(mode)
        }
        activePanel = "journal"
    }
}
