import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../Core"
import "../Components"

// The Book of Fate: one centered carved-stone journal plate. Nothing is
// painted outside the 842x652 frame; the desktop remains visible around it.
Item {
    id: root

    readonly property int panelW: 842
    readonly property int panelH: 652
    readonly property int frameInset: 31
    readonly property int plateW: 780
    readonly property int plateH: 590
    readonly property int sideMargin: 28
    readonly property int contentX: frameInset + sideMargin
    readonly property int contentW: plateW - sideMargin * 2
    readonly property int rowHeight: 33
    readonly property int visibleRows: 7
    readonly property string platePath: Paths.asset("chrome/journal.png")

    readonly property var modeDefs: [
        { key: "drun", label: "RUN" },
        { key: "windows", label: "WINDOWS" },
        { key: "shouts", label: "SHOUTS" },
        { key: "keys", label: "KEYS" },
        { key: "clipboard", label: "CLIP" }
    ]

    readonly property string mode: normalizeMode(ShellState.journalMode)
    readonly property bool isKeysMode: mode === "keys"
    readonly property var currentItem: {
        if (items.length === 0 || selectedIndex < 0 || selectedIndex >= items.length) {
            return null
        }
        return items[selectedIndex]
    }
    readonly property string emptyMessage: {
        if (statusMessage !== "") {
            return statusMessage
        }
        if (loading) {
            return "READING THE FATES..."
        }
        if (query.trim() !== "") {
            return "NO MATCHES FOR \"" + query.trim().toUpperCase() + "\""
        }
        switch (mode) {
        case "drun":
            return "NO APPLICATIONS FOUND"
        case "windows":
            return "NO OPEN WINDOWS"
        case "shouts":
            return "NO SHOUTS FOUND"
        case "keys":
            return "NO BINDINGS FOUND"
        case "clipboard":
            return "CLIPBOARD HISTORY IS EMPTY"
        default:
            return "NOTHING IS WRITTEN HERE"
        }
    }

    property string query: ""
    property var allItems: []
    property var items: []
    property int selectedIndex: 0
    property int resultCount: 0
    property bool loading: false
    property string statusMessage: ""
    property bool updatingInput: false

    function normalizeMode(value) {
        var m = (value === undefined || value === null) ? "" : String(value)
        for (var i = 0; i < modeDefs.length; ++i) {
            if (modeDefs[i].key === m) {
                return m
            }
        }
        return "drun"
    }

    function stateJson() {
        var item = currentItem
        return JSON.stringify({
            open: ShellState.activePanel === "journal",
            mode: mode,
            shellMode: ShellState.journalMode,
            query: query,
            results: resultCount,
            selected: items.length > 0 ? selectedIndex : -1,
            selectedTitle: item ? String(item.title || "") : ""
        })
    }

    function focusInput() {
        if (ShellState.activePanel !== "journal") {
            return
        }
        input.forceActiveFocus()
    }

    function setQuery(value, updateInput) {
        var next = (value === undefined || value === null) ? "" : String(value)
        if (query === next) {
            applyFilter()
            if (updateInput !== false) {
                focusLater.restart()
            }
            return
        }
        query = next
        if (updateInput !== false && input.text !== next) {
            updatingInput = true
            input.text = next
            updatingInput = false
        }
        applyFilter()
        focusLater.restart()
    }

    function beginSession() {
        loading = false
        statusMessage = ""
        query = ""
        updatingInput = true
        if (input.text !== "") {
            input.text = ""
        }
        updatingInput = false
        selectedIndex = 0
        allItems = []
        items = []
        resultCount = 0
        loadMode()
        focusLater.restart()
    }

    function loadMode() {
        loading = false
        statusMessage = ""
        allItems = []
        items = []
        resultCount = 0
        selectedIndex = 0
        if (mode === "drun") {
            loadApplications()
        } else if (mode === "windows") {
            loadWindows()
        } else if (mode === "shouts") {
            loadShouts()
        } else if (mode === "keys") {
            loadKeys()
        } else if (mode === "clipboard") {
            loadClipboard()
        }
    }

    function applyFilter() {
        var q = query.trim().toLowerCase()
        var tokens = q === "" ? [] : q.split(/\s+/)
        var src = allItems || []
        var matches = []
        for (var i = 0; i < src.length; ++i) {
            var item = src[i]
            if (!item) {
                continue
            }
            var haystack = String(item.search || item.title || "").toLowerCase()
            var ok = true
            for (var t = 0; t < tokens.length; ++t) {
                if (haystack.indexOf(tokens[t]) < 0) {
                    ok = false
                    break
                }
            }
            if (ok) {
                matches.push(item)
            }
        }
        items = matches
        resultCount = matches.length
        selectedIndex = matches.length > 0 ? 0 : -1
        ensureSelectionVisible()
    }

    function ensureSelectionVisible() {
        if (items.length > 0 && selectedIndex >= 0 && listView.count > 0) {
            listView.positionViewAtIndex(selectedIndex, ListView.Contain)
        } else if (listView.count > 0) {
            listView.positionViewAtBeginning()
        }
    }

    function moveSelection(delta) {
        var n = items.length
        if (n === 0) {
            return
        }
        var step = Math.round(Number(delta))
        if (!isFinite(step)) {
            return
        }
        var next = ((selectedIndex + step) % n + n) % n
        selectedIndex = next
        ensureSelectionVisible()
    }

    function selectIndex(index) {
        var n = items.length
        if (n === 0) {
            return
        }
        var value = Math.round(Number(index))
        if (!isFinite(value)) {
            return
        }
        selectedIndex = Math.max(0, Math.min(n - 1, value))
        ensureSelectionVisible()
    }

    function cycleMode(delta) {
        var current = 0
        for (var i = 0; i < modeDefs.length; ++i) {
            if (modeDefs[i].key === mode) {
                current = i
                break
            }
        }
        var next = ((current + delta) % modeDefs.length + modeDefs.length) % modeDefs.length
        switchMode(modeDefs[next].key)
    }

    function switchMode(nextMode) {
        var target = normalizeMode(nextMode)
        if (ShellState.journalMode !== target) {
            ShellState.openJournal(target)
        } else if (ShellState.activePanel === "journal") {
            loadMode()
            focusLater.restart()
        }
    }

    function handleSpecialKey(event) {
        var key = event.key
        var mods = event.modifiers
        if (key === Qt.Key_Escape) {
            ShellState.closePanel()
            return true
        }
        if (key === Qt.Key_Tab) {
            cycleMode((mods & Qt.ShiftModifier) ? -1 : 1)
            return true
        }
        if (key === Qt.Key_Backtab) {
            cycleMode(-1)
            return true
        }
        if (key === Qt.Key_Up) {
            moveSelection(-1)
            return true
        }
        if (key === Qt.Key_Down) {
            moveSelection(1)
            return true
        }
        if (key === Qt.Key_PageUp) {
            moveSelection(-visibleRows)
            return true
        }
        if (key === Qt.Key_PageDown) {
            moveSelection(visibleRows)
            return true
        }
        if (key === Qt.Key_Home) {
            selectIndex(0)
            return true
        }
        if (key === Qt.Key_End) {
            selectIndex(items.length - 1)
            return true
        }
        if (key === Qt.Key_Return || key === Qt.Key_Enter) {
            activate()
            return true
        }
        return false
    }

    // ---- icon helpers -------------------------------------------------

    function iconFor(name, fallbackName) {
        var icon = String(name || "").trim()
        if (icon !== "") {
            var path = Quickshell.iconPath(icon)
            if (path && path !== "") {
                return path
            }
        }
        if (fallbackName) {
            var fallback = Quickshell.iconPath(String(fallbackName))
            if (fallback && fallback !== "") {
                return fallback
            }
        }
        return ""
    }

    function fallbackGlyph(title) {
        var text = String(title || "").trim()
        if (text === "") {
            return "◆"
        }
        return text.charAt(0).toUpperCase()
    }

    // ---- drun ---------------------------------------------------------

    function desktopEntryKeywords(entry) {
        var raw = entry ? entry.keywords : null
        if (!raw) {
            return ""
        }
        if (typeof raw === "string") {
            return raw
        }
        var parts = []
        for (var i = 0; i < raw.length; ++i) {
            parts.push(String(raw[i]))
        }
        return parts.join(" ")
    }

    function desktopEntryCommand(entry) {
        var out = []
        var raw = entry ? entry.command : null
        if (raw) {
            if (typeof raw === "string") {
                if (raw.trim() !== "") {
                    out.push(raw)
                }
            } else {
                for (var i = 0; i < raw.length; ++i) {
                    out.push(String(raw[i]))
                }
            }
        }
        if (out.length === 0) {
            var exec = String(entry && entry.execString ? entry.execString : "").trim()
            if (exec !== "") {
                out = ["sh", "-c", exec]
            }
        }
        return out
    }

    function loadApplications() {
        var apps = []
        try {
            var values = DesktopEntries.applications ? DesktopEntries.applications.values : []
            if (values) {
                for (var i = 0; i < values.length; ++i) {
                    var entry = values[i]
                    if (!entry || entry.noDisplay) {
                        continue
                    }
                    var name = String(entry.name || entry.id || "Application")
                    var generic = String(entry.genericName || "")
                    var comment = String(entry.comment || "")
                    var keywords = desktopEntryKeywords(entry)
                    var meta = generic !== "" ? generic : comment
                    apps.push({
                        title: name,
                        meta: meta,
                        search: [name, generic, comment, keywords].join("\n"),
                        icon: iconFor(entry.icon, "application-x-executable"),
                        fallback: fallbackGlyph(name),
                        entry: entry
                    })
                }
            }
        } catch (e) {
            apps = []
        }
        apps.sort(function(a, b) {
            return String(a.title).toLowerCase().localeCompare(String(b.title).toLowerCase())
        })
        loading = false
        statusMessage = ""
        allItems = apps
        applyFilter()
    }

    // ---- windows ------------------------------------------------------

    function loadWindows() {
        loading = true
        statusMessage = "READING THE WINDOWS..."
        if (!windowsProc.run(["hyprctl", "-j", "clients"], function(code, out, err) {
            if (root.mode !== "windows") {
                return
            }
            root.loading = false
            if (code !== 0) {
                root.statusMessage = "NO LIVE HYPRLAND SESSION"
                root.allItems = []
                root.applyFilter()
                return
            }
            var parsed = []
            try {
                var data = JSON.parse(String(out || "[]"))
                if (Array.isArray(data)) {
                    parsed = data
                }
            } catch (e) {
                parsed = []
            }
            var list = []
            for (var i = 0; i < parsed.length; ++i) {
                var client = parsed[i] || {}
                if (client.mapped === false) {
                    continue
                }
                var cls = String(client.class || "")
                var title = String(client.title || "")
                if (title.trim() === "") {
                    title = cls !== "" ? cls : "Untitled window"
                }
                var ws = ""
                if (client.workspace) {
                    var wsName = String(client.workspace.name || client.workspace.id || "")
                    var wsId = Number(client.workspace.id)
                    if (/^[0-9]+$/.test(wsName) && wsId >= 1 && wsId <= 8) {
                        ws = ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII"][Math.round(wsId)]
                    } else {
                        ws = wsName
                    }
                }
                var meta = (cls !== "" ? cls : "WINDOW") + (ws !== "" ? " · WS " + ws : "")
                list.push({
                    title: title,
                    meta: meta,
                    search: [title, cls, ws].join("\n"),
                    icon: "",
                    fallback: "◆",
                    address: String(client.address || "")
                })
            }
            if (list.length === 0) {
                root.statusMessage = "NO OPEN WINDOWS"
            } else {
                root.statusMessage = ""
            }
            root.allItems = list
            root.applyFilter()
        })) {
            // Existing run will call back; nothing else to do.
        }
    }

    // ---- shouts -------------------------------------------------------

    function loadShouts() {
        var fallbackIcon = Paths.asset("ui/power-24.png")
        var list = [
            {
                action: "LOCK",
                title: "LOCK",
                meta: "SEAL THE JOURNAL · QUICKSHELL",
                search: "lock seal journal quickshell",
                icon: iconFor("system-lock-screen", "") || Paths.fileUrl(fallbackIcon),
                fallback: "◆"
            },
            {
                action: "SUSPEND",
                title: "SUSPEND",
                meta: "SLEEP THE MACHINE",
                search: "suspend sleep systemctl",
                icon: iconFor("system-suspend", "") || Paths.fileUrl(fallbackIcon),
                fallback: "◆"
            },
            {
                action: "LOGOUT",
                title: "LOGOUT",
                meta: "LEAVE HYPRLAND",
                search: "logout leave hyprland exit",
                icon: iconFor("system-log-out", "") || Paths.fileUrl(fallbackIcon),
                fallback: "◆"
            },
            {
                action: "REBOOT",
                title: "REBOOT",
                meta: "RESTART THE MACHINE",
                search: "reboot restart systemctl",
                icon: iconFor("system-reboot", "") || Paths.fileUrl(fallbackIcon),
                fallback: "◆"
            }
        ]
        loading = false
        statusMessage = ""
        allItems = list
        applyFilter()
    }

    // ---- keys ---------------------------------------------------------

    function parseKeyLine(line) {
        var trimmed = String(line || "").replace(/\s+$/, "")
        if (trimmed.trim() === "") {
            return null
        }
        var combo = trimmed
        var desc = ""
        var split = trimmed.indexOf("  ")
        if (split > 0) {
            combo = trimmed.slice(0, split).trim()
            desc = trimmed.slice(split + 2).trim()
        }
        return {
            title: combo,
            meta: desc,
            search: trimmed,
            icon: "",
            fallback: "◆"
        }
    }

    function loadKeys() {
        loading = true
        statusMessage = "READING THE KEYS OF FATE..."
        keysProc.run(["bash", Paths.script("keys.sh")], function(code, out, err) {
            if (root.mode !== "keys") {
                return
            }
            root.loading = false
            if (code !== 0 && String(out || "").trim() === "") {
                root.statusMessage = "NO LIVE HYPRLAND SESSION"
                root.allItems = []
                root.applyFilter()
                return
            }
            var lines = String(out || "").split(/\r?\n/)
            var list = []
            for (var i = 0; i < lines.length; ++i) {
                var item = root.parseKeyLine(lines[i])
                if (item) {
                    list.push(item)
                }
            }
            if (list.length === 0) {
                root.statusMessage = "NO BINDINGS FOUND"
            } else {
                root.statusMessage = ""
            }
            root.allItems = list
            root.applyFilter()
        })
    }

    // ---- clipboard ----------------------------------------------------

    function loadClipboard() {
        loading = true
        statusMessage = "READING THE CLIPBOARD..."
        clipListProc.run(["cliphist", "list"], function(code, out, err) {
            if (root.mode !== "clipboard") {
                return
            }
            root.loading = false
            if (code !== 0) {
                root.statusMessage = "CLIPBOARD HISTORY IS UNAVAILABLE"
                root.allItems = []
                root.applyFilter()
                return
            }
            var lines = String(out || "").split(/\r?\n/)
            var list = []
            for (var i = 0; i < lines.length; ++i) {
                var line = String(lines[i] || "")
                if (line.trim() === "") {
                    continue
                }
                var id = ""
                var preview = ""
                var tab = line.indexOf("\t")
                if (tab >= 0) {
                    id = line.slice(0, tab).trim()
                    preview = line.slice(tab + 1)
                } else {
                    var match = line.match(/^(\d+)\s+(.*)$/)
                    if (match) {
                        id = match[1]
                        preview = match[2]
                    }
                }
                if (!/^[0-9]+$/.test(id)) {
                    continue
                }
                preview = preview.replace(/\s+/g, " ").trim()
                if (preview === "") {
                    preview = "(empty entry)"
                }
                list.push({
                    title: preview,
                    meta: "",
                    search: preview,
                    icon: "",
                    fallback: "◆",
                    clipId: id
                })
            }
            if (list.length === 0) {
                root.statusMessage = "CLIPBOARD HISTORY IS EMPTY"
            } else {
                root.statusMessage = ""
            }
            root.allItems = list
            root.applyFilter()
        })
    }

    // ---- activation ---------------------------------------------------

    function activate() {
        var item = currentItem
        if (mode === "keys") {
            ShellState.closePanel()
            return
        }
        if (!item) {
            return
        }
        if (mode === "drun") {
            activateApplication(item)
        } else if (mode === "windows") {
            activateWindow(item)
        } else if (mode === "shouts") {
            activateShout(item)
        } else if (mode === "clipboard") {
            activateClipboard(item)
        }
    }

    function activateApplication(item) {
        var entry = item ? item.entry : null
        if (!entry) {
            return
        }
        if (entry.runInTerminal) {
            var command = desktopEntryCommand(entry)
            if (command.length > 0) {
                Quickshell.execDetached([Paths.script("terminal.sh"), "--"].concat(command))
            } else {
                entry.execute()
            }
        } else {
            entry.execute()
        }
        ShellState.closePanel()
    }

    function activateWindow(item) {
        var address = String(item ? item.address || "" : "")
        if (!/^0x[0-9a-fA-F]+$/.test(address)) {
            statusMessage = "INVALID WINDOW ADDRESS"
            return
        }
        var request = 'hl.dsp.focus({ window = "address:' + address + '" })'
        if (typeof Hyprland !== "undefined" && Hyprland && typeof Hyprland.dispatch === "function") {
            Hyprland.dispatch(request)
        } else {
            Quickshell.execDetached(["hyprctl", "dispatch", request])
        }
        ShellState.closePanel()
    }

    function activateShout(item) {
        var action = String(item ? item.action || "" : "")
        ShellState.closePanel()
        if (action === "LOCK") {
            ShellState.lock()
        } else if (action === "SUSPEND") {
            Quickshell.execDetached(["systemctl", "suspend"])
        } else if (action === "LOGOUT") {
            Quickshell.execDetached(["hyprctl", "dispatch", "exit"])
        } else if (action === "REBOOT") {
            Quickshell.execDetached(["systemctl", "reboot"])
        }
    }

    function activateClipboard(item) {
        var id = String(item ? item.clipId || "" : "")
        if (!/^[0-9]+$/.test(id)) {
            statusMessage = "INVALID CLIPBOARD ENTRY"
            return
        }
        clipActionProc.run(
            ["bash", "-c", 'set -o pipefail; cliphist decode "$1" | wl-copy', "skyrim-clipboard", id],
            function(code, out, err) {
                if (code === 0) {
                    ShellState.closePanel()
                } else {
                    root.loading = false
                    root.statusMessage = "COULD NOT COPY THAT ENTRY"
                }
            }
        )
    }

    // ---- state wiring -------------------------------------------------

    Connections {
        target: ShellState
        function onActivePanelChanged() {
            if (ShellState.activePanel === "journal") {
                root.beginSession()
            } else {
                root.statusMessage = ""
            }
        }
        function onJournalModeChanged() {
            if (ShellState.activePanel === "journal") {
                root.beginSession()
            }
        }
        function onJournalQueryRequested(text) {
            if (ShellState.activePanel === "journal") {
                root.setQuery(text, true)
            }
        }
        function onJournalMoveRequested(delta) {
            if (ShellState.activePanel === "journal") {
                root.moveSelection(delta)
            }
        }
        function onJournalActivateRequested() {
            if (ShellState.activePanel === "journal") {
                root.activate()
            }
        }
    }

    Connections {
        target: DesktopEntries
        function onApplicationsChanged() {
            if (ShellState.activePanel === "journal" && root.mode === "drun") {
                root.loadApplications()
            }
        }
    }

    Timer {
        id: focusLater
        interval: 20
        repeat: false
        onTriggered: root.focusInput()
    }

    // Async process helpers.
    Command {
        id: windowsProc
    }
    Command {
        id: keysProc
    }
    Command {
        id: clipListProc
    }
    Command {
        id: clipActionProc
    }

    Component.onCompleted: {
        if (ShellState.activePanel === "journal") {
            root.beginSession()
        }
    }

    Keys.onPressed: function(event) {
        if (root.handleSpecialKey(event)) {
            event.accepted = true
        }
    }

    Item {
        id: panel
        width: root.panelW
        height: root.panelH
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter

        // Clicks inside the journal never close it; they refocus the input.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: function(mouse) {
                mouse.accepted = true
            }
            onClicked: root.focusInput()
        }

        // The opaque journal plate sits inside the 31px carved-stone frame.
        Item {
            id: interior
            x: root.frameInset
            y: root.frameInset
            width: root.plateW
            height: root.plateH
            clip: true

            Rectangle {
                anchors.fill: parent
                color: Theme.night
            }

            Image {
                id: plateImage
                anchors.fill: parent
                source: Paths.fileUrl(root.platePath)
                fillMode: Image.Stretch
                smooth: true
                asynchronous: false
            }

            // Input bar around y=120, 28px side margins.
            Rectangle {
                id: inputBar
                x: root.sideMargin
                y: 120
                width: root.contentW
                height: 36
                color: Theme.deep
                border.color: Theme.stone
                border.width: 1
                antialiasing: false

                Text {
                    id: promptText
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: "✦"
                    color: Theme.gold
                    font.family: Theme.fontDisplay
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                }

                TextInput {
                    id: input
                    anchors.left: promptText.right
                    anchors.leftMargin: 7
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    height: 22
                    color: Theme.parchment
                    font.family: Theme.fontBody
                    font.pixelSize: 15
                    font.weight: Font.Normal
                    selectByMouse: true
                    selectionColor: Qt.rgba(Theme.gold.r, Theme.gold.g, Theme.gold.b, 0.35)
                    selectedTextColor: Theme.parchment
                    activeFocusOnPress: true
                    clip: true
                    cursorDelegate: Rectangle {
                        width: 1
                        height: 19
                        color: Theme.gold
                    }
                    onTextChanged: {
                        if (!root.updatingInput && input.text !== root.query) {
                            root.setQuery(input.text, false)
                        }
                    }
                    Keys.onPressed: function(event) {
                        if (root.handleSpecialKey(event)) {
                            event.accepted = true
                        }
                    }
                }

                Text {
                    anchors.left: input.left
                    anchors.right: input.right
                    anchors.verticalCenter: input.verticalCenter
                    visible: input.text.length === 0
                    text: "Seek your fate..."
                    color: Theme.steel
                    opacity: 0.55
                    font.family: Theme.fontBody
                    font.pixelSize: 15
                    elide: Text.ElideRight
                }
            }

            Rectangle {
                x: root.sideMargin
                y: 164
                width: root.contentW
                height: root.visibleRows * root.rowHeight
                color: Theme.night
            }

            // Seven visible rows, scrollable with the selection.
            ListView {
                id: listView
                x: root.sideMargin
                y: 164
                width: root.contentW
                height: root.visibleRows * root.rowHeight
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
                    width: listView.width
                    height: root.rowHeight
                    property var rec: modelData
                    property bool rowSelected: index === root.selectedIndex

                    Rectangle {
                        anchors.fill: parent
                        color: row.rowSelected
                            ? Qt.rgba(Theme.slate.r, Theme.slate.g, Theme.slate.b, 0.94)
                            : Theme.night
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

                    Item {
                        id: iconBox
                        visible: !root.isKeysMode
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16
                        height: 16

                        Image {
                            id: iconImg
                            anchors.fill: parent
                            source: row.rec.icon ? String(row.rec.icon) : ""
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            sourceSize: Qt.size(16, 16)
                            asynchronous: false
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: iconImg.status !== Image.Ready
                            text: row.rec.fallback ? String(row.rec.fallback) : "◆"
                            color: row.rowSelected ? Theme.gold : Theme.steel
                            font.family: Theme.fontBody
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }

                    Text {
                        id: titleText
                        visible: !root.isKeysMode
                        x: 38
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - x - ((row.rec.meta && String(row.rec.meta) !== "") ? 292 : 12)
                        text: row.rec.title ? String(row.rec.title) : ""
                        color: row.rowSelected ? Theme.gold : Theme.parchment
                        font.family: Theme.fontBody
                        font.pixelSize: 14
                        font.weight: Font.Normal
                        elide: Text.ElideRight
                    }

                    Text {
                        visible: !root.isKeysMode && row.rec.meta && String(row.rec.meta) !== ""
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: 270
                        horizontalAlignment: Text.AlignRight
                        text: row.rec.meta ? String(row.rec.meta) : ""
                        color: row.rowSelected ? Theme.gold : Theme.steel
                        opacity: row.rowSelected ? 0.82 : 0.9
                        font.family: Theme.fontBody
                        font.pixelSize: 11
                        font.letterSpacing: 0.6
                        elide: Text.ElideRight
                    }

                    Text {
                        visible: root.isKeysMode
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: 240
                        text: row.rec.title ? String(row.rec.title) : ""
                        color: row.rowSelected ? Theme.gold : Theme.parchment
                        font.family: Theme.fontBody
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        font.letterSpacing: 0.8
                        elide: Text.ElideRight
                    }

                    Text {
                        visible: root.isKeysMode
                        x: 264
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - x - 12
                        text: row.rec.meta ? String(row.rec.meta) : ""
                        color: row.rowSelected ? Theme.gold : Theme.steel
                        opacity: row.rowSelected ? 0.85 : 0.95
                        font.family: Theme.fontBody
                        font.pixelSize: 12
                        font.letterSpacing: 0.5
                        elide: Text.ElideRight
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        hoverEnabled: false
                        onClicked: {
                            root.selectedIndex = index
                            root.activate()
                        }
                    }
                }
            }

            Text {
                x: root.sideMargin
                y: 164
                width: root.contentW
                height: root.visibleRows * root.rowHeight
                visible: root.items.length === 0
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: root.emptyMessage
                color: Theme.steel
                font.family: Theme.fontBody
                font.pixelSize: 12
                font.letterSpacing: 1.6
                elide: Text.ElideRight
            }

            // Mode tabs: Oswald 9px uppercase, gold underline for selected.
            Item {
                id: tabBar
                x: root.sideMargin
                y: 404
                width: root.contentW
                height: 36

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: 1
                    color: Theme.stone
                    opacity: 0.5
                }

                Row {
                    anchors.fill: parent
                    anchors.topMargin: 1
                    spacing: 4

                    Repeater {
                        model: root.modeDefs
                        delegate: Item {
                            id: tabButton
                            required property var modelData
                            property var info: modelData
                            property bool selected: info.key === root.mode
                            width: (tabBar.width - 4 * (root.modeDefs.length - 1)) / root.modeDefs.length
                            height: tabBar.height - 1

                            Text {
                                anchors.centerIn: parent
                                anchors.verticalCenterOffset: -2
                                text: tabButton.info.label
                                color: tabButton.selected ? Theme.gold : Theme.steel
                                font.family: Theme.fontBody
                                font.pixelSize: 9
                                font.weight: Font.Medium
                                font.letterSpacing: 1.2
                            }

                            Rectangle {
                                visible: tabButton.selected
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 4
                                width: Math.min(parent.width - 20, 96)
                                height: 2
                                color: Theme.gold
                            }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton
                                onClicked: root.switchMode(tabButton.info.key)
                            }
                        }
                    }
                }
            }
        }

        StoneFrame {
            anchors.fill: parent
        }
    }
}
