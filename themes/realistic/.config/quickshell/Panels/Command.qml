import QtQuick
import Quickshell.Io

// Async process wrapper: callers never block the UI thread waiting for system
// tools. Stdio is collected until the process ends, then the callback runs.
Process {
    id: root

    property var callback: null
    property string outText: ""
    property string errText: ""

    stdout: StdioCollector {
        id: outCollector
        waitForEnd: true
    }
    stderr: StdioCollector {
        id: errCollector
        waitForEnd: true
    }

    onExited: function(exitCode, exitStatus) {
        root.outText = outCollector.text
        root.errText = errCollector.text
        var cb = root.callback
        root.callback = null
        if (cb) {
            cb(exitCode, root.outText, root.errText)
        }
    }

    function run(args, cb) {
        if (running) {
            return false
        }
        callback = cb
        command = args
        running = true
        return true
    }

    function runScript(script, args, cb, timeoutSec) {
        var cmd = ["timeout", timeoutSec ? String(timeoutSec) : "15", "bash", "-c", script, "skyrim"]
        if (args) {
            for (var i = 0; i < args.length; ++i) {
                cmd.push(String(args[i]))
            }
        }
        return run(cmd, cb)
    }
}
