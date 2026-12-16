import QtQuick
import Quickshell
import "../Core"
import "../Components"
import "../Panels"

// The clipboard archive: a Maccy/Klipper-style searchable popup over
// clipboard-store.py. Previews are inline in the list; search, pin/delete/
// copy/paste actions and settings live here.
Item {
    id: root

    width: 620
    height: 560

    readonly property string storeScript: Paths.script("clipboard-store.py")
    readonly property bool active: ShellState.activePanel === "clipboard"
    readonly property int visibleRows: 6
    readonly property int rowHeight: 56

    property var settings: ({
        autoPaste: true,
        maxItems: 100,
        captureImages: true,
        clearKeepsPinned: true,
        wtypeAvailable: false,
        configPath: ""
    })
    property var allItems: []
    property var items: []
    property int selectedIndex: -1
    property int nowSec: Math.floor(Date.now() / 1000)
    property string query: ""
    property string statusMessage: ""
    property bool statusIsError: false
    property bool loading: false
    property bool actionBusy: false
    property bool showSettings: false
    property bool listQueued: false
    property int listQueuedId: -1
    property var pendingSettings: ({})

    readonly property var currentItem: (selectedIndex >= 0 && selectedIndex < items.length)
        ? items[selectedIndex] : null
    readonly property int pinnedCount: {
        var count = 0
        for (var i = 0; i < items.length; ++i) {
            if (items[i].pinned === true) {
                count += 1
            }
        }
        return count
    }
    readonly property string footerNotice: {
        if (statusMessage !== "") {
            return statusMessage
        }
        if (actionBusy) {
            return "WORKING..."
        }
        if (settings.autoPaste === true && settings.wtypeAvailable !== true) {
            return "wtype MISSING · COPIES ONLY"
        }
        if (settings.autoPaste === true) {
            return "AUTO-PASTE ON"
        }
        return "COPY ONLY"
    }
    readonly property bool footerNoticeIsError: statusMessage !== ""
        ? statusIsError
        : (settings.autoPaste === true && settings.wtypeAvailable !== true)

    function stateJson() {
        var item = root.currentItem
        return JSON.stringify({
            open: ShellState.activePanel === "clipboard",
            query: root.query,
            results: root.items.length,
            total: root.allItems.length,
            selected: root.items.length > 0 ? root.selectedIndex : -1,
            selectedId: item ? item.id : -1,
            selectedPreview: item ? String(item.preview || "") : "",
            settings: root.showSettings,
            loading: root.loading,
            actionBusy: root.actionBusy,
            pinned: root.pinnedCount,
            autoPaste: root.settings.autoPaste === true,
            captureImages: root.settings.captureImages === true,
            clearKeepsPinned: root.settings.clearKeepsPinned === true,
            maxItems: root.settings.maxItems,
            wtypeAvailable: root.settings.wtypeAvailable === true,
            status: root.statusMessage
        })
    }

    function cleanError(message, fallback) {
        var text = String(message || "").trim()
        if (text === "") {
            return fallback
        }
        var newline = text.indexOf("\n")
        if (newline >= 0) {
            text = text.slice(0, newline)
        }
        return text.toUpperCase()
    }

    function flashStatus(message, isError) {
        root.statusMessage = String(message || "")
        root.statusIsError = isError === true
        if (root.statusMessage !== "") {
            statusTimer.restart()
        } else {
            statusTimer.stop()
        }
    }

    function applySettings(cfg, preservePending) {
        if (!cfg || typeof cfg !== "object") {
            return
        }
        var keys = [
            "autoPaste", "maxItems", "captureImages",
            "clearKeepsPinned", "wtypeAvailable", "configPath"
        ]
        var next = {}
        for (var i = 0; i < keys.length; ++i) {
            var key = keys[i]
            if (preservePending && root.pendingSettings.hasOwnProperty(key)) {
                next[key] = root.settings[key]
            } else if (cfg[key] !== undefined) {
                next[key] = cfg[key]
            } else {
                next[key] = root.settings[key]
            }
        }
        root.settings = next
    }

    function loadSettings() {
        if (configCmd.running) {
            return
        }
        configCmd.run(["python3", root.storeScript, "config"], function(code, out, err) {
            if (code !== 0) {
                root.flashStatus(root.cleanError(err, "CONFIG READ FAILED"), true)
                return
            }
            try {
                root.applySettings(JSON.parse(out), true)
            } catch (error) {
                root.flashStatus("CONFIG PARSE FAILED", true)
            }
        })
    }

    function loadList(preferredId) {
        var pid = (preferredId === undefined || preferredId === null) ? -1 : Number(preferredId)
        if (listCmd.running) {
            root.listQueued = true
            root.listQueuedId = pid
            return
        }
        root.loading = true
        listCmd.run(["python3", root.storeScript, "list"], function(code, out, err) {
            root.loading = false
            if (code !== 0) {
                root.flashStatus(root.cleanError(err, "HISTORY READ FAILED"), true)
            } else {
                var parsed = []
                try {
                    parsed = JSON.parse(out)
                } catch (error) {
                    root.flashStatus("HISTORY PARSE FAILED", true)
                    parsed = []
                }
                if (!Array.isArray(parsed)) {
                    parsed = []
                }
                root.allItems = parsed
                root.applyFilter(pid)
            }
            if (root.listQueued) {
                var next = root.listQueuedId
                root.listQueued = false
                root.listQueuedId = -1
                root.loadList(next)
            }
        })
    }

    function applyFilter(preferredId) {
        var keepId = (preferredId !== undefined && preferredId !== null && preferredId >= 0)
            ? Number(preferredId)
            : (root.currentItem ? root.currentItem.id : -1)
        var needle = root.query.trim().toLowerCase()
        var tokens = needle.length > 0 ? needle.split(/\s+/) : []
        var filtered = []
        for (var i = 0; i < root.allItems.length; ++i) {
            var item = root.allItems[i]
            var haystack = String(item.search || item.preview || "").toLowerCase()
            var matches = true
            for (var j = 0; j < tokens.length; ++j) {
                if (haystack.indexOf(tokens[j]) === -1) {
                    matches = false
                    break
                }
            }
            if (matches) {
                filtered.push(item)
            }
        }
        root.items = filtered
        if (filtered.length === 0) {
            root.selectedIndex = -1
            return
        }
        var index = 0
        for (var k = 0; k < filtered.length; ++k) {
            if (filtered[k].id === keepId) {
                index = k
                break
            }
        }
        root.selectedIndex = Math.max(0, Math.min(filtered.length - 1, index))
        root.ensureSelectionVisible()
    }

    function setQuery(text) {
        var next = String(text || "")
        if (root.query === next) {
            return
        }
        root.query = next
        root.applyFilter(-1)
    }

    function selectIndex(index) {
        if (root.items.length === 0) {
            return
        }
        var count = root.items.length
        var next = ((index % count) + count) % count
        if (next === root.selectedIndex) {
            return
        }
        root.selectedIndex = next
        root.ensureSelectionVisible()
    }

    function moveSelection(delta) {
        if (root.items.length === 0) {
            return
        }
        if (root.selectedIndex < 0) {
            root.selectIndex(delta > 0 ? 0 : -1)
            return
        }
        root.selectIndex(root.selectedIndex + delta)
    }

    function ensureSelectionVisible() {
        if (root.selectedIndex < 0) {
            return
        }
        resultsList.positionViewAtIndex(root.selectedIndex, ListView.Contain)
    }

    function runCopy(itemId, shouldPaste) {
        if (root.actionBusy || itemId === undefined || itemId === null) {
            return
        }
        root.actionBusy = true
        var canPaste = shouldPaste && root.settings.wtypeAvailable === true
        actionCmd.run(["python3", root.storeScript, "copy", String(itemId)], function(code, out, err) {
            root.actionBusy = false
            if (code !== 0) {
                root.flashStatus(root.cleanError(err, "COPY FAILED"), true)
                return
            }
            ShellState.closePanel()
            if (canPaste) {
                pasteTimer.restart()
            }
        })
    }

    function activateSelected() {
        if (!root.currentItem || root.showSettings) {
            return
        }
        root.runCopy(root.currentItem.id, root.settings.autoPaste === true)
    }

    function pasteSelected() {
        if (!root.currentItem || root.showSettings) {
            return
        }
        root.runCopy(root.currentItem.id, true)
    }

    function copySelected() {
        if (!root.currentItem || root.showSettings) {
            return
        }
        root.runCopy(root.currentItem.id, false)
    }

    function togglePinSelected() {
        if (root.actionBusy || !root.currentItem || root.showSettings) {
            return
        }
        var item = root.currentItem
        var nextPinned = item.pinned === true ? 0 : 1
        root.actionBusy = true
        actionCmd.run(
            ["python3", root.storeScript, "pin", String(item.id), String(nextPinned)],
            function(code, out, err) {
                root.actionBusy = false
                if (code !== 0) {
                    root.flashStatus(root.cleanError(err, "PIN FAILED"), true)
                    return
                }
                root.flashStatus(nextPinned === 1 ? "PINNED" : "UNPINNED", false)
                root.loadList(item.id)
            }
        )
    }

    function deleteSelected() {
        if (root.actionBusy || !root.currentItem || root.showSettings) {
            return
        }
        var item = root.currentItem
        var neighborId = -1
        if (root.items.length > 1) {
            var neighborIndex = root.selectedIndex + 1
            if (neighborIndex >= root.items.length) {
                neighborIndex = root.selectedIndex - 1
            }
            if (neighborIndex >= 0 && neighborIndex < root.items.length) {
                neighborId = root.items[neighborIndex].id
            }
        }
        root.actionBusy = true
        actionCmd.run(["python3", root.storeScript, "delete", String(item.id)], function(code, out, err) {
            root.actionBusy = false
            if (code !== 0) {
                root.flashStatus(root.cleanError(err, "DELETE FAILED"), true)
                return
            }
            root.flashStatus("DELETED", false)
            root.loadList(neighborId)
        })
    }

    function clearHistory() {
        if (root.actionBusy) {
            return
        }
        root.actionBusy = true
        actionCmd.run(["python3", root.storeScript, "clear"], function(code, out, err) {
            root.actionBusy = false
            if (code !== 0) {
                root.flashStatus(root.cleanError(err, "CLEAR FAILED"), true)
                return
            }
            root.flashStatus("HISTORY CLEARED", false)
            root.loadList(-1)
        })
    }

    function queueSetting(key, value) {
        var next = {}
        for (var name in root.settings) {
            next[name] = root.settings[name]
        }
        next[key] = value
        root.settings = next
        root.pendingSettings[key] = value
        root.flushSettings()
    }

    function flushSettings() {
        if (configCmd.running) {
            return
        }
        var key = null
        for (var name in root.pendingSettings) {
            key = name
            break
        }
        if (key === null) {
            return
        }
        var value = root.pendingSettings[key]
        delete root.pendingSettings[key]
        configCmd.run(
            ["python3", root.storeScript, "config", "set", key, String(value)],
            function(code, out, err) {
                if (code !== 0) {
                    root.flashStatus(root.cleanError(err, "SETTING FAILED"), true)
                } else {
                    try {
                        root.applySettings(JSON.parse(out), true)
                    } catch (error) {
                        root.flashStatus("CONFIG PARSE FAILED", true)
                    }
                    if (key === "maxItems") {
                        root.loadList(root.currentItem ? root.currentItem.id : -1)
                    }
                }
                var remaining = false
                for (var name in root.pendingSettings) {
                    remaining = true
                    break
                }
                if (remaining) {
                    root.flushSettings()
                } else if (code !== 0) {
                    root.loadSettings()
                }
            }
        )
    }

    function toggleSettings() {
        root.showSettings = !root.showSettings
        root.flashStatus("", false)
        root.focusInput()
    }

    function focusInput() {
        if (root.active) {
            searchInput.forceActiveFocus()
        }
    }

    function beginSession() {
        root.query = ""
        root.showSettings = false
        root.statusMessage = ""
        root.statusIsError = false
        root.nowSec = Math.floor(Date.now() / 1000)
        root.loadSettings()
        root.loadList(-1)
        focusLater.restart()
    }

    function imageMeta(item) {
        if (!item) {
            return ""
        }
        var parts = ["IMAGE"]
        var mime = String(item.mime || "")
        var slash = mime.indexOf("/")
        if (slash >= 0 && slash + 1 < mime.length) {
            parts.push(mime.slice(slash + 1).toUpperCase())
        }
        if (item.width > 0 && item.height > 0) {
            parts.push(item.width + " x " + item.height)
        }
        if (item.sizeLabel) {
            parts.push(String(item.sizeLabel).toUpperCase())
        }
        return parts.join("  ·  ")
    }

    function formatAge(updatedAt, now) {
        var value = Number(updatedAt || 0)
        var diff = Math.max(0, now - value)
        if (diff < 60) {
            return "NOW"
        }
        if (diff < 3600) {
            return Math.floor(diff / 60) + "M"
        }
        if (diff < 86400) {
            return Math.floor(diff / 3600) + "H"
        }
        if (diff < 86400 * 7) {
            return Math.floor(diff / 86400) + "D"
        }
        var date = new Date(value * 1000)
        return (date.getMonth() + 1) + "/" + date.getDate()
    }

    function countLabel() {
        var total = root.items.length
        var text = total === 0 ? "NO ENTRIES" : (total + (total === 1 ? " ENTRY" : " ENTRIES"))
        if (root.query !== "" && total !== root.allItems.length) {
            text += " OF " + root.allItems.length
        }
        if (root.pinnedCount > 0) {
            text += "  ·  ◆ " + root.pinnedCount + " PINNED"
        }
        return text
    }

    function canAutoPaste() {
        return root.settings.autoPaste === true && root.settings.wtypeAvailable === true
    }

    function hintsText() {
        if (root.showSettings) {
            return "SETTINGS APPLY LIVE · CTRL+S BACK · ESC CLOSE"
        }
        return "UP/DOWN SELECT · ENTER " + (root.canAutoPaste() ? "PASTE" : "COPY")
            + " · SHIFT+ENTER COPY · CTRL+P PIN · CTRL+D DELETE"
    }

    function handleKey(event) {
        var key = event.key
        var mods = event.modifiers
        if (key === Qt.Key_Escape) {
            ShellState.closePanel()
            return true
        }
        if ((mods & Qt.ControlModifier) && key === Qt.Key_S) {
            root.toggleSettings()
            return true
        }
        if (key === Qt.Key_Up) {
            if (!root.showSettings) {
                root.moveSelection(-1)
            }
            return true
        }
        if (key === Qt.Key_Down) {
            if (!root.showSettings) {
                root.moveSelection(1)
            }
            return true
        }
        if (key === Qt.Key_PageUp) {
            if (!root.showSettings) {
                root.moveSelection(-root.visibleRows)
            }
            return true
        }
        if (key === Qt.Key_PageDown) {
            if (!root.showSettings) {
                root.moveSelection(root.visibleRows)
            }
            return true
        }
        if (key === Qt.Key_Home) {
            if (!root.showSettings) {
                root.selectIndex(0)
            }
            return true
        }
        if (key === Qt.Key_End) {
            if (!root.showSettings && root.items.length > 0) {
                root.selectIndex(root.items.length - 1)
            }
            return true
        }
        if (key === Qt.Key_Return || key === Qt.Key_Enter) {
            if (!root.showSettings) {
                if (mods & Qt.ShiftModifier) {
                    root.copySelected()
                } else {
                    root.activateSelected()
                }
            }
            return true
        }
        if ((mods & Qt.ControlModifier) && key === Qt.Key_P) {
            root.togglePinSelected()
            return true
        }
        if ((mods & Qt.ControlModifier) && key === Qt.Key_D) {
            root.deleteSelected()
            return true
        }
        return false
    }

    Component.onCompleted: {
        if (root.active) {
            root.beginSession()
        }
    }

    onQueryChanged: {
        if (searchInput.text !== root.query) {
            searchInput.text = root.query
        }
    }

    Connections {
        target: ShellState
        function onActivePanelChanged() {
            if (ShellState.activePanel === "clipboard") {
                root.beginSession()
            }
        }
    }

    Timer {
        id: focusLater
        interval: 20
        repeat: false
        onTriggered: root.focusInput()
    }

    Timer {
        id: statusTimer
        interval: 2800
        repeat: false
        onTriggered: {
            root.statusMessage = ""
            root.statusIsError = false
        }
    }

    Timer {
        id: pasteTimer
        interval: 110
        repeat: false
        onTriggered: {
            Quickshell.execDetached(["wtype", "-M", "ctrl", "v", "-m", "ctrl"])
        }
    }

    Timer {
        id: clockTimer
        interval: 30000
        repeat: true
        running: root.active
        onTriggered: root.nowSec = Math.floor(Date.now() / 1000)
    }

    Command {
        id: listCmd
    }

    Command {
        id: actionCmd
    }

    Command {
        id: configCmd
    }

    // Only fill the interior inside StoneFrame's inner edge.
    Rectangle {
        anchors.fill: parent
        anchors.margins: 31
        color: Theme.night
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: root.focusInput()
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
            id: header
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 24

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "CLIPBOARD"
                color: Theme.gold
                font.family: Theme.fontDisplay
                font.pixelSize: 15
                font.weight: Font.DemiBold
                font.letterSpacing: 3
            }

            StoneButton {
                id: settingsButton
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                label: root.showSettings ? "BACK" : "SETTINGS"
                fontSize: 9
                letterSpacing: 1.0
                highlighted: root.showSettings
                onTriggered: root.toggleSettings()
            }

            Text {
                anchors.right: settingsButton.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                text: root.countLabel()
                color: Theme.steel
                font.family: Theme.fontBody
                font.pixelSize: 9
                font.weight: Font.DemiBold
                font.letterSpacing: 1.2
            }
        }

        Rectangle {
            id: searchBox
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: header.bottom
            anchors.topMargin: 10
            height: 38
            color: Theme.night
            border.width: 1
            border.color: searchInput.activeFocus ? Theme.gold : Theme.steelShadow

            Text {
                id: searchGlyph
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                text: "✦"
                color: Theme.gold
                font.pixelSize: 13
            }

            Item {
                id: clearSearch
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                width: 48
                height: 24
                visible: root.query.length > 0

                Text {
                    anchors.centerIn: parent
                    text: "CLEAR"
                    color: clearMouse.containsMouse ? Theme.gold : Theme.steel
                    font.family: Theme.fontBody
                    font.pixelSize: 9
                    font.letterSpacing: 1.0
                }

                MouseArea {
                    id: clearMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    onClicked: {
                        root.setQuery("")
                        root.focusInput()
                    }
                }
            }

            TextInput {
                id: searchInput
                anchors.left: searchGlyph.right
                anchors.leftMargin: 10
                anchors.right: clearSearch.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                height: parent.height
                leftPadding: 0
                rightPadding: 0
                topPadding: 0
                bottomPadding: 0
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.parchment
                selectionColor: Theme.gold
                selectedTextColor: Theme.night
                font.family: Theme.fontBody
                font.pixelSize: 13
                font.letterSpacing: 0.6
                clip: true
                selectByMouse: true
                onTextChanged: {
                    if (root.query !== text) {
                        root.setQuery(text)
                    }
                }
                Keys.onPressed: function(event) {
                    if (root.handleKey(event)) {
                        event.accepted = true
                    }
                }
            }

            Text {
                anchors.left: searchInput.left
                anchors.verticalCenter: searchInput.verticalCenter
                visible: searchInput.text.length === 0
                text: "SEARCH THE ARCHIVE..."
                color: Theme.steel
                opacity: 0.75
                font.family: Theme.fontBody
                font.pixelSize: 13
                font.letterSpacing: 0.6
            }
        }

        Item {
            id: body
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: searchBox.bottom
            anchors.bottom: footer.top
            anchors.topMargin: 12
            anchors.bottomMargin: 10

            Rectangle {
                id: listPane
                anchors.fill: parent
                visible: !root.showSettings
                color: "transparent"
                border.width: 1
                border.color: Theme.steelShadow

                ListView {
                    id: resultsList
                    anchors.fill: parent
                    clip: true
                    interactive: false
                    boundsBehavior: Flickable.StopAtBounds
                    spacing: 0
                    model: root.items
                    visible: root.items.length > 0

                    WheelHandler {
                        onWheel: function(event) {
                            if (event.angleDelta.y === 0) {
                                return
                            }
                            root.moveSelection(event.angleDelta.y > 0 ? -1 : 1)
                            event.accepted = true
                        }
                    }

                    delegate: Item {
                        id: row
                        required property var modelData
                        required property int index
                        width: resultsList.width
                        height: root.rowHeight
                        property var rec: modelData
                        property bool rowSelected: index === root.selectedIndex
                        property bool hovered: false
                        property bool isImage: rec.kind === "image"

                        Rectangle {
                            anchors.fill: parent
                            color: row.rowSelected
                                ? Qt.rgba(Theme.slate.r, Theme.slate.g, Theme.slate.b, 0.94)
                                : (row.hovered
                                    ? Qt.rgba(Theme.slate.r, Theme.slate.g, Theme.slate.b, 0.45)
                                    : Theme.night)
                        }

                        Rectangle {
                            visible: row.rowSelected
                            width: 4
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            color: Theme.gold
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 1
                            color: Theme.stone
                            opacity: row.rowSelected ? 0.6 : 0.4
                        }

                        Rectangle {
                            id: rowLead
                            x: 12
                            anchors.verticalCenter: parent.verticalCenter
                            width: row.isImage ? 68 : 36
                            height: row.isImage ? 40 : 24
                            color: row.isImage ? Theme.deep : "transparent"
                            border.width: 1
                            border.color: row.rowSelected ? Theme.gold : Theme.steelShadow
                            clip: true

                            Image {
                                id: rowThumb
                                anchors.fill: parent
                                anchors.margins: 1
                                visible: row.isImage && status === Image.Ready
                                source: row.isImage && row.rec.path
                                    ? Paths.fileUrl(String(row.rec.path))
                                    : ""
                                sourceSize.width: 136
                                sourceSize.height: 80
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                smooth: true
                                cache: true
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: !row.isImage || rowThumb.status !== Image.Ready
                                text: row.isImage ? "IMG" : "TXT"
                                color: row.rowSelected ? Theme.gold : Theme.steel
                                font.family: Theme.fontBody
                                font.pixelSize: 9
                                font.weight: Font.DemiBold
                                font.letterSpacing: 1.0
                            }
                        }

                        Text {
                            x: row.isImage ? 90 : 62
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - x - 96
                            text: row.isImage
                                ? root.imageMeta(row.rec)
                                : (row.rec.preview ? String(row.rec.preview) : "")
                            color: row.rowSelected ? Theme.gold : Theme.parchment
                            font.family: Theme.fontBody
                            font.pixelSize: row.isImage ? 10 : 12
                            font.weight: row.isImage ? Font.DemiBold : Font.Normal
                            font.letterSpacing: row.isImage ? 0.9 : 0.0
                            lineHeight: 1.12
                            wrapMode: row.isImage ? Text.NoWrap : Text.Wrap
                            maximumLineCount: row.isImage ? 1 : 2
                            elide: Text.ElideRight
                        }

                        Text {
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            width: 78
                            horizontalAlignment: Text.AlignRight
                            text: (row.rec.pinned === true ? "◆ " : "")
                                + root.formatAge(row.rec.updatedAt, root.nowSec)
                            color: row.rec.pinned === true ? Theme.gold : Theme.steel
                            font.family: Theme.fontBody
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.0
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton
                            onEntered: row.hovered = true
                            onExited: row.hovered = false
                            onClicked: {
                                root.showSettings = false
                                root.selectIndex(index)
                                root.focusInput()
                            }
                            onDoubleClicked: {
                                root.showSettings = false
                                root.selectIndex(index)
                                root.activateSelected()
                            }
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    width: parent.width - 40
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    visible: root.items.length === 0
                    text: root.loading
                        ? "READING THE ARCHIVE..."
                        : (root.allItems.length === 0 ? "THE ARCHIVE IS EMPTY" : "NO MATCHES FOUND")
                    color: Theme.steel
                    font.family: Theme.fontBody
                    font.pixelSize: 11
                    font.letterSpacing: 1.6
                }
            }

            ClipboardSettings {
                id: settingsPane
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(parent.width, 420)
                height: Math.min(parent.height, 330)
                visible: root.showSettings
                config: root.settings
                hasItems: root.allItems.length > 0
                onSettingChanged: function(key, value) {
                    root.queueSetting(key, value)
                }
                onClearRequested: root.clearHistory()
            }
        }

        Item {
            id: footer
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: root.showSettings ? 22 : 52

            Row {
                id: actionRow
                anchors.left: parent.left
                anchors.top: parent.top
                height: 24
                spacing: 6
                visible: !root.showSettings

                StoneButton {
                    label: "PASTE"
                    fontSize: 9
                    letterSpacing: 1.0
                    highlighted: root.settings.wtypeAvailable === true
                    enabled: root.currentItem !== null && !root.actionBusy
                    onTriggered: root.pasteSelected()
                }

                StoneButton {
                    label: "COPY"
                    fontSize: 9
                    letterSpacing: 1.0
                    enabled: root.currentItem !== null && !root.actionBusy
                    onTriggered: root.copySelected()
                }

                StoneButton {
                    label: root.currentItem !== null && root.currentItem.pinned === true ? "UNPIN" : "PIN"
                    fontSize: 9
                    letterSpacing: 1.0
                    enabled: root.currentItem !== null && !root.actionBusy
                    onTriggered: root.togglePinSelected()
                }

                StoneButton {
                    label: "DELETE"
                    fontSize: 9
                    letterSpacing: 1.0
                    enabled: root.currentItem !== null && !root.actionBusy
                    onTriggered: root.deleteSelected()
                }
            }

            Text {
                anchors.left: parent.left
                anchors.right: footerNotice.left
                anchors.rightMargin: 16
                anchors.bottom: parent.bottom
                text: root.hintsText()
                color: Theme.steel
                font.family: Theme.fontBody
                font.pixelSize: 9
                font.letterSpacing: 0.9
                elide: Text.ElideRight
            }

            Text {
                id: footerNotice
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                width: Math.min(220, implicitWidth)
                horizontalAlignment: Text.AlignRight
                text: root.footerNotice
                color: root.footerNoticeIsError ? Theme.ember : Theme.gold
                font.family: Theme.fontBody
                font.pixelSize: 9
                font.weight: Font.DemiBold
                font.letterSpacing: 1.0
                elide: Text.ElideRight
            }
        }
    }
}
