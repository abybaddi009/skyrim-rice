import QtQuick
import "../Core"
import "../Components"

Item {
    id: root

    readonly property var adapter: BluetoothService.adapter
    readonly property bool controllerAvailable: adapter !== null
    readonly property bool powered: BluetoothService.ready
    readonly property string powerState: !adapter ? "none" : (powered ? "on" : "off")
    readonly property bool discovering: adapter !== null && adapter.discovering
    readonly property bool actionBusy: BluetoothService.busy
    readonly property bool pairingPrompt: BluetoothService.prompt !== ""
        || BluetoothService.displayCode !== ""

    readonly property string status: {
        if (BluetoothService.error !== "") {
            return BluetoothService.error.toUpperCase()
        }
        if (BluetoothService.prompt !== "") {
            return BluetoothService.prompt.toUpperCase()
        }
        if (BluetoothService.displayCode !== "") {
            return BluetoothService.displayCode.toUpperCase()
        }
        if (BluetoothService.status !== "") {
            return BluetoothService.status.toUpperCase()
        }
        if (powerState === "none") {
            return "NO BLUETOOTH CONTROLLER"
        }
        if (!powered) {
            return "BLUETOOTH IS OFF"
        }
        if (discovering) {
            return "DISCOVERING…"
        }
        if (devices.length === 0) {
            return "NO KNOWN DEVICES · SCAN"
        }
        var connected = 0
        for (var i = 0; i < devices.length; ++i) {
            if (devices[i].connected) {
                connected += 1
            }
        }
        return devices.length + " KNOWN" + (connected > 0 ? (" · " + connected + " CONNECTED") : "")
    }
    readonly property bool statusError: BluetoothService.error !== ""

    readonly property var devices: {
        if (!adapter) {
            return []
        }
        var out = []
        var list = BluetoothService.devices
        for (var i = 0; i < list.length; ++i) {
            var d = list[i]
            if (!d) {
                continue
            }
            var name = d.name || d.deviceName || ""
            var named = name !== "" && !/^([0-9A-F]{2}[-:]){5}[0-9A-F]{2}$/i.test(name)
            if (!BluetoothService.saved(d) && !named) {
                continue
            }
            var battery = ""
            if (d.batteryAvailable) {
                var raw = d.battery
                battery = String(Math.round(raw <= 1 ? raw * 100 : raw))
            }
            out.push({
                mac: d.address,
                name: name !== "" ? name : d.address,
                connected: d.connected,
                paired: d.paired || d.bonded || d.trusted,
                battery: battery,
                pairing: d.pairing || (BluetoothService.busy && BluetoothService.address === d.address),
                raw: d
            })
        }
        return out
    }

    function activate() {
        BluetoothService.clearError()
        backFocusTimer.restart()
    }

    function focusFirst() {
        backFocusTimer.restart()
    }

    function setPower(on) {
        if (root.actionBusy) {
            return
        }
        BluetoothService.clearError()
        BluetoothService.setPower(on)
    }

    function toggleScan() {
        if (!root.powered || BluetoothService.busy) {
            return
        }
        BluetoothService.clearError()
        BluetoothService.setDiscovering(!root.discovering)
    }

    function toggleDevice(dev) {
        if (!dev || !dev.raw || BluetoothService.busy || dev.pairing) {
            return
        }
        BluetoothService.clearError()
        BluetoothService.toggleDevice(dev.raw)
    }

    function replyPin() {
        var value = pinInput.text.trim()
        if (value === "") {
            return
        }
        BluetoothService.reply(value)
        pinInput.text = ""
    }

    Connections {
        target: BluetoothService

        function onPromptChanged() {
            if (BluetoothService.promptInput) {
                pinInput.text = ""
                pinInput.forceActiveFocus()
            }
        }
    }
    Timer {
        id: backFocusTimer
        interval: 40
        repeat: false
        onTriggered: {
            if (root.visible && !BluetoothService.promptInput && BluetoothService.prompt === ""
                && BluetoothService.displayCode === "") {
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
            activeFocusOnTab: root.powered && !root.actionBusy
            opacity: root.powered && !root.actionBusy ? 1.0 : 0.35

            Rectangle {
                anchors.fill: parent
                color: (root.discovering || scanMouse.containsMouse || scanButton.activeFocus)
                    ? Qt.rgba(Theme.gold.r, Theme.gold.g, Theme.gold.b, 0.14)
                    : "transparent"
                border.width: scanButton.activeFocus ? 2 : 1
                border.color: root.discovering || scanMouse.containsMouse || scanButton.activeFocus
                    ? Theme.gold
                    : "transparent"
            }

            Keys.onPressed: function(event) {
                if (!root.powered || root.actionBusy) {
                    return
                }
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                    root.toggleScan()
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
                enabled: root.powered && !root.actionBusy
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton
                onClicked: {
                    scanButton.forceActiveFocus()
                    root.toggleScan()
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
        anchors.bottom: promptBar.top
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
                    if (modelData.pairing) {
                        text += "  ·  PAIRING…"
                    }
                    if (modelData.battery !== "") {
                        text += "  ·  BATTERY " + modelData.battery + "%"
                    }
                    return text
                }

                width: deviceList.width
                height: 48
                activeFocusOnTab: true

                onActiveFocusChanged: {
                    if (activeFocus) {
                        deviceList.positionViewAtIndex(index, ListView.Contain)
                    }
                }

                Keys.onPressed: function(event) {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                        root.toggleDevice(deviceRow.modelData)
                        event.accepted = true
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    color: devMouse.containsMouse || deviceRow.activeFocus
                        ? Qt.rgba(Theme.deep.r, Theme.deep.g, Theme.deep.b, 0.9)
                        : "transparent"
                    border.width: deviceRow.activeFocus ? 2 : 0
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
                    onClicked: {
                        deviceRow.forceActiveFocus()
                        root.toggleDevice(deviceRow.modelData)
                    }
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

    Item {
        id: promptBar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: footer.top
        height: root.pairingPrompt ? 46 : 0
        visible: root.pairingPrompt

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 1
            color: Theme.steelShadow
        }

        Text {
            id: promptText
            anchors.left: parent.left
            anchors.right: promptControls.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            text: BluetoothService.prompt !== ""
                ? BluetoothService.prompt.toUpperCase()
                : ("CODE  " + BluetoothService.displayCode).toUpperCase()
            color: Theme.gold
            font.family: Theme.fontBody
            font.pixelSize: 11
            font.letterSpacing: 1.2
        }

        Item {
            id: promptControls
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: BluetoothService.promptInput ? 156 : 136
            height: 26
            visible: BluetoothService.prompt !== ""

            TextInput {
                id: pinInput
                anchors.left: parent.left
                anchors.right: pinOk.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                height: 24
                visible: BluetoothService.promptInput
                enabled: BluetoothService.promptInput
                readOnly: !BluetoothService.promptInput
                text: ""
                color: Theme.parchment
                selectionColor: Theme.gold
                selectedTextColor: Theme.night
                font.family: Theme.fontBody
                font.pixelSize: 14
                font.letterSpacing: 2
                inputMethodHints: Qt.ImhDigitsOnly | Qt.ImhSensitiveData
                clip: true
                onAccepted: root.replyPin()

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 1
                    color: pinInput.activeFocus ? Theme.gold : Theme.steelShadow
                }
            }

            StoneButton {
                id: pinOk
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 58
                height: 24
                visible: BluetoothService.promptInput
                label: "OK"
                fontSize: 9
                letterSpacing: 1.4
                enabled: BluetoothService.promptInput
                onTriggered: root.replyPin()
            }

            StoneButton {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 64
                height: 24
                visible: BluetoothService.prompt !== "" && !BluetoothService.promptInput
                label: "YES"
                fontSize: 9
                letterSpacing: 1.4
                onTriggered: BluetoothService.reply("yes")
            }

            StoneButton {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 64
                height: 24
                visible: BluetoothService.prompt !== "" && !BluetoothService.promptInput
                label: "NO"
                fontSize: 9
                letterSpacing: 1.4
                onTriggered: BluetoothService.reply("no")
            }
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
