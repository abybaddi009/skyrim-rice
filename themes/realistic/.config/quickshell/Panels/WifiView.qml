import QtQuick
import "../Core"
import "../Components"

Item {
    id: root

    property bool loading: false
    property bool radioOn: false
    property bool hasDevice: false
    property var networks: []
    property string status: "READING…"
    property bool statusError: false
    property bool actionBusy: false
    property bool authVisible: false
    property string authSsid: ""
    property string authError: ""
    property string pskText: ""
    property bool reloadPending: false
    property bool reloadScan: false

    readonly property string wifiProbeScript: `
radio=$(timeout 2 nmcli -t -f WIFI radio 2>/dev/null || true)
dev=$(timeout 2 nmcli -t -f DEVICE,TYPE,STATE device status 2>/dev/null | awk -F: '$2=="wifi" && $1 !~ /^p2p-/ {print $1; exit}')
printf 'RADIO:%s\nDEVICE:%s\n' "$radio" "$dev"
if [ "$radio" = "enabled" ] && [ -n "$dev" ]; then
  timeout 15 nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY device wifi list --rescan "$1" 2>/dev/null || true
fi
`

    readonly property string radioScript: `
if timeout 5 nmcli radio wifi "$1" >/dev/null 2>&1; then
  exit 0
fi
echo "COULD NOT CHANGE WI-FI RADIO" >&2
exit 1
`

    readonly property string disconnectScript: `
dev=$(timeout 2 nmcli -t -f DEVICE,TYPE device status 2>/dev/null | awk -F: '$2=="wifi" && $1 !~ /^p2p-/ {print $1; exit}')
if [ -z "$dev" ]; then
  echo "NO WI-FI DEVICE" >&2
  exit 1
fi
if timeout 10 nmcli device disconnect "$dev" >/dev/null 2>&1; then
  exit 0
fi
echo "COULD NOT DISCONNECT" >&2
exit 1
`

    readonly property string connectScript: `
ssid="$1"
pass="$2"
uuid=$(timeout 3 nmcli -t -f UUID,TYPE connection show 2>/dev/null | while IFS=: read -r u t; do
  [ "$t" = "802-11-wireless" ] || continue
  s=$(timeout 2 nmcli -t -g 802-11-wireless.ssid connection show "$u" 2>/dev/null)
  if [ "$s" = "$ssid" ]; then
    printf '%s' "$u"
    break
  fi
done)
if [ -n "$uuid" ]; then
  if [ -n "$pass" ]; then
    km=$(timeout 2 nmcli -t -g 802-11-wireless-security.key-mgmt connection show "$uuid" 2>/dev/null)
    if [ "$km" = "sae" ]; then prop="wifi-sec.sae-password"; else prop="wifi-sec.psk"; fi
    if ! timeout 5 nmcli connection modify "$uuid" "$prop" "$pass" >/dev/null 2>&1; then
      echo "COULD NOT SAVE THE PASSWORD" >&2
      exit 1
    fi
  fi
  out=$(timeout 45 nmcli connection up "$uuid" 2>&1)
  rc=$?
else
  if [ -n "$pass" ]; then
    out=$(timeout 45 nmcli device wifi connect "$ssid" password "$pass" 2>&1)
    rc=$?
  else
    out=$(timeout 45 nmcli device wifi connect "$ssid" 2>&1)
    rc=$?
  fi
fi
if [ "$rc" -ne 0 ]; then
  printf '%s\n' "$out" | sed '/^$/d' | tail -n 1 >&2
  exit 1
fi
exit 0
`

    function activate() {
        authVisible = false
        authError = ""
        pskText = ""
        pskInput.text = ""
        load(true)
        backFocusTimer.restart()
    }

    function focusFirst() {
        backFocusTimer.restart()
    }

    function splitNmcli(line) {
        var fields = []
        var current = ""
        var escaped = false
        for (var i = 0; i < line.length; ++i) {
            var ch = line.charAt(i)
            if (escaped) {
                current += ch
                escaped = false
            } else if (ch === "\\") {
                escaped = true
            } else if (ch === ":") {
                fields.push(current)
                current = ""
            } else {
                current += ch
            }
        }
        fields.push(current)
        return fields
    }

    function load(scan) {
        if (wifiProbe.running) {
            reloadPending = true
            reloadScan = reloadScan || scan
            return
        }
        loading = true
        status = scan ? "SCANNING…" : "READING…"
        statusError = false
        wifiProbe.runScript(wifiProbeScript, [scan ? "yes" : "no"], function(code, out, err) {
            root.loading = false
            root.applyWifi(out)
            if (root.reloadPending) {
                var nextScan = root.reloadScan
                root.reloadPending = false
                root.reloadScan = false
                root.load(nextScan)
            }
        }, 22)
    }

    function applyWifi(out) {
        var lines = String(out || "").split("\n")
        var radio = false
        var device = ""
        if (lines.length > 0 && lines[0].indexOf("RADIO:") === 0) {
            radio = lines[0].slice(6).trim() === "enabled"
        }
        if (lines.length > 1 && lines[1].indexOf("DEVICE:") === 0) {
            device = lines[1].slice(7).trim()
        }
        radioOn = radio
        hasDevice = device !== ""

        var pooled = {}
        var order = []
        if (radio && hasDevice) {
            for (var i = 2; i < lines.length; ++i) {
                if (lines[i] === "") {
                    continue
                }
                var fields = splitNmcli(lines[i])
                if (fields.length < 4) {
                    continue
                }
                var inUse = fields[0]
                var ssid = fields[1]
                if (ssid === "") {
                    continue
                }
                var strength = parseInt(fields[2], 10)
                if (isNaN(strength)) {
                    strength = 0
                }
                var security = fields.slice(3).join(":")
                var guard = security.trim()
                if (guard === "--") {
                    guard = ""
                }
                var active = inUse.trim() === "*"
                if (!pooled.hasOwnProperty(ssid)) {
                    pooled[ssid] = {
                        ssid: ssid,
                        signal: strength,
                        security: guard,
                        active: active
                    }
                    order.push(ssid)
                } else {
                    var previous = pooled[ssid]
                    if (strength > previous.signal) {
                        pooled[ssid] = {
                            ssid: ssid,
                            signal: strength,
                            security: guard,
                            active: previous.active || active
                        }
                    } else if (active && !previous.active) {
                        previous.active = true
                    }
                }
            }
        }
        var result = []
        for (var j = 0; j < order.length; ++j) {
            result.push(pooled[order[j]])
        }
        result.sort(function(a, b) {
            if (a.active !== b.active) {
                return a.active ? -1 : 1
            }
            if (a.signal !== b.signal) {
                return b.signal - a.signal
            }
            return a.ssid.toLowerCase().localeCompare(b.ssid.toLowerCase())
        })
        networks = result

        if (!radio) {
            status = "WI-FI IS OFF"
        } else if (!hasDevice) {
            status = "NO WI-FI DEVICE"
        } else if (result.length === 0) {
            status = "NO NETWORKS IN RANGE"
        } else {
            var activeNet = null
            for (var k = 0; k < result.length; ++k) {
                if (result[k].active) {
                    activeNet = result[k]
                    break
                }
            }
            status = activeNet ? ("ACTIVE · " + activeNet.ssid) : "SELECT A NETWORK"
        }
    }

    function scan() {
        if (!radioOn || !hasDevice || actionBusy) {
            return
        }
        load(true)
    }

    function setPower(on) {
        if (actionBusy || radioBusy.running) {
            return
        }
        actionBusy = true
        status = on ? "TURNING WI-FI ON…" : "TURNING WI-FI OFF…"
        statusError = false
        radioBusy.runScript(radioScript, [on ? "on" : "off"], function(code, out, err) {
            root.actionBusy = false
            if (code !== 0) {
                root.status = (String(err || "").trim().split("\n").pop() || "COULD NOT CHANGE WI-FI RADIO")
                root.statusError = true
            }
            root.load(false)
        }, 10)
    }

    function runAction(label, script, args) {
        if (actionBusy) {
            return
        }
        actionBusy = true
        status = label
        statusError = false
        wifiAction.runScript(script, args, function(code, out, err) {
            root.actionBusy = false
            if (code !== 0) {
                var detail = String(err || "").trim().split("\n").pop()
                if (!detail) {
                    detail = code === 124 ? "NETWORKMANAGER DID NOT ANSWER" : "CONNECTION FAILED"
                }
                root.status = detail
                root.statusError = true
                if (root.authVisible) {
                    root.authError = detail
                }
            } else {
                root.authVisible = false
                root.authError = ""
                root.pskText = ""
                pskInput.text = ""
                root.load(false)
            }
        }, 55)
    }

    function selectNetwork(net) {
        if (actionBusy) {
            return
        }
        if (net.active) {
            runAction("DISCONNECTING · " + net.ssid, disconnectScript, [])
        } else if (net.security === "") {
            authVisible = false
            runAction("CONNECTING · " + net.ssid, connectScript, [net.ssid, ""])
        } else {
            authVisible = true
            authSsid = net.ssid
            authError = ""
            pskText = ""
            pskInput.text = ""
            status = "CONNECT TO " + net.ssid
            statusError = false
            focusTimer.restart()
        }
    }

    function submitAuth() {
        if (actionBusy) {
            return
        }
        if (pskText === "") {
            authError = "ENTER THE NETWORK PASSWORD"
            return
        }
        authError = ""
        runAction("CONNECTING · " + authSsid, connectScript, [authSsid, pskText])
    }

    function closeAuth() {
        authVisible = false
        authError = ""
        pskText = ""
        pskInput.text = ""
        load(false)
        backFocusTimer.restart()
    }

    Command {
        id: wifiProbe
    }
    Command {
        id: radioBusy
    }
    Command {
        id: wifiAction
    }

    Timer {
        id: focusTimer
        interval: 40
        repeat: false
        onTriggered: pskInput.forceActiveFocus()
    }
    Timer {
        id: backFocusTimer
        interval: 40
        repeat: false
        onTriggered: {
            if (root.visible && !root.authVisible) {
                backButton.forceActiveFocus()
            }
        }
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
            source: Paths.fileUrl(Paths.asset("ui/wifi-24.png"))
            sourceSize.width: 20
            sourceSize.height: 20
            fillMode: Image.PreserveAspectFit
            smooth: true
            opacity: root.radioOn ? 1.0 : 0.6
        }

        Text {
            anchors.left: headerIcon.right
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: "WI-FI"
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
            activeFocusOnTab: root.radioOn && root.hasDevice && !root.actionBusy
            opacity: root.radioOn && root.hasDevice && !root.actionBusy ? 1.0 : 0.35

            Rectangle {
                anchors.fill: parent
                color: scanMouse.containsMouse || scanButton.activeFocus
                    ? Qt.rgba(Theme.gold.r, Theme.gold.g, Theme.gold.b, 0.14)
                    : "transparent"
                border.width: scanButton.activeFocus ? 2 : 1
                border.color: scanMouse.containsMouse || scanButton.activeFocus ? Theme.gold : "transparent"
            }

            Keys.onPressed: function(event) {
                if (!root.radioOn || !root.hasDevice || root.actionBusy) {
                    return
                }
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                    root.scan()
                    event.accepted = true
                }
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
                enabled: root.radioOn && root.hasDevice && !root.actionBusy
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton
                onClicked: {
                    scanButton.forceActiveFocus()
                    root.scan()
                }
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
            source: Paths.fileUrl(Paths.asset(root.radioOn ? "ui/wifi-24.png" : "ui/wifi-off-24.png"))
            sourceSize.width: 16
            sourceSize.height: 16
            fillMode: Image.PreserveAspectFit
            smooth: true
        }

        Text {
            anchors.left: powerIcon.right
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: "WI-FI"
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
            checked: root.radioOn
            enabled: root.hasDevice && !root.actionBusy
            onToggled: function(value) {
                root.setPower(value)
            }
        }

        Text {
            anchors.right: powerSwitch.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: root.radioOn ? "ON" : "OFF"
            color: root.radioOn ? Theme.parchment : Theme.steel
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
            visible: !root.radioOn && !root.authVisible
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
                text: "TURN ON WI-FI"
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

        // Inline PSK page for a secured network.
        Item {
            visible: root.authVisible
            anchors.fill: parent

            Text {
                id: authTitle
                anchors.left: parent.left
                anchors.top: parent.top
                text: "PASSWORD · " + root.authSsid
                color: Theme.gold
                font.family: Theme.fontBody
                font.pixelSize: 11
                font.weight: Font.Medium
                font.letterSpacing: 2
                width: parent.width
                elide: Text.ElideRight
            }

            Rectangle {
                id: pskBox
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: authTitle.bottom
                anchors.topMargin: 12
                height: 34
                color: Theme.deep
                border.width: 1
                border.color: pskInput.activeFocus ? Theme.gold : Theme.stone

                Text {
                    anchors.fill: parent
                    anchors.leftMargin: 9
                    anchors.rightMargin: 9
                    visible: pskInput.text.length === 0
                    verticalAlignment: Text.AlignVCenter
                    text: "PASSWORD"
                    color: Theme.steel
                    opacity: 0.7
                    font.family: Theme.fontAccent
                    font.pixelSize: 14
                }

                TextInput {
                    id: pskInput
                    anchors.fill: parent
                    anchors.leftMargin: 9
                    anchors.rightMargin: 9
                    anchors.topMargin: 4
                    anchors.bottomMargin: 4
                    onTextChanged: root.pskText = text
                    echoMode: TextInput.Password
                    selectByMouse: true
                    color: Theme.parchment
                    selectionColor: Theme.gold
                    selectedTextColor: Theme.night
                    font.family: Theme.fontAccent
                    font.pixelSize: 14
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    onAccepted: root.submitAuth()
                }
            }

            Row {
                id: authButtons
                anchors.left: parent.left
                anchors.top: pskBox.bottom
                anchors.topMargin: 12
                spacing: 8

                StoneButton {
                    width: 66
                    height: 24
                    label: "BACK"
                    fontSize: 10
                    letterSpacing: 2
                    onTriggered: root.closeAuth()
                }

                StoneButton {
                    width: 108
                    height: 24
                    label: "CONNECT"
                    fontSize: 10
                    letterSpacing: 2
                    highlighted: true
                    enabled: !root.actionBusy
                    onTriggered: root.submitAuth()
                }
            }

            Text {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: authButtons.bottom
                anchors.topMargin: 12
                text: root.authError
                visible: text !== ""
                wrapMode: Text.Wrap
                color: Theme.ember
                font.family: Theme.fontBody
                font.pixelSize: 10
                font.letterSpacing: 1
            }
        }

        ListView {
            id: wifiList
            visible: !root.authVisible && root.radioOn && root.hasDevice
            anchors.fill: parent
            clip: true
            model: root.networks
            boundsBehavior: Flickable.StopAtBounds

            delegate: Item {
                id: netRow
                required property var modelData
                required property int index

                width: wifiList.width
                height: 48
                activeFocusOnTab: true

                onActiveFocusChanged: {
                    if (activeFocus) {
                        wifiList.positionViewAtIndex(index, ListView.Contain)
                    }
                }

                Keys.onPressed: function(event) {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                        root.selectNetwork(netRow.modelData)
                        event.accepted = true
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    color: netMouse.containsMouse || netRow.activeFocus
                        ? Qt.rgba(Theme.deep.r, Theme.deep.g, Theme.deep.b, 0.9)
                        : "transparent"
                    border.width: netRow.activeFocus ? 2 : 0
                    border.color: Theme.gold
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
                        text: netRow.modelData.ssid
                        elide: Text.ElideRight
                        color: netRow.modelData.active ? Theme.gold : Theme.parchment
                        font.family: Theme.fontAccent
                        font.pixelSize: 15
                    }

                    Text {
                        width: parent.width
                        text: netRow.modelData.signal + "%  ·  "
                            + (netRow.modelData.security !== "" ? netRow.modelData.security : "OPEN")
                            + (netRow.modelData.active ? "  ·  CONNECTED" : "")
                        elide: Text.ElideRight
                        color: netRow.modelData.active ? Theme.gold : Theme.steel
                        font.family: Theme.fontBody
                        font.pixelSize: 10
                        font.letterSpacing: 1.5
                    }
                }

                MouseArea {
                    id: netMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    onClicked: {
                        netRow.forceActiveFocus()
                        root.selectNetwork(netRow.modelData)
                    }
                }
            }
        }

        // Slim square scroll indicator for long network lists.
        Rectangle {
            visible: wifiList.visible && wifiList.contentHeight > wifiList.height + 1
            x: parent.width - 3
            width: 3
            height: Math.max(26, Math.min(parent.height, parent.height * parent.height / Math.max(1, wifiList.contentHeight)))
            y: {
                var span = Math.max(1, wifiList.contentHeight - wifiList.height)
                var travel = Math.max(0, parent.height - height)
                return Math.max(0, Math.min(travel, (wifiList.contentY / span) * travel))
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
