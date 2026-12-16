import QtQuick
import Quickshell.Services.UPower
import "../Core"
import "../Components"

Item {
    id: root

    width: 430

    readonly property int desiredHeight: ShellState.controlView === "home" ? 524 : 522
    height: desiredHeight

    readonly property bool panelVisible: ShellState.activePanel === "control-center"
    property bool homeStateReady: false
    property bool pendingInitialFocus: false

    // Live home state.
    property int volume: 0
    property bool volumeMuted: false
    property bool volumeAvailable: false
    property int micLevel: 0
    property bool micMuted: false
    property bool micAvailable: false
    property int brightness: 0
    property int brightnessRaw: 0
    property int brightnessRawMax: 0
    property bool brightnessAvailable: false
    readonly property var upowerBattery: {
        var device = UPower.displayDevice
        return (device && device.isPresent !== false && device.isLaptopBattery !== false) ? device : null
    }
    readonly property bool batteryAvailable: upowerBattery !== null && upowerBattery.percentage > 0
    readonly property int batteryPercent: {
        if (!batteryAvailable) {
            return 0
        }
        var raw = upowerBattery.percentage
        return Math.max(0, Math.min(100, Math.round(raw <= 1 ? raw * 100 : raw)))
    }
    readonly property string batteryStatus: batteryAvailable ? root.batteryStateText(upowerBattery.state) : ""
    property bool wifiOn: false
    property bool wifiHasDevice: false
    property bool wifiConnected: false
    property string wifiSsid: ""
    property int wifiSignal: -1
    readonly property var btAdapter: BluetoothService.adapter
    // "none", "off", "on"
    readonly property string btState: !btAdapter ? "none" : (btAdapter.enabled ? "on" : "off")
    readonly property bool btPowered: btState === "on"
    readonly property int btConnections: {
        if (!btAdapter || !btAdapter.enabled) {
            return 0
        }
        var list = BluetoothService.devices
        var count = 0
        for (var i = 0; i < list.length; ++i) {
            if (list[i] && list[i].connected) {
                count += 1
            }
        }
        return count
    }

    property bool volumeBusy: false
    property bool micBusy: false
    property bool brightnessBusy: false
    property bool wifiBusy: false
    readonly property bool btBusy: BluetoothService.busy

    readonly property string volumeText: !volumeAvailable
        ? "Unavailable"
        : (volume + "%" + (volumeMuted ? " · muted" : ""))
    readonly property string micText: !micAvailable
        ? "Unavailable"
        : (micLevel + "%" + (micMuted ? " · muted" : ""))
    readonly property string brightnessText: brightnessAvailable
        ? (brightness + "%")
        : "Unavailable"
    readonly property string batteryText: !batteryAvailable
        ? "No battery"
        : (batteryPercent + "%" + (batteryStatus !== "" ? " · " + batteryStatus : ""))
    readonly property string wifiText: {
        if (!wifiOn) {
            return "Off"
        }
        if (!wifiHasDevice) {
            return "No Wi-Fi"
        }
        if (!wifiConnected) {
            return "Disconnected"
        }
        var base = wifiSsid !== "" ? wifiSsid : "Connected"
        return base + (wifiSignal >= 0 ? " · " + wifiSignal + "%" : "")
    }
    readonly property string bluetoothText: {
        if (btState === "none") {
            return "No controller"
        }
        if (!btPowered) {
            return "Off"
        }
        if (btConnections > 0) {
            return "On · " + btConnections + " connected"
        }
        return "On"
    }

    function batteryStateText(state) {
        if (state === UPowerDeviceState.Charging || state === UPowerDeviceState.PendingCharge) {
            return "Charging"
        }
        if (state === UPowerDeviceState.Discharging || state === UPowerDeviceState.PendingDischarge) {
            return "Discharging"
        }
        if (state === UPowerDeviceState.FullyCharged) {
            return "Full"
        }
        if (state === UPowerDeviceState.Empty) {
            return "Empty"
        }
        return ""
    }

    readonly property string probeScript: `
echo "==VOLUME=="
timeout 2 wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null || true
echo "==MIC=="
timeout 2 wpctl get-volume @DEFAULT_AUDIO_SOURCE@ 2>/dev/null || true
echo "==BRIGHTNESS=="
timeout 2 brightnessctl -m 2>/dev/null || true
echo "==WIFI=="
radio=$(timeout 2 nmcli -t -f WIFI radio 2>/dev/null || true)
dline=$(timeout 2 nmcli -t -f DEVICE,TYPE,STATE device status 2>/dev/null | awk -F: '$2=="wifi" && $1 !~ /^p2p-/ {print $1":"$3; exit}')
dev=$(printf '%s' "$dline" | cut -d: -f1)
state=$(printf '%s' "$dline" | cut -d: -f2)
ssid=""
sig=""
if [ "$state" = "connected" ] && [ -n "$dev" ]; then
  iwout=$(timeout 1 iw dev "$dev" link 2>/dev/null || true)
  ssid=$(printf '%s\n' "$iwout" | sed -n 's/^[[:space:]]*SSID:[[:space:]]*//p' | head -n 1)
  dbm=$(printf '%s\n' "$iwout" | awk '/signal:/ {print $2; exit}')
  if [ -n "$dbm" ]; then
    sig=$(( 2 * (dbm + 100) ))
    if [ "$sig" -lt 0 ]; then sig=0; fi
    if [ "$sig" -gt 100 ]; then sig=100; fi
  fi
fi
printf 'radio:%s\n' "$radio"
printf 'dev:%s\n' "$dev"
printf 'state:%s\n' "$state"
printf 'ssid:%s\n' "$ssid"
printf 'signal:%s\n' "$sig"
`

    function parseSections(out) {
        var sections = {}
        var current = ""
        var lines = String(out || "").split("\n")
        for (var i = 0; i < lines.length; ++i) {
            var line = lines[i]
            if (line.length >= 4 && line.slice(0, 2) === "==" && line.slice(-2) === "==") {
                current = line.slice(2, -2)
                sections[current] = []
            } else if (current !== "") {
                sections[current].push(line)
            }
        }
        return sections
    }

    function parseKeyValues(lines) {
        var values = {}
        for (var i = 0; i < lines.length; ++i) {
            var line = lines[i]
            var idx = line.indexOf(":")
            if (idx > 0) {
                values[line.slice(0, idx)] = line.slice(idx + 1)
            }
        }
        return values
    }

    function applyState(out) {
        var sections = parseSections(out)

        var volumeTextRaw = (sections.VOLUME || []).join("\n")
        var volumeMatch = volumeTextRaw.match(/Volume:\s*([0-9.]+)/)
        if (volumeMatch) {
            if (!root.volumeBusy) {
                root.volumeAvailable = true
                root.volume = Math.round(parseFloat(volumeMatch[1]) * 100)
                root.volumeMuted = volumeTextRaw.indexOf("[MUTED]") >= 0
            }
        } else if (!root.volumeBusy) {
            root.volumeAvailable = false
        }

        var micTextRaw = (sections.MIC || []).join("\n")
        var micMatch = micTextRaw.match(/Volume:\s*([0-9.]+)/)
        if (micMatch) {
            if (!root.micBusy) {
                root.micAvailable = true
                root.micLevel = Math.round(parseFloat(micMatch[1]) * 100)
                root.micMuted = micTextRaw.indexOf("[MUTED]") >= 0
            }
        } else if (!root.micBusy) {
            root.micAvailable = false
        }

        var brightnessRaw = (sections.BRIGHTNESS || []).join("\n").trim()
        if (brightnessRaw !== "") {
            var fields = brightnessRaw.split("\n")[0].split(",")
            var currentRaw = fields.length >= 5 ? parseInt(fields[2], 10) : NaN
            var percent = fields.length >= 5 ? parseInt(fields[3], 10) : NaN
            var maxRaw = fields.length >= 5 ? parseInt(fields[4], 10) : NaN
            if (!isNaN(currentRaw) && !isNaN(percent) && !isNaN(maxRaw) && maxRaw > 0) {
                if (!root.brightnessBusy) {
                    root.brightnessAvailable = true
                    root.brightnessRawMax = maxRaw
                    root.brightnessRaw = Math.max(0, Math.min(maxRaw, currentRaw))
                    root.brightness = Math.max(0, Math.min(100, percent))
                }
            } else if (!root.brightnessBusy) {
                root.brightnessAvailable = false
            }
        } else if (!root.brightnessBusy) {
            root.brightnessAvailable = false
        }

        if (!root.wifiBusy) {
            var wifiMap = parseKeyValues(sections.WIFI || [])
            root.wifiOn = wifiMap.radio === "enabled"
            root.wifiHasDevice = (wifiMap.dev || "") !== ""
            root.wifiConnected = wifiMap.state === "connected"
            root.wifiSsid = wifiMap.ssid || ""
            var sig = parseInt(wifiMap.signal, 10)
            root.wifiSignal = isNaN(sig) ? -1 : sig
        }

        root.homeStateReady = true
        if (root.pendingInitialFocus
                && ShellState.activePanel === "control-center"
                && ShellState.controlView === "home") {
            root.pendingInitialFocus = false
            root.focusFirst()
        }
    }

    function probe() {
        if (homeProbe.running) {
            return
        }
        homeProbe.runScript(probeScript, [], function(code, out, err) {
            root.applyState(out)
        }, 10)
    }

    function focusHomeControl() {
        var controls = [
            volumeMute, volumeSlider, caffeineSwitch,
            wifiSwitch, wifiChevron,
            bluetoothSwitch, bluetoothChevron,
            brightnessSlider, micMute, micSlider
        ]
        for (var i = 0; i < controls.length; ++i) {
            var control = controls[i]
            if (control && control.visible && control.enabled !== false && control.activeFocusOnTab) {
                control.forceActiveFocus()
                return
            }
        }
    }

    function focusFirst() {
        if (ShellState.activePanel !== "control-center") {
            root.pendingInitialFocus = false
            return
        }
        if (ShellState.controlView === "wifi") {
            root.pendingInitialFocus = false
            wifiView.focusFirst()
            return
        }
        if (ShellState.controlView === "bluetooth") {
            root.pendingInitialFocus = false
            btView.focusFirst()
            return
        }
        if (!root.homeStateReady) {
            root.pendingInitialFocus = true
            initialFocusFallback.restart()
            return
        }
        root.focusHomeControl()
    }

    function handleView() {
        if (ShellState.activePanel !== "control-center") {
            root.pendingInitialFocus = false
            return
        }
        if (ShellState.controlView === "wifi") {
            root.pendingInitialFocus = false
            wifiView.activate()
            wifiView.focusFirst()
        } else if (ShellState.controlView === "bluetooth") {
            root.pendingInitialFocus = false
            btView.activate()
            btView.focusFirst()
        } else {
            probe()
            viewFocusTimer.restart()
        }
    }

    function scheduleVolume() {
        root.volumeBusy = true
        volumeTimer.restart()
    }

    function onVolumeMoved(value) {
        root.volume = Math.round(value)
        scheduleVolume()
    }

    function commitVolume() {
        if (volumeCmd.running) {
            volumeTimer.restart()
            return
        }
        root.volumeBusy = true
        var fraction = (root.volume / 100).toFixed(2)
        volumeCmd.run(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", fraction], function(code, out, err) {
            root.volumeBusy = false
            root.probe()
        })
    }

    function onMicMoved(value) {
        root.micLevel = Math.round(value)
        root.micBusy = true
        micTimer.restart()
    }

    function commitMic() {
        if (micCmd.running) {
            micTimer.restart()
            return
        }
        root.micBusy = true
        var fraction = (root.micLevel / 100).toFixed(2)
        micCmd.run(["wpctl", "set-volume", "@DEFAULT_AUDIO_SOURCE@", fraction], function(code, out, err) {
            root.micBusy = false
            root.probe()
        })
    }

    function brightnessPercent(raw, max) {
        if (max <= 0) {
            return 0
        }
        return Math.max(0, Math.min(100, Math.round(raw * 100 / max)))
    }

    function onBrightnessMoved(value) {
        var max = root.brightnessRawMax
        if (max <= 0) {
            return
        }
        var raw = Math.max(0, Math.min(max, Math.round(value)))
        root.brightnessRaw = raw
        root.brightness = root.brightnessPercent(raw, max)
        root.brightnessBusy = true
        brightnessTimer.restart()
    }

    function commitBrightness() {
        if (brightnessCmd.running) {
            brightnessTimer.restart()
            return
        }
        root.brightnessBusy = true
        brightnessCmd.run(["brightnessctl", "set", String(root.brightnessRaw)], function(code, out, err) {
            root.brightnessBusy = false
            root.probe()
        })
    }

    function toggleVolumeMute() {
        if (!root.volumeAvailable || root.volumeBusy || volumeMuteCmd.running) {
            return
        }
        root.volumeBusy = true
        root.volumeMuted = !root.volumeMuted
        volumeMuteCmd.run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"], function(code, out, err) {
            root.volumeBusy = false
            root.probe()
        })
    }

    function toggleMicMute() {
        if (!root.micAvailable || root.micBusy || micMuteCmd.running) {
            return
        }
        root.micBusy = true
        root.micMuted = !root.micMuted
        micMuteCmd.run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"], function(code, out, err) {
            root.micBusy = false
            root.probe()
        })
    }

    function setWifiRadio(on) {
        if (root.wifiBusy || wifiRadioCmd.running) {
            return
        }
        root.wifiBusy = true
        root.wifiOn = on
        root.wifiConnected = false
        wifiRadioCmd.run(["nmcli", "radio", "wifi", on ? "on" : "off"], function(code, out, err) {
            root.wifiBusy = false
            root.probe()
        })
    }

    function setBluetoothPower(on) {
        if (!root.btAdapter || root.btBusy) {
            return
        }
        BluetoothService.setPower(on)
    }

    Connections {
        target: ShellState
        function onActivePanelChanged() {
            root.handleView()
        }
        function onControlViewChanged() {
            root.handleView()
        }
    }
    Timer {
        id: viewFocusTimer
        interval: 30
        repeat: false
        onTriggered: root.focusFirst()
    }
    Timer {
        id: initialFocusFallback
        interval: 600
        repeat: false
        onTriggered: {
            if (root.pendingInitialFocus) {
                root.pendingInitialFocus = false
                root.focusHomeControl()
            }
        }
    }

    Command {
        id: homeProbe
    }
    Command {
        id: volumeCmd
    }
    Command {
        id: micCmd
    }
    Command {
        id: brightnessCmd
    }
    Command {
        id: volumeMuteCmd
    }
    Command {
        id: micMuteCmd
    }
    Command {
        id: wifiRadioCmd
    }

    Timer {
        id: homePollTimer
        interval: 2000
        repeat: true
        running: root.panelVisible && ShellState.controlView === "home"
        onTriggered: root.probe()
    }

    Timer {
        id: volumeTimer
        interval: 110
        repeat: false
        onTriggered: root.commitVolume()
    }
    Timer {
        id: micTimer
        interval: 110
        repeat: false
        onTriggered: root.commitMic()
    }
    Timer {
        id: brightnessTimer
        interval: 110
        repeat: false
        onTriggered: root.commitBrightness()
    }

    // Keep the layer surface transparent outside the carved stone silhouette;
    // only fill the interior inside StoneFrame's inner edge.
    Rectangle {
        anchors.fill: parent
        anchors.margins: 31
        color: Theme.night
    }

    // Swallow clicks on blank panel space so they do not reach the outside
    // click-to-close overlay behind it.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: {}
    }

    StoneFrame {
        anchors.fill: parent
    }

    Item {
        id: content
        anchors.fill: parent
        anchors.leftMargin: 36
        anchors.rightMargin: 36
        anchors.topMargin: 34
        anchors.bottomMargin: 34

        Item {
            id: homeView
            anchors.fill: parent
            visible: ShellState.controlView === "home"

            Text {
                id: homeTitle
                anchors.left: parent.left
                anchors.top: parent.top
                text: "CONTROL CENTER"
                color: Theme.gold
                font.family: Theme.fontDisplay
                font.pixelSize: 15
                font.weight: Font.DemiBold
                font.letterSpacing: 3
            }

            Item {
                id: rows
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: homeTitle.bottom
                anchors.topMargin: 10

                // Volume
                Rectangle {
                    id: volumeRow
                    width: parent.width
                    height: 66
                    color: "transparent"

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        height: 1
                        color: Theme.steelShadow
                    }

                    Item {
                        id: volumeHead
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.topMargin: 11
                        height: 22

                        Image {
                            id: volumeIcon
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: 16
                            height: 16
                            source: Paths.fileUrl(Paths.asset("icons/volume.png"))
                            sourceSize.width: 16
                            sourceSize.height: 16
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            opacity: root.volumeMuted ? 0.65 : 1.0
                        }

                        Text {
                            id: volumeLabel
                            anchors.left: volumeIcon.right
                            anchors.leftMargin: 9
                            anchors.verticalCenter: parent.verticalCenter
                            text: "VOLUME"
                            color: Theme.steel
                            font.family: Theme.fontBody
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.letterSpacing: 2
                        }

                        StoneButton {
                            id: volumeMute
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: 56
                            height: 18
                            label: root.volumeMuted ? "UNMUTE" : "MUTE"
                            fontSize: 8
                            letterSpacing: 1.2
                            highlighted: root.volumeMuted
                            enabled: root.volumeAvailable && !root.volumeBusy
                            onTriggered: root.toggleVolumeMute()
                        }

                        Text {
                            anchors.left: volumeLabel.right
                            anchors.leftMargin: 8
                            anchors.right: volumeMute.left
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideLeft
                            text: root.volumeText
                            color: root.volumeMuted ? Theme.ember : Theme.parchment
                            font.family: Theme.fontAccent
                            font.pixelSize: 13
                        }
                    }

                    StoneSlider {
                        id: volumeSlider
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: volumeHead.bottom
                        anchors.topMargin: 6
                        value: root.volume
                        enabled: root.volumeAvailable
                        onMoved: function(value) {
                            root.onVolumeMoved(value)
                        }
                    }
                }

                // Battery
                Rectangle {
                    id: batteryRow
                    anchors.top: volumeRow.bottom
                    width: parent.width
                    height: 60
                    color: "transparent"

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        height: 1
                        color: Theme.steelShadow
                    }

                    Item {
                        id: batteryHead
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.topMargin: 11
                        height: 22

                        Item {
                            id: batteryIcon
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: 18
                            height: 12

                            Rectangle {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                width: 15
                                height: 10
                                color: "transparent"
                                border.width: 1
                                border.color: Theme.gold

                                Rectangle {
                                    x: 2
                                    y: 2
                                    height: 4
                                    width: Math.max(0, (root.batteryPercent / 100) * 9)
                                    color: Theme.gold
                                }
                            }

                            Rectangle {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                width: 2
                                height: 5
                                color: Theme.gold
                            }
                        }

                        Text {
                            id: batteryLabel
                            anchors.left: batteryIcon.right
                            anchors.leftMargin: 9
                            anchors.verticalCenter: parent.verticalCenter
                            text: "BATTERY"
                            color: Theme.steel
                            font.family: Theme.fontBody
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.letterSpacing: 2
                        }

                        Text {
                            anchors.left: batteryLabel.right
                            anchors.leftMargin: 8
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideLeft
                            text: root.batteryText
                            color: Theme.parchment
                            font.family: Theme.fontAccent
                            font.pixelSize: 13
                        }
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: batteryHead.bottom
                        anchors.topMargin: 9
                        height: 6
                        color: Theme.night
                        border.width: 1
                        border.color: Theme.steelShadow

                        Rectangle {
                            x: 1
                            y: 1
                            height: parent.height - 2
                            width: root.batteryAvailable
                                ? Math.max(0, (root.batteryPercent / 100) * (parent.width - 2))
                                : 0
                            color: Theme.gold
                        }
                    }
                }

                // Keep awake (logind idle + lid-switch inhibitor)
                Rectangle {
                    id: caffeineRow
                    anchors.top: batteryRow.bottom
                    width: parent.width
                    height: 46
                    color: "transparent"

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        height: 1
                        color: Theme.steelShadow
                    }

                    Item {
                        id: caffeineHead
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.topMargin: 10
                        height: 24

                        Image {
                            id: caffeineIcon
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: 18
                            height: 18
                            source: Paths.fileUrl(Paths.asset("ui/cup-24.png"))
                            sourceSize.width: 18
                            sourceSize.height: 18
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            opacity: Caffeine.enabled ? 1.0 : 0.65
                        }

                        Text {
                            id: caffeineLabel
                            anchors.left: caffeineIcon.right
                            anchors.leftMargin: 9
                            anchors.verticalCenter: parent.verticalCenter
                            text: "KEEP AWAKE"
                            color: Theme.steel
                            font.family: Theme.fontBody
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.letterSpacing: 2
                        }

                        StoneSwitch {
                            id: caffeineSwitch
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            checked: Caffeine.enabled
                            onToggled: function(value) {
                                Caffeine.enabled = value
                            }
                        }

                        Text {
                            anchors.left: caffeineLabel.right
                            anchors.leftMargin: 8
                            anchors.right: caffeineSwitch.left
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideLeft
                            text: Caffeine.enabled ? "ON · SLEEP BLOCKED" : "OFF"
                            color: Caffeine.enabled ? Theme.gold : Theme.parchment
                            font.family: Theme.fontAccent
                            font.pixelSize: 12
                        }
                    }
                }

                // Wi-Fi
                Rectangle {
                    id: wifiRow
                    anchors.top: caffeineRow.bottom
                    width: parent.width
                    height: 46
                    color: "transparent"

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        height: 1
                        color: Theme.steelShadow
                    }

                    Item {
                        id: wifiHead
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.topMargin: 10
                        height: 24

                        Image {
                            id: wifiIcon
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: 18
                            height: 18
                            source: Paths.fileUrl(Paths.asset(root.wifiOn ? "ui/wifi-24.png" : "ui/wifi-off-24.png"))
                            sourceSize.width: 18
                            sourceSize.height: 18
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                        }

                        Text {
                            id: wifiLabel
                            anchors.left: wifiIcon.right
                            anchors.leftMargin: 9
                            anchors.verticalCenter: parent.verticalCenter
                            text: "WI-FI"
                            color: Theme.steel
                            font.family: Theme.fontBody
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.letterSpacing: 2
                        }

                        Item {
                            id: wifiChevron
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: 22
                            height: 22
                            activeFocusOnTab: true

                            Rectangle {
                                anchors.fill: parent
                                color: wifiChevronMouse.containsMouse || wifiChevron.activeFocus
                                    ? Qt.rgba(Theme.gold.r, Theme.gold.g, Theme.gold.b, 0.14)
                                    : "transparent"
                                border.width: wifiChevron.activeFocus ? 2 : 1
                                border.color: wifiChevronMouse.containsMouse || wifiChevron.activeFocus
                                    ? Theme.gold
                                    : "transparent"
                            }

                            Keys.onPressed: function(event) {
                                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                                    || event.key === Qt.Key_Space || event.key === Qt.Key_Right) {
                                    ShellState.controlView = "wifi"
                                    event.accepted = true
                                }
                            }

                            Image {
                                anchors.centerIn: parent
                                width: 14
                                height: 14
                                source: Paths.fileUrl(Paths.asset("ui/chevron-24.png"))
                                sourceSize.width: 14
                                sourceSize.height: 14
                                fillMode: Image.PreserveAspectFit
                                rotation: -90
                                smooth: true
                            }

                            MouseArea {
                                id: wifiChevronMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton
                                onClicked: ShellState.controlView = "wifi"
                            }
                        }

                        StoneSwitch {
                            id: wifiSwitch
                            anchors.right: wifiChevron.left
                            anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            checked: root.wifiOn
                            enabled: root.wifiHasDevice && !root.wifiBusy
                            onToggled: function(value) {
                                root.setWifiRadio(value)
                            }
                        }

                        Text {
                            anchors.left: wifiLabel.right
                            anchors.leftMargin: 8
                            anchors.right: wifiSwitch.left
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideLeft
                            text: root.wifiText
                            color: Theme.parchment
                            font.family: Theme.fontAccent
                            font.pixelSize: 12
                        }
                    }
                }

                // Bluetooth
                Rectangle {
                    id: bluetoothRow
                    anchors.top: wifiRow.bottom
                    width: parent.width
                    height: 46
                    color: "transparent"

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        height: 1
                        color: Theme.steelShadow
                    }

                    Item {
                        id: bluetoothHead
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.topMargin: 10
                        height: 24

                        Image {
                            id: bluetoothIcon
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: 18
                            height: 18
                            source: Paths.fileUrl(Paths.asset(root.btPowered ? "ui/bluetooth-24.png" : "ui/bluetooth-off-24.png"))
                            sourceSize.width: 18
                            sourceSize.height: 18
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                        }

                        Text {
                            id: bluetoothLabel
                            anchors.left: bluetoothIcon.right
                            anchors.leftMargin: 9
                            anchors.verticalCenter: parent.verticalCenter
                            text: "BLUETOOTH"
                            color: Theme.steel
                            font.family: Theme.fontBody
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.letterSpacing: 2
                        }

                        Item {
                            id: bluetoothChevron
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: 22
                            height: 22
                            activeFocusOnTab: true

                            Rectangle {
                                anchors.fill: parent
                                color: bluetoothChevronMouse.containsMouse || bluetoothChevron.activeFocus
                                    ? Qt.rgba(Theme.gold.r, Theme.gold.g, Theme.gold.b, 0.14)
                                    : "transparent"
                                border.width: bluetoothChevron.activeFocus ? 2 : 1
                                border.color: bluetoothChevronMouse.containsMouse || bluetoothChevron.activeFocus
                                    ? Theme.gold
                                    : "transparent"
                            }

                            Keys.onPressed: function(event) {
                                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                                    || event.key === Qt.Key_Space || event.key === Qt.Key_Right) {
                                    ShellState.controlView = "bluetooth"
                                    event.accepted = true
                                }
                            }

                            Image {
                                anchors.centerIn: parent
                                width: 14
                                height: 14
                                source: Paths.fileUrl(Paths.asset("ui/chevron-24.png"))
                                sourceSize.width: 14
                                sourceSize.height: 14
                                fillMode: Image.PreserveAspectFit
                                rotation: -90
                                smooth: true
                            }

                            MouseArea {
                                id: bluetoothChevronMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton
                                onClicked: ShellState.controlView = "bluetooth"
                            }
                        }

                        StoneSwitch {
                            id: bluetoothSwitch
                            anchors.right: bluetoothChevron.left
                            anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            checked: root.btPowered
                            enabled: root.btState !== "none" && !root.btBusy
                            onToggled: function(value) {
                                root.setBluetoothPower(value)
                            }
                        }

                        Text {
                            anchors.left: bluetoothLabel.right
                            anchors.leftMargin: 8
                            anchors.right: bluetoothSwitch.left
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideLeft
                            text: root.bluetoothText
                            color: Theme.parchment
                            font.family: Theme.fontAccent
                            font.pixelSize: 12
                        }
                    }
                }

                // Brightness
                Rectangle {
                    id: brightnessRow
                    anchors.top: bluetoothRow.bottom
                    width: parent.width
                    height: 66
                    color: "transparent"

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        height: 1
                        color: Theme.steelShadow
                    }

                    Item {
                        id: brightnessHead
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.topMargin: 11
                        height: 22

                        Image {
                            id: brightnessIcon
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: 16
                            height: 16
                            source: Paths.fileUrl(Paths.asset("ui/brightness-24.png"))
                            sourceSize.width: 16
                            sourceSize.height: 16
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                        }

                        Text {
                            id: brightnessLabel
                            anchors.left: brightnessIcon.right
                            anchors.leftMargin: 9
                            anchors.verticalCenter: parent.verticalCenter
                            text: "BRIGHTNESS"
                            color: Theme.steel
                            font.family: Theme.fontBody
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.letterSpacing: 2
                        }

                        Text {
                            anchors.left: brightnessLabel.right
                            anchors.leftMargin: 8
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideLeft
                            text: root.brightnessText
                            color: Theme.parchment
                            font.family: Theme.fontAccent
                            font.pixelSize: 13
                        }
                    }

                    StoneSlider {
                        id: brightnessSlider
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: brightnessHead.bottom
                        anchors.topMargin: 6
                        from: 0
                        to: root.brightnessRawMax > 0 ? root.brightnessRawMax : 100
                        value: root.brightnessRaw
                        enabled: root.brightnessAvailable
                        onMoved: function(value) {
                            root.onBrightnessMoved(value)
                        }
                    }
                }

                // Microphone
                Rectangle {
                    id: microphoneRow
                    anchors.top: brightnessRow.bottom
                    width: parent.width
                    height: 66
                    color: "transparent"

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        height: 1
                        color: Theme.steelShadow
                    }

                    Item {
                        id: micHead
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.topMargin: 11
                        height: 22

                        Image {
                            id: micIcon
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: 16
                            height: 16
                            source: Paths.fileUrl(Paths.asset(root.micMuted ? "ui/mic-muted-24.png" : "ui/mic-24.png"))
                            sourceSize.width: 16
                            sourceSize.height: 16
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                        }

                        Text {
                            id: micLabel
                            anchors.left: micIcon.right
                            anchors.leftMargin: 9
                            anchors.verticalCenter: parent.verticalCenter
                            text: "MICROPHONE"
                            color: Theme.steel
                            font.family: Theme.fontBody
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.letterSpacing: 2
                        }

                        StoneButton {
                            id: micMute
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: 56
                            height: 18
                            label: root.micMuted ? "UNMUTE" : "MUTE"
                            fontSize: 8
                            letterSpacing: 1.2
                            highlighted: root.micMuted
                            enabled: root.micAvailable && !root.micBusy
                            onTriggered: root.toggleMicMute()
                        }

                        Text {
                            anchors.left: micLabel.right
                            anchors.leftMargin: 8
                            anchors.right: micMute.left
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideLeft
                            text: root.micText
                            color: root.micMuted ? Theme.ember : Theme.parchment
                            font.family: Theme.fontAccent
                            font.pixelSize: 13
                        }
                    }

                    StoneSlider {
                        id: micSlider
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: micHead.bottom
                        anchors.topMargin: 6
                        value: root.micLevel
                        enabled: root.micAvailable
                        onMoved: function(value) {
                            root.onMicMoved(value)
                        }
                    }
                }
            }
        }

        WifiView {
            id: wifiView
            anchors.fill: parent
            visible: ShellState.controlView === "wifi"
        }

        BluetoothView {
            id: btView
            anchors.fill: parent
            visible: ShellState.controlView === "bluetooth"
        }
    }
}
