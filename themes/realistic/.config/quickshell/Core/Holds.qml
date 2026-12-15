pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

QtObject {
    id: root

    property var holds: []
    property var overrides: ({})

    readonly property int activeWorkspace: {
        if (typeof Hyprland !== "undefined" && Hyprland && Hyprland.focusedWorkspace) {
            return Hyprland.focusedWorkspace.id
        }
        return -1
    }

    readonly property var activeHold: holdById(activeWorkspace)
    readonly property string currentScene: activeHold ? String(activeHold.scene || "") : ""
    readonly property string activeHoldName: activeHold ? String(activeHold.hold || "—") : "—"

    function holdById(id) {
        for (var i = 0; i < holds.length; i++) {
            if (Number(holds[i].id) === Number(id)) {
                return holds[i]
            }
        }
        return null
    }

    function parseHolds(raw) {
        try {
            var data = JSON.parse(raw)
            if (Array.isArray(data)) {
                holds = data
                return
            }
        } catch (e) {
            // Fall through to the safe empty model.
        }
        holds = []
    }

    function parseOverrides(raw) {
        try {
            var data = JSON.parse(raw)
            if (data && typeof data === "object" && !Array.isArray(data)) {
                overrides = data
                return
            }
        } catch (e) {
            // Fall through to the safe empty map.
        }
        overrides = ({})
    }

    function refresh() {
        holdsFile.reload()
    }

    function activateWorkspace(id) {
        var workspace = Number(id)
        if (!isFinite(workspace) || workspace < 1) {
            return
        }
        // Hyprland 0.57 Lua config uses Lua dispatcher expressions.
        var request = "hl.dsp.focus({workspace=" + workspace + "})"
        if (typeof Hyprland !== "undefined" && Hyprland && typeof Hyprland.dispatch === "function") {
            Hyprland.dispatch(request)
        } else {
            Quickshell.execDetached(["hyprctl", "dispatch", request])
        }
    }

    function applyWallpaper(workspaceId) {
        var id = (workspaceId === undefined || workspaceId === null) ? activeWorkspace : Number(workspaceId)
        var hold = holdById(id)
        if (!hold) {
            return
        }
        var override = overrides[String(id)]
        var wallpaper = (typeof override === "string" && override !== "")
            ? override
            : Paths.asset("wallpapers/" + String(hold.scene || "tundra") + ".png")
        Quickshell.execDetached(["hyprctl", "hyprpaper", "wallpaper", "," + wallpaper + ",cover"])
    }

    property FileView holdsFile: FileView {
        path: Paths.holdsJson
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.parseHolds(text())
        onLoadFailed: root.holds = []
        Component.onCompleted: {
            var raw = text()
            if (raw !== "") {
                root.parseHolds(raw)
            }
        }
    }

    property FileView overridesFile: FileView {
        path: Paths.overridesJson
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.parseOverrides(text())
        onLoadFailed: root.overrides = ({})
        Component.onCompleted: {
            var raw = text()
            if (raw !== "") {
                root.parseOverrides(raw)
            }
        }
    }
}
