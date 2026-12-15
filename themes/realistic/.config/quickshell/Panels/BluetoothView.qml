import QtQuick
import "../Core"
import "../Components"

Item {
    id: root

    // state: "none" (no controller), "off", "on"
    property string powerState: "none"
    property bool loading: false
    property var devices: []
    property string status: "READING…"
    property bool statusError: false
    property bool actionBusy: false
    property bool discovering: false
    property bool scanCancelled: false
    property bool reloadPending: false

    readonly property bool powered: powerState === "on"
    readonly property bool controllerAvailable: powerState !== "none"

    readonly property string probeScript: `
show=$(timeout 3 bluetoothctl show 2>/dev/null || true)
if printf '%s' "$show" | grep -q 'Powered:'; then
  if printf '%s' "$show" | grep -q 'Powered: no'; then powered=off; else powered=on; fi
else
  powered=none
fi
printf 'POWERED:%s\n' "$powered"
if [ "$powered" = "on" ]; then
  timeout 3 bluetoothctl devices 2>/dev/null | while IFS= read -r line; do
    tag=$(printf '%s' "$line" | cut -d' ' -f1)
    [ "$tag" = "Device" ] || continue
    mac=$(printf '%s' "$line" | cut -d' ' -f2)
    name=$(printf '%s' "$line" | cut -d' ' -f3-)
    info=$(timeout 2 bluetoothctl info "$mac" 2>/dev/null || true)
    conn=no
    pair=no
    printf '%s' "$info" | grep -q 'Connected: yes' && conn=yes
    printf '%s' "$info" | grep -q 'Paired: yes' && pair=yes
    batt=$(printf '%s\n' "$info" | sed -n 's/.*Battery Percentage:.*(\\([0-9][0-9]*\\)).*/\\1/p' | head -n 1)
    if [ -z "$batt" ]; then
      batt=$(printf '%s\n' "$info" | sed -n 's/.*Battery Percentage:[[:space:]]*\\([0-9][0-9]*\\).*/\\1/p' | head -n 1)
    fi
    printf 'DEV:%s|%s|%s|%s|%s\n' "$mac" "$name" "$conn" "$pair" "$batt"
  done
fi
`

    readonly property string powerScript: `
if [ "$1" = "on" ]; then
  rfkill unblock bluetooth >/dev/null 2>&1 || true
  if timeout 5 bluetoothctl power on >/dev/null 2>&1; then
    exit 0
  fi
else
  if timeout 5 bluetoothctl power off >/dev/null 2>&1; then
    exit 0
  fi
fi
echo "COULD NOT CHANGE BLUETOOTH POWER" >&2
exit 1
`

    readonly property string deviceActionScript: `
mac="$1"
action="$2"
paired="$3"
if [ "$action" = "disconnect" ]; then
  out=$(timeout 6 bluetoothctl disconnect "$mac" 2>&1)
  rc=$?
else
  if [ "$paired" != "yes" ]; then
    out=$(timeout 20 bluetoothctl pair "$mac" 2>&1)
    rc=$?
    if [ "$rc" -ne 0 ] || printf '%s' "$out" | grep -q 'Failed'; then
      detail=$(printf '%s\n' "$out" | grep -E 'Failed|not available' | head -n 1)
      if [ -z "$detail" ]; then detail="DEVICE ACTION FAILED"; fi
      printf '%s\n' "$detail" >&2
      exit 1
    fi
  fi
  out=$(timeout 20 bluetoothctl connect "$mac" 2>&1)
  rc=$?
fi
if [ "$rc" -ne 0 ] || printf '%s' "$out" | grep -q -E 'Failed|not available'; then
  detail=$(printf '%s\n' "$out" | grep -E 'Failed|not available' | head -n 1)
  if [ -z "$detail" ]; then detail="DEVICE ACTION FAILED"; fi
  printf '%s\n' "$detail" >&2
  exit 1
fi
exit 0
`

    function activate() {
        load(false)
    }

    function load() {
        if (btProbe.running) {
            reloadPending = true
            return
        }
        loading = true
        status = "READING…"
        statusError = false
        btProbe.runScript(probeScript, [], function(code, out, err) {
            root.loading = false
            root.applyDevices(out)
            if (root.reloadPending) {
                root.reloadPending = false
                root.load()
            }
        }, 30)
    }

    function applyDevices(out) {
        var lines = String(out || "").split("\n")
        var state = "none"
        if (lines.length > 0 && lines[0].indexOf("POWERED:") === 0) {
            state = lines[0].slice(8).trim()
            if (state !== "on" && state !== "off") {
                state = "none"
            }
        }
        powerState = state

        var found = []
        if (state === "on") {
            for (var i = 1; i < lines.length; ++i) {
                var line = lines[i]
                if (line.indexOf("DEV:") !== 0) {
                    continue
                }
                var parts = line.slice(4).split("|")
                if (parts.length < 5) {
                    continue
                }
                found.push({
                    mac: parts[0],
                    name: parts[1],
                    connected: parts[2] === "yes",
                    paired: parts[3] === "yes",
                    battery: parts[4]
                })
            }
        }
        found.sort(function(a, b) {
            if (a.connected !== b.connected) {
                return a.connected ? -1 : 1
            }
            return a.name.toLowerCase().localeCompare(b.name.toLowerCase())
        })
        devices = found

        if (state === "none") {
            status = "NO BLUETOOTH CONTROLLER"
            discovering = false
        } else if (state === "off") {
            status = "BLUETOOTH IS OFF"
            discovering = false
        } else if (found.length === 0) {
            status = "NO KNOWN DEVICES · SCAN"
        } else {
            var connected = 0
            for (var j = 0; j < found.length; ++j) {
                if (found[j].connected) {
                    connected += 1
                }
            }
            status = found.length + " KNOWN" + (connected > 0 ? (" · " + connected + " CONNECTED") : "")
        }
    }

    function setPower(on) {
        if (actionBusy || btPower.running) {
            return
        }
        actionBusy = true
        status = on ? "TURNING BLUETOOTH ON…" : "TURNING BLUETOOTH OFF…"
        statusError = false
        btPower.runScript(powerScript, [on ? "on" : "off"], function(code, out, err) {
            root.actionBusy = false
            if (code !== 0) {
                root.status = (String(err || "").trim().split("\n").pop() || "COULD NOT CHANGE BLUETOOTH POWER")
                root.statusError = true
            }
            root.load()
        }, 12)
    }

    function toggleScan() {
        if (!powered || actionBusy) {
            return
        }
        if (discovering) {
            scanCancelled = true
            discovering = false
            status = "SCAN STOPPED"
            statusError = false
            return
        }
        if (btScan.running) {
            return
        }
        scanCancelled = false
        discovering = true
        status = "DISCOVERING…"
        statusError = false
        btScan.run(["timeout", "8", "bluetoothctl", "scan", "on"], function(code, out, err) {
            if (root.scanCancelled) {
                root.scanCancelled = false
                return
            }
            root.discovering = false
            root.load()
        })
    }

    function toggleDevice(dev) {
        if (actionBusy) {
            return
        }
        actionBusy = true
        var label = dev.connected
            ? ("DISCONNECTING · " + dev.name)
            : ((dev.paired ? "CONNECTING · " : "PAIRING · ") + dev.name)
        status = label
        statusError = false
        btAction.runScript(deviceActionScript, [dev.mac, dev.connected ? "disconnect" : "connect", dev.paired ? "yes" : "no"], function(code, out, err) {
            root.actionBusy = false
            if (code !== 0) {
                var detail = String(err || "").trim().split("\n").pop()
                if (!detail) {
                    detail = code === 124 ? "BLUETOOTH DID NOT ANSWER" : "DEVICE ACTION FAILED"
                }
                root.status = detail
                root.statusError = true
            }
            root.load()
        }, 45)
    }

    Command {
        id: btProbe
    }
    Command {
        id: btPower
    }
    Command {
        id: btScan
    }
    Command {
        id: btAction
    }

    Item {
        id: header
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 26

        StoneButton {
            id: backButton
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 58
            height: 22
            label: "‹ BACK"
            fontSize: 9
            letterSpacing: 1.4
            onTriggered: ShellState.controlView = "home"
        }

        Image {
            id: headerIcon
            anchors.left: backButton.right
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            width: 20
            height: 20
            source: Paths.fileUrl(Paths.asset(root.powered ? "ui/bluetooth-24.png" : "ui/bluetooth-off-24.png"))
            sourceSize.width: 20
            sourceSize.height: 20
            fillMode: Image.PreserveAspectFit
            smooth: true
            opacity: root.powered ? 1.0 : 0.65
        }

        Text {
            anchors.left: headerIcon.right
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: "BLUETOOTH"
            color: Theme.gold
            font.family: Theme.fontDisplay
            font.pixelSize: 15
            font.weight: Font.DemiBold
            font.letterSpacing: 3
        }

        Item {
            id: scanButton
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 26
            height: 26
            opacity: root.powered && !root.actionBusy ? 1.0 : 0.35

            Rectangle {
                anchors.fill: parent
                color: (root.discovering || scanMouse.containsMouse)
                    ? Qt.rgba(Theme.gold.r, Theme.gold.g, Theme.gold.b, 0.14)
                    : "transparent"
                border.width: 1
                border.color: root.discovering
                    ? Theme.gold
                    : (scanMouse.containsMouse ? Theme.gold : "transparent")
            }

            Image {
                anchors.centerIn: parent
                width: 20
                height: 20
                source: Paths.fileUrl(Paths.asset("ui/scan-24.png"))
                sourceSize.width: 20
                sourceSize.height: 20
                fillMode: Image.PreserveAspectFit
                smooth: true
            }

            MouseArea {
                id: scanMouse
                anchors.fill: parent
                enabled: root.powered && !root.actionBusy
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton
                onClicked: root.toggleScan()
            }
        }
    }

    Image {
        id: ruleOrnament
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: header.bottom
        anchors.topMargin: 4
        height: 12
        source: Paths.fileUrl(Paths.asset("ui/rule-ornament.png"))
        fillMode: Image.Stretch
        smooth: true
        opacity: 0.85
    }

    Item {
        id: powerRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: ruleOrnament.bottom
        anchors.topMargin: 10
        height: 34

        Image {
            id: powerIcon
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            source: Paths.fileUrl(Paths.asset(root.powered ? "ui/bluetooth-24.png" : "ui/bluetooth-off-24.png"))
            sourceSize.width: 16
            sourceSize.height: 16
            fillMode: Image.PreserveAspectFit
            smooth: true
        }

        Text {
            anchors.left: powerIcon.right
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: "BLUETOOTH"
            color: Theme.steel
            font.family: Theme.fontBody
            font.pixelSize: 10
            font.weight: Font.DemiBold
            font.letterSpacing: 2
        }

        StoneSwitch {
            id: powerSwitch
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            checked: root.powered
            enabled: root.controllerAvailable && !root.actionBusy
            onToggled: function(value) {
                root.setPower(value)
            }
        }

        Text {
            anchors.right: powerSwitch.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: root.powerState === "none" ? "NO CONTROLLER" : (root.powered ? "ON" : "OFF")
            color: root.powered ? Theme.parchment : Theme.steel
            font.family: Theme.fontAccent
            font.pixelSize: 13
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 1
            color: Theme.steelShadow
            opacity: 0.7
        }
    }

    Item {
        id: listArea
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: powerRow.bottom
        anchors.topMargin: 8
        anchors.bottom: footer.top
        anchors.bottomMargin: 8

        // Off state action row.
        Rectangle {
            visible: root.powerState !== "on" && root.controllerAvailable
            width: parent.width
            height: 42
            color: turnOnMouse.containsMouse ? Qt.rgba(Theme.deep.r, Theme.deep.g, Theme.deep.b, 0.9) : "transparent"

            Image {
                id: turnOnIcon
                anchors.left: parent.left
                anchors.leftMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                width: 20
                height: 20
                source: Paths.fileUrl(Paths.asset("ui/power-24.png"))
                sourceSize.width: 20
                sourceSize.height: 20
                fillMode: Image.PreserveAspectFit
                smooth: true
            }

            Text {
                anchors.left: turnOnIcon.right
                anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: "TURN ON BLUETOOTH"
                color: Theme.gold
                font.family: Theme.fontBody
                font.pixelSize: 11
                font.weight: Font.Medium
                font.letterSpacing: 2
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: Qt.rgba(Theme.steelShadow.r, Theme.steelShadow.g, Theme.steelShadow.b, 0.55)
            }

            MouseArea {
                id: turnOnMouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton
                onClicked: root.setPower(true)
            }
        }

        ListView {
            id: deviceList
            visible: root.powered
            anchors.fill: parent
            clip: true
            model: root.devices
            boundsBehavior: Flickable.StopAtBounds

            delegate: Item {
                id: deviceRow
                required property var modelData
                required property int index

                readonly property string metaText: {
                    var text = modelData.mac
                    if (modelData.connected) {
                        text += "  ·  CONNECTED"
                        if (modelData.paired) {
                            text += "  ·  PAIRED"
                        }
                    } else if (modelData.paired) {
                        text += "  ·  PAIRED"
                    } else {
                        text += "  ·  UNPAIRED"
                    }
                    if (modelData.battery !== "") {
                        text += "  ·  BATTERY " + modelData.battery + "%"
                    }
                    return text
                }

                width: deviceList.width
                height: 48

                Rectangle {
                    anchors.fill: parent
                    color: devMouse.containsMouse
                        ? Qt.rgba(Theme.deep.r, Theme.deep.g, Theme.deep.b, 0.9)
                        : "transparent"
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 1
                    color: Qt.rgba(Theme.steelShadow.r, Theme.steelShadow.g, Theme.steelShadow.b, 0.55)
                }

                Column {
                    anchors.left: parent.left
                    anchors.leftMargin: 4
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Text {
                        width: parent.width
                        text: deviceRow.modelData.name
                        elide: Text.ElideRight
                        color: deviceRow.modelData.connected ? Theme.gold : Theme.parchment
                        font.family: Theme.fontAccent
                        font.pixelSize: 15
                    }

                    Text {
                        width: parent.width
                        text: deviceRow.metaText
                        elide: Text.ElideRight
                        color: deviceRow.modelData.connected ? Theme.gold : Theme.steel
                        font.family: Theme.fontBody
                        font.pixelSize: 10
                        font.letterSpacing: 1.5
                    }
                }

                MouseArea {
                    id: devMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    onClicked: root.toggleDevice(deviceRow.modelData)
                }
            }
        }

        Rectangle {
            visible: deviceList.visible && deviceList.contentHeight > deviceList.height + 1
            x: parent.width - 3
            width: 3
            height: Math.max(26, Math.min(parent.height, parent.height * parent.height / Math.max(1, deviceList.contentHeight)))
            y: {
                var span = Math.max(1, deviceList.contentHeight - deviceList.height)
                var travel = Math.max(0, parent.height - height)
                return Math.max(0, Math.min(travel, (deviceList.contentY / span) * travel))
            }
            radius: 0
            color: Theme.steelShadow
        }
    }

    Rectangle {
        id: footer
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 28
        color: "transparent"

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 1
            color: Theme.steelShadow
        }

        Text {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.status
            elide: Text.ElideRight
            color: root.statusError ? Theme.ember : Theme.steel
            font.family: Theme.fontBody
            font.pixelSize: 10
            font.letterSpacing: 1.5
        }
    }
}
