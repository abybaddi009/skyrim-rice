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
    readonly property string runtimeStatePath: (Quickshell.env("XDG_RUNTIME_DIR") || Paths.cacheHome) + "/skyrim-hold"

    property bool wallpaperBusy: false
    property var wallpaperCallback: null
    property string wallpaperPath: ""
    property string wallpaperMode: "cover"
    property string wallpaperLastError: ""
    property int wallpaperAttempt: 0
    property real ensureDeadline: 0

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

    // Persist a hold choice the same way scripts/wallpicker.py does: update
    // the live hold map ($CONFIG/hypr/holds.json) and the store map, clear
    // the workspace override, and write the runtime hold state. The repo's
    // bundled assets/holds.json is never modified.
    function assignHoldToWorkspace(workspaceId, item) {
        var ws = Number(workspaceId)
        if (!isFinite(ws) || ws < 1 || !item) {
            return false
        }
        var next = []
        for (var i = 0; i < holds.length; i++) {
            var h = holds[i]
            if (h && Number(h.id) === ws) {
                next.push({
                    id: h.id,
                    hold: String(item.hold || h.hold || ""),
                    scene: String(item.scene || h.scene || ""),
                    compass: String(item.compass || h.compass || ""),
                    motto: String(item.motto || h.motto || "")
                })
            } else {
                next.push(h)
            }
        }
        holds = next

        var nextOverrides = ({})
        var key = String(ws)
        for (var k in overrides) {
            if (k !== key) {
                nextOverrides[k] = overrides[k]
            }
        }
        overrides = nextOverrides

        return runPython(persistScript, [
            key,
            String(item.hold || ""),
            String(item.scene || ""),
            String(item.compass || ""),
            String(item.motto || ""),
            Paths.configHome + "/hypr/holds.json",
            Paths.storeRoot + "/holds.json",
            Paths.overridesJson,
            runtimeStatePath
        ], null)
    }

    function setOverride(workspaceId, path, callback) {
        var ws = Number(workspaceId)
        var value = String(path || "")
        if (!isFinite(ws) || ws < 1 || value === "") {
            if (callback) {
                callback(false)
            }
            return
        }
        var nextOverrides = ({})
        for (var k in overrides) {
            nextOverrides[k] = overrides[k]
        }
        nextOverrides[String(ws)] = value
        overrides = nextOverrides

        runPython(setOverrideScript, [String(ws), value, Paths.overridesJson], function(code) {
            if (callback) {
                callback(code === 0)
            }
        })
    }

    function runPython(script, args, callback) {
        var cmd = ["python3", "-c", script]
        for (var i = 0; i < args.length; ++i) {
            cmd.push(String(args[i]))
        }
        var job = pythonJobFactory.createObject(root, { "callback": callback })
        if (!job) {
            if (callback) {
                callback(1)
            }
            return false
        }
        job.command = cmd
        job.running = true
        return true
    }

    // Apply a wallpaper through hyprpaper IPC, recovering a dead daemon and
    // retrying briefly like scripts/wallpicker.py does.
    function applyWallpaperAsync(path, mode, callback) {
        if (wallpaperBusy) {
            if (callback) {
                callback(false, "hyprpaper is busy")
            }
            return false
        }
        wallpaperBusy = true
        wallpaperPath = String(path || "")
        wallpaperMode = String(mode || "cover")
        wallpaperCallback = callback
        wallpaperLastError = ""
        wallpaperAttempt = 0
        hyprpaperProbe.command = ["pgrep", "-x", "hyprpaper"]
        hyprpaperProbe.running = true
        return true
    }

    function startWallpaperAttempts() {
        if (!wallpaperBusy) {
            return
        }
        wallpaperAttempt = 0
        sendWallpaperAttempt()
    }

    function sendWallpaperAttempt() {
        if (!wallpaperBusy || hyprpaperApplyProc.running) {
            return
        }
        hyprpaperApplyProc.command = [
            "hyprctl", "hyprpaper", "wallpaper",
            "," + wallpaperPath + "," + wallpaperMode
        ]
        hyprpaperApplyProc.running = true
    }

    function finishWallpaper(ok, message) {
        var callback = wallpaperCallback
        wallpaperCallback = null
        wallpaperBusy = false
        ensurePollTimer.stop()
        ensureSettleTimer.stop()
        retryTimer.stop()
        if (callback) {
            callback(ok, message || "")
        }
    }

    readonly property string persistScript: [
        "import json, os, sys",
        "ws = int(sys.argv[1])",
        "hold, scene, compass, motto = sys.argv[2:6]",
        "live, store, overrides, runtime = sys.argv[6:10]",
        "changed = False",
        "for path in (live, store):",
        "    try:",
        "        with open(path) as f:",
        "            entries = json.load(f)",
        "    except Exception:",
        "        continue",
        "    if not isinstance(entries, list):",
        "        continue",
        "    found = False",
        "    for e in entries:",
        "        if not isinstance(e, dict):",
        "            continue",
        "        try:",
        "            eid = int(e.get('id'))",
        "        except Exception:",
        "            continue",
        "        if eid == ws:",
        "            e.update(hold=hold, scene=scene, compass=compass, motto=motto)",
        "            found = True",
        "            break",
        "    if not found:",
        "        continue",
        "    try:",
        "        tmp = path + '.tmp'",
        "        with open(tmp, 'w') as f:",
        "            f.write(json.dumps(entries, indent=2) + '\\n')",
        "        os.replace(tmp, path)",
        "        changed = True",
        "    except Exception:",
        "        pass",
        "try:",
        "    with open(overrides) as f:",
        "        ov = json.load(f)",
        "    if isinstance(ov, dict):",
        "        ov.pop(str(ws), None)",
        "        if ov:",
        "            with open(overrides, 'w') as f:",
        "                f.write(json.dumps(ov, indent=2) + '\\n')",
        "        else:",
        "            os.unlink(overrides)",
        "except FileNotFoundError:",
        "    pass",
        "except Exception:",
        "    pass",
        "if changed:",
        "    try:",
        "        os.makedirs(os.path.dirname(runtime), exist_ok=True)",
        "        with open(runtime, 'w') as f:",
        "            f.write(str(ws) + '|' + hold + '|' + scene)",
        "    except Exception:",
        "        pass"
    ].join("\n")

    readonly property string setOverrideScript: [
        "import json, os, sys",
        "ws, path, overrides = sys.argv[1:4]",
        "try:",
        "    with open(overrides) as f:",
        "        ov = json.load(f)",
        "except Exception:",
        "    ov = {}",
        "if not isinstance(ov, dict):",
        "    ov = {}",
        "ov[str(ws)] = path",
        "try:",
        "    os.makedirs(os.path.dirname(overrides), exist_ok=True)",
        "    tmp = overrides + '.tmp'",
        "    with open(tmp, 'w') as f:",
        "        f.write(json.dumps(ov, indent=2) + '\\n')",
        "    os.replace(tmp, overrides)",
        "    sys.exit(0)",
        "except Exception:",
        "    sys.exit(1)"
    ].join("\n")

    property Component pythonJobFactory: Component {
        Process {
            id: job
            property var callback: null
            stdout: StdioCollector {
                id: jobOut
                waitForEnd: true
            }
            stderr: StdioCollector {
                id: jobErr
                waitForEnd: true
            }
            onExited: function(exitCode, exitStatus) {
                var cb = job.callback
                var out = jobOut.text
                var err = jobErr.text
                job.destroy()
                if (cb) {
                    cb(exitCode, out, err)
                }
            }
        }
    }

    property Process hyprpaperProbe: Process {
        command: ["pgrep", "-x", "hyprpaper"]
        stdout: StdioCollector {}
        stderr: StdioCollector {}
        onExited: function(exitCode, exitStatus) {
            if (!root.wallpaperBusy) {
                return
            }
            if (exitCode === 0) {
                root.startWallpaperAttempts()
                return
            }
            Quickshell.execDetached(["hyprpaper"])
            root.ensureDeadline = Date.now() + 2000
            ensurePollTimer.restart()
        }
    }

    property Timer ensurePollTimer: Timer {
        interval: 100
        repeat: true
        running: false
        onTriggered: {
            if (!root.wallpaperBusy) {
                stop()
                return
            }
            if (Date.now() > root.ensureDeadline) {
                stop()
                ensureSettleTimer.restart()
                return
            }
            if (!wallpaperListProc.running) {
                wallpaperListProc.command = ["hyprctl", "hyprpaper", "listactive"]
                wallpaperListProc.running = true
            }
        }
    }

    property Process wallpaperListProc: Process {
        stdout: StdioCollector {
            waitForEnd: true
        }
        stderr: StdioCollector {
            waitForEnd: true
        }
        onExited: function(exitCode, exitStatus) {
            if (exitCode === 0 && root.wallpaperBusy) {
                ensurePollTimer.stop()
                ensureSettleTimer.restart()
            }
        }
    }

    property Timer ensureSettleTimer: Timer {
        interval: 500
        repeat: false
        onTriggered: {
            if (root.wallpaperBusy) {
                root.startWallpaperAttempts()
            }
        }
    }

    property Process hyprpaperApplyProc: Process {
        stdout: StdioCollector {
            id: applyOut
            waitForEnd: true
        }
        stderr: StdioCollector {
            id: applyErr
            waitForEnd: true
        }
        onExited: function(exitCode, exitStatus) {
            if (!root.wallpaperBusy) {
                return
            }
            if (exitCode === 0) {
                root.finishWallpaper(true, "")
                return
            }
            var message = String(applyErr.text || "").trim()
            root.wallpaperLastError = message || ("hyprpaper refused " + root.wallpaperPath)
            if (root.wallpaperAttempt < 7) {
                root.wallpaperAttempt += 1
                retryTimer.restart()
            } else {
                root.finishWallpaper(false, root.wallpaperLastError)
            }
        }
    }

    property Timer retryTimer: Timer {
        interval: 200
        repeat: false
        onTriggered: root.sendWallpaperAttempt()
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
