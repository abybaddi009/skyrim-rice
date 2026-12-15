pragma Singleton
import QtQuick

QtObject {
    property string activePanel: ""
    property string journalMode: "drun"
    property string controlView: "home"

    signal atlasSelectRequested(int index)
    signal atlasCycleFitRequested()
    signal atlasApplyRequested()
    signal atlasBrowseRequested()

    function openPanel(name) {
        activePanel = (name === undefined || name === null) ? "" : String(name)
    }

    function togglePanel(name) {
        var panel = (name === undefined || name === null) ? "" : String(name)
        if (panel !== "" && activePanel === panel) {
            activePanel = ""
            controlView = "home"
        } else {
            activePanel = panel
        }
    }

    function closePanel() {
        activePanel = ""
        controlView = "home"
    }

    function setControlView(view) {
        var next = (view === undefined || view === null) ? "" : String(view)
        if (next === "home" || next === "wifi" || next === "bluetooth") {
            controlView = next
        }
    }

    function openJournal(mode) {
        if (mode !== undefined && mode !== null && String(mode) !== "") {
            journalMode = String(mode)
        }
        activePanel = "journal"
    }

    function atlasSelect(index) {
        var value = Number(index)
        if (isFinite(value)) {
            atlasSelectRequested(Math.round(value))
        }
    }

    function atlasCycleFit() {
        atlasCycleFitRequested()
    }

    function atlasApply() {
        atlasApplyRequested()
    }

    function atlasBrowse() {
        atlasBrowseRequested()
    }

    function atlasClose() {
        closePanel()
    }
}
