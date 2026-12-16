pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth

// Bluetooth adapter/device state from BlueZ over D-Bus. Pairing, trusting,
// connecting and forgetting run through scripts/bluetooth-action.py, a
// bluetoothctl agent that returns JSON-line prompts/codes.
Singleton {
    id: root

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool available: adapter !== null
    readonly property bool ready: adapter !== null && adapter.enabled
    readonly property bool busy: worker.running

    property string address: ""
    property string deviceName: ""
    property string error: ""
    property string prompt: ""
    property bool promptInput: false
    property string displayCode: ""
    property string status: ""
    property bool cancelling: false

    onReadyChanged: {
        if (!ready && busy) {
            cancel()
        }
    }

    // Trusted entries stay reachable even if an earlier pairing failed.
    function saved(device) {
        return !!device && (device.paired || device.bonded || device.trusted || device.connected)
    }

    readonly property var devices: adapter
        ? adapter.devices.values.filter(d => d).slice().sort((a, b) =>
            a.connected !== b.connected ? (a.connected ? -1 : 1) :
            (a.name || a.deviceName || a.address || "").localeCompare(b.name || b.deviceName || b.address || ""))
        : []

    readonly property var savedDevices: devices.filter(d => saved(d))
    readonly property var nearbyDevices: devices.filter(d => !saved(d))

    function clearError() {
        error = ""
    }

    function setPower(on) {
        if (!adapter) {
            return
        }
        if (on) {
            Quickshell.execDetached(["sh", "-c", "rfkill unblock bluetooth >/dev/null 2>&1 || true"])
        }
        adapter.enabled = on
    }

    function setDiscovering(on) {
        if (adapter && ready) {
            adapter.discovering = on
        }
    }

    function act(device, action) {
        if (!device || busy || !ready) {
            return
        }
        address = device.address
        deviceName = device.name || device.deviceName || device.address
        error = ""
        prompt = ""
        displayCode = ""
        status = ""
        promptInput = false
        cancelling = false
        if (action === "pair") {
            adapter.pairable = true
        }
        worker.command = ["python3", Paths.script("bluetooth-action.py"), action, address]
        worker.running = true
    }

    function connectDevice(device) {
        if (!device) {
            return
        }
        act(device, device.paired || device.bonded ? "connect" : "pair")
    }

    function toggleDevice(device) {
        if (!device) {
            return
        }
        if (device.connected) {
            act(device, "disconnect")
        } else {
            connectDevice(device)
        }
    }

    function forgetDevice(device) {
        if (device) {
            act(device, "remove")
        }
    }

    function reply(value) {
        if (!worker.running) {
            return
        }
        worker.write(JSON.stringify({ reply: value }) + "\n")
        prompt = ""
        promptInput = false
    }

    function cancel() {
        var device = devices.find(d => d.address === address)
        if (device && device.pairing) {
            device.cancelPair()
        }
        cancelling = true
        worker.running = false
        prompt = ""
        promptInput = false
        displayCode = ""
        status = ""
    }

    Process {
        id: worker
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                if (root.cancelling) {
                    return
                }
                var event
                try {
                    event = JSON.parse(line)
                } catch (err) {
                    return
                }
                if (event.kind === "prompt") {
                    root.prompt = event.text || ""
                    root.promptInput = !!event.input
                } else if (event.kind === "display") {
                    root.displayCode = event.text || ""
                } else if (event.kind === "status") {
                    root.status = event.text || ""
                } else if (event.kind === "error") {
                    root.error = event.text || "Bluetooth action failed."
                    console.warn("Bluetooth:", root.deviceName, root.error)
                }
            }
        }
        onExited: function(code, exitStatus) {
            root.prompt = ""
            root.promptInput = false
            root.displayCode = ""
            root.status = ""
            if (code !== 0 && !root.cancelling && root.error === "") {
                root.error = "Bluetooth action failed. Please retry."
            }
            root.cancelling = false
        }
    }
}
