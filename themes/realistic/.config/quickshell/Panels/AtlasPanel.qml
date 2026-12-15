import QtQuick
import Quickshell
import Quickshell.Io
import "../Core"
import "../Components"

Item {
    id: root

    readonly property var fitModes: ["cover", "contain", "tile"]
    readonly property var compassWords: ({
        "N": "NORTH",
        "NE": "NORTH-EAST",
        "E": "EAST",
        "SE": "SOUTH-EAST",
        "S": "SOUTH",
        "SW": "SOUTH-WEST",
        "W": "WEST",
        "NW": "NORTH-WEST"
    })
    readonly property var romanNums: ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]
    readonly property var compassAngles: ({
        "N": 0, "NE": 45, "E": 90, "SE": 135,
        "S": 180, "SW": 225, "W": 270, "NW": 315
    })

    property var catalog: []
    property int selectedIndex: 0
    property int fitIndex: 0
    property string statusMessage: ""
    property bool statusIsError: false
    property bool busy: false
    property bool browsePending: false
    property int previewRevision: 0
    property var previewRequested: ({})
    property var previewDone: ({})
    property bool frontIsA: true
    property string lastScene: ""
    property string pendingCustomDest: ""
    property int pendingCustomWorkspace: 0

    readonly property int panelW: 1640
    readonly property int panelH: 900
    readonly property int frameInset: 31
    readonly property string previewDir: Paths.cacheRoot + "/wallpicker"

    readonly property var selectedHold: {
        if (catalog.length === 0) {
            return null
        }
        var i = Math.max(0, Math.min(catalog.length - 1, selectedIndex))
        return catalog[i] || null
    }

    readonly property string selectedScene: selectedHold ? String(selectedHold.scene || "") : ""
    readonly property string selectedDirection: {
        if (!selectedHold) {
            return "UNBOUND"
        }
        return String(compassWords[String(selectedHold.compass || "")] || "UNBOUND")
    }

    readonly property string metaLine: {
        var hold = selectedHold
        if (!hold) {
            return ""
        }
        var meta = "WORKSPACE " + romanFor(hold.id)
        var dir = String(compassWords[String(hold.compass || "")] || "")
        if (dir !== "") {
            meta += " · " + dir
        }
        if (hold.scene) {
            meta += " · " + String(hold.scene).toUpperCase()
        }
        meta += " · 2560×1440"
        meta += " · " + String(fitModes[fitIndex] || "cover").toUpperCase()
        return meta
    }

    readonly property string customOverridePath: {
        var ws = String(Holds.activeWorkspace)
        var value = Holds.overrides ? Holds.overrides[ws] : ""
        return typeof value === "string" ? value : ""
    }

    readonly property bool heroLoading: (frontIsA ? heroA.status : heroB.status) !== Image.Ready

    readonly property string previewScript: [
        'scene="$1"; asset="$2"; hypr="$3"; dir="$4"',
        'src="$asset"',
        'if [ ! -f "$src" ]; then src="$hypr"; fi',
        'if [ ! -f "$src" ]; then exit 3; fi',
        'mkdir -p "$dir" || exit 1',
        'hero="$dir/$scene.hero.jpg"',
        'bg="$dir/$scene.bg.jpg"',
        'thumb="$dir/$scene.thumb.jpg"',
        'f_hero="scale=1600:900:force_original_aspect_ratio=increase,crop=1600:900"',
        'f_bg="scale=960:540:force_original_aspect_ratio=increase,crop=960:540,gblur=sigma=22"',
        'f_thumb="scale=320:180:force_original_aspect_ratio=increase,crop=320:180"',
        'if [ ! -f "$hero" ] || [ "$src" -nt "$hero" ]; then',
        '  ffmpeg -hide_banner -loglevel error -y -i "$src" -vf "$f_hero" -frames:v 1 -q:v 2 "$hero" >/dev/null 2>&1 || true',
        'fi',
        'if [ ! -f "$bg" ] || [ "$src" -nt "$bg" ]; then',
        '  ffmpeg -hide_banner -loglevel error -y -i "$src" -vf "$f_bg" -frames:v 1 -q:v 2 "$bg" >/dev/null 2>&1 || { [ -f "$hero" ] && cp -f "$hero" "$bg"; }',
        'fi',
        'if [ ! -f "$thumb" ] || [ "$src" -nt "$thumb" ]; then',
        '  ffmpeg -hide_banner -loglevel error -y -i "$src" -vf "$f_thumb" -frames:v 1 -q:v 2 "$thumb" >/dev/null 2>&1 || true',
        'fi',
        'if [ -f "$hero" ] && [ -f "$bg" ] && [ -f "$thumb" ]; then exit 0; else exit 4; fi'
    ].join("\n")

    readonly property string copyScript: [
        'dir="$1"; ws="$2"; src="$3"; dest="$4"',
        'mkdir -p "$dir" || exit 1',
        'if [ "$src" != "$dest" ]; then cp -f -- "$src" "$dest" || exit 1; fi',
        'for old in "$dir"/workspace-"$ws"-*; do',
        '  [ -e "$old" ] || continue',
        '  [ "$old" = "$dest" ] && continue',
        '  rm -f -- "$old"',
        'done',
        'exit 0'
    ].join("\n")

    function romanFor(value) {
        var n = Number(value)
        if (!isFinite(n) || n < 1) {
            return "-"
        }
        if (n < romanNums.length) {
            return romanNums[n]
        }
        return String(n)
    }

    function baseName(path) {
        var value = String(path || "")
        var slash = value.lastIndexOf("/")
        return slash >= 0 ? value.slice(slash + 1) : value
    }

    function css(color, alpha) {
        var a = alpha === undefined ? 1 : alpha
        return "rgba(" + Math.round(color.r * 255) + "," + Math.round(color.g * 255) + "," + Math.round(color.b * 255) + "," + a + ")"
    }

    function heroUrl(scene) {
        return Paths.fileUrl(previewDir + "/" + scene + ".hero.jpg")
    }

    function bgUrl(scene) {
        return Paths.fileUrl(previewDir + "/" + scene + ".bg.jpg")
    }

    function thumbUrl(scene) {
        return Paths.fileUrl(previewDir + "/" + scene + ".thumb.jpg")
    }

    function assetUrl(scene) {
        return Paths.fileUrl(Paths.asset("wallpapers/" + scene + ".png"))
    }

    function hyprUrl(scene) {
        return Paths.fileUrl(Paths.configHome + "/hypr/wallpapers/" + scene + ".png")
    }

    function sceneSourcePath(scene) {
        return Paths.asset("wallpapers/" + scene + ".png")
    }

    function syncCatalog() {
        var src = Holds.holds || []
        var list = []
        for (var i = 0; i < src.length; ++i) {
            var item = src[i] || {}
            list.push({
                id: item.id,
                hold: String(item.hold || ""),
                scene: String(item.scene || ""),
                compass: String(item.compass || ""),
                motto: String(item.motto || "")
            })
        }
        catalog = list
        if (selectedIndex >= catalog.length) {
            selectedIndex = Math.max(0, catalog.length - 1)
        }
    }

    function syncSelection() {
        var active = Holds.holdById(Holds.activeWorkspace)
        var index = 0
        if (active) {
            for (var i = 0; i < catalog.length; ++i) {
                if (String(catalog[i].scene) === String(active.scene)) {
                    index = i
                    break
                }
            }
        }
        selectedIndex = index
    }

    function onOpened() {
        if (catalog.length === 0) {
            syncCatalog()
        }
        if (catalog.length === 0) {
            return
        }
        syncSelection()
        fitIndex = 0
        statusMessage = ""
        statusIsError = false
        busy = false
        browsePending = false
        lastScene = ""
        syncScene(true)
        ensurePreviews()
    }

    function selectIndex(index) {
        if (catalog.length === 0) {
            return
        }
        var value = Number(index)
        if (!isFinite(value)) {
            return
        }
        var next = Math.max(0, Math.min(catalog.length - 1, Math.round(value)))
        if (next === selectedIndex) {
            return
        }
        selectedIndex = next
        statusMessage = ""
        statusIsError = false
        syncScene(false)
    }

    function syncScene(force) {
        if (!selectedHold) {
            return
        }
        var scene = String(selectedHold.scene || "")
        if (scene === "") {
            return
        }
        if (!force && scene === lastScene) {
            return
        }
        lastScene = scene
        showHero(scene, force)
        refreshBackground(scene)
    }

    function showHero(scene, force) {
        var asset = assetUrl(scene)
        var hypr = hyprUrl(scene)
        var target = previewDone[scene] ? heroUrl(scene) : asset
        var next = frontIsA ? heroB : heroA
        var current = frontIsA ? heroA : heroB
        next.fallbackUrl = asset
        next.fallbackUrl2 = hypr
        if (force || String(next.source) !== target) {
            next.source = ""
            next.source = target
        }
        next.opacity = 1.0
        current.opacity = 0.0
        frontIsA = !frontIsA
    }

    function refreshBackground(scene) {
        bgImage.fallbackUrl = assetUrl(scene)
        bgImage.fallbackUrl2 = hyprUrl(scene)
        var target = previewDone[scene] ? bgUrl(scene) : assetUrl(scene)
        bgImage.source = ""
        bgImage.source = target
    }

    function showError(message) {
        statusMessage = String(message || "SOMETHING WENT WRONG").toUpperCase()
        statusIsError = true
    }

    function cycleFit() {
        fitIndex = (fitIndex + 1) % fitModes.length
    }

    function ensurePreviews() {
        if (catalog.length === 0) {
            return
        }
        var order = []
        if (selectedScene !== "") {
            order.push(selectedScene)
        }
        for (var i = 0; i < catalog.length; ++i) {
            var sc = String(catalog[i].scene || "")
            if (sc !== "" && sc !== selectedScene) {
                order.push(sc)
            }
        }
        for (var j = 0; j < order.length; ++j) {
            var scene = order[j]
            if (previewRequested[scene]) {
                continue
            }
            previewRequested[scene] = true
            var cmd = [
                "bash", "-c", previewScript, "skyrim", scene,
                Paths.asset("wallpapers/" + scene + ".png"),
                Paths.configHome + "/hypr/wallpapers/" + scene + ".png",
                previewDir
            ]
            var job = previewJobFactory.createObject(root, { "sceneName": scene })
            if (!job) {
                continue
            }
            job.command = cmd
            job.running = true
        }
    }

    function previewJobDone(scene, ok) {
        previewDone[scene] = ok
        previewRevision += 1
        if (ok && selectedHold && String(selectedHold.scene) === String(scene)) {
            syncScene(true)
        }
    }

    function applySelected() {
        if (busy || catalog.length === 0 || !selectedHold) {
            return
        }
        var workspace = Holds.activeWorkspace
        if (!isFinite(workspace) || workspace < 1) {
            showError("NO ACTIVE WORKSPACE")
            return
        }
        if (!Holds.holdById(workspace)) {
            showError("NO HOLD FOR THIS WORKSPACE")
            return
        }
        var hold = selectedHold
        busy = true
        statusMessage = "SETTING THE SCENE"
        statusIsError = false
        Holds.applyWallpaperAsync(sceneSourcePath(hold.scene), fitModes[fitIndex], function(ok, message) {
            if (!ok) {
                busy = false
                showError(message || "HYPRPAPER DID NOT ANSWER")
                return
            }
            Holds.assignHoldToWorkspace(workspace, hold)
            busy = false
            statusMessage = ""
            statusIsError = false
            ShellState.closePanel()
        })
    }

    function browse() {
        if (busy || browsePending) {
            return
        }
        browsePending = true
        picturesProbe.command = ["test", "-d", Paths.home + "/Pictures"]
        picturesProbe.running = true
    }

    function launchZenity(startDir) {
        zenityProc.command = [
            "zenity", "--file-selection",
            "--title=Choose a wallpaper",
            "--file-filter=Wallpaper images | *.png *.jpg *.jpeg *.webp",
            "--filename=" + startDir + "/"
        ]
        zenityProc.running = true
    }

    function applyCustom(sourcePath) {
        var path = String(sourcePath || "").trim()
        if (path === "") {
            return
        }
        var workspace = Holds.activeWorkspace
        if (!isFinite(workspace) || workspace < 1 || !Holds.holdById(workspace)) {
            showError("CUSTOM WALLPAPERS BIND TO A HOLD WORKSPACE")
            return
        }
        var name = baseName(path)
        var dot = name.lastIndexOf(".")
        var ext = dot >= 0 ? name.slice(dot + 1).toLowerCase() : ""
        if (["png", "jpg", "jpeg", "webp"].indexOf(ext) < 0) {
            showError("USE A PNG, JPEG OR WEBP IMAGE")
            return
        }
        var stem = dot > 0 ? name.slice(0, dot) : name
        var safeStem = stem.replace(/[^A-Za-z0-9_-]/g, "-").slice(0, 48).replace(/^-+|-+$/g, "")
        if (safeStem === "") {
            safeStem = "wallpaper"
        }
        var customDir = Paths.storeRoot + "/wallpapers/custom"
        var destination = customDir + "/workspace-" + workspace + "-" + safeStem + "." + ext
        pendingCustomDest = destination
        pendingCustomWorkspace = workspace
        busy = true
        statusMessage = "STORING THE CUSTOM SCENE"
        statusIsError = false
        copyProc.command = [
            "bash", "-c", copyScript, "skyrim",
            customDir, String(workspace), path, destination
        ]
        copyProc.running = true
    }

    function handleKey(event) {
        var key = event.key
        var text = String(event.text || "").toLowerCase()
        if (key === Qt.Key_Escape) {
            ShellState.closePanel()
            return true
        }
        if (key === Qt.Key_Return || key === Qt.Key_Enter || key === Qt.Key_Space) {
            applySelected()
            return true
        }
        if (key === Qt.Key_Up || key === Qt.Key_Left || text === "k" || text === "p") {
            selectIndex(selectedIndex - 1)
            return true
        }
        if (key === Qt.Key_Down || key === Qt.Key_Right || text === "j" || text === "n") {
            selectIndex(selectedIndex + 1)
            return true
        }
        if (key === Qt.Key_Home) {
            selectIndex(0)
            return true
        }
        if (key === Qt.Key_End) {
            selectIndex(catalog.length - 1)
            return true
        }
        if (key >= Qt.Key_1 && key <= Qt.Key_8) {
            selectIndex(key - Qt.Key_1)
            return true
        }
        if (text === "f") {
            cycleFit()
            return true
        }
        if (text === "b") {
            browse()
            return true
        }
        return false
    }

    Component.onCompleted: {
        syncCatalog()
        if (ShellState.activePanel === "atlas") {
            onOpened()
        }
    }

    Connections {
        target: ShellState
        function onActivePanelChanged() {
            if (ShellState.activePanel === "atlas") {
                root.onOpened()
            }
        }
        function onAtlasSelectRequested(index) {
            if (ShellState.activePanel === "atlas") {
                root.selectIndex(index)
            }
        }
        function onAtlasCycleFitRequested() {
            if (ShellState.activePanel === "atlas") {
                root.cycleFit()
            }
        }
        function onAtlasApplyRequested() {
            if (ShellState.activePanel === "atlas") {
                root.applySelected()
            }
        }
        function onAtlasBrowseRequested() {
            if (ShellState.activePanel === "atlas") {
                root.browse()
            }
        }
    }

    Connections {
        target: Holds
        function onHoldsChanged() {
            if (root.catalog.length === 0 && Holds.holds.length > 0) {
                root.syncCatalog()
                if (ShellState.activePanel === "atlas") {
                    root.onOpened()
                }
            }
        }
    }

    Component {
        id: previewJobFactory
        Process {
            id: previewJob
            property string sceneName: ""
            stdout: StdioCollector {
                waitForEnd: true
            }
            stderr: StdioCollector {
                waitForEnd: true
            }
            onExited: function(exitCode, exitStatus) {
                var name = previewJob.sceneName
                var ok = exitCode === 0
                previewJob.destroy()
                root.previewJobDone(name, ok)
            }
        }
    }

    Process {
        id: picturesProbe
        command: ["test", "-d", Paths.home + "/Pictures"]
        stdout: StdioCollector {
            waitForEnd: true
        }
        stderr: StdioCollector {
            waitForEnd: true
        }
        onExited: function(exitCode, exitStatus) {
            if (!root.browsePending) {
                return
            }
            root.launchZenity(exitCode === 0 ? Paths.home + "/Pictures" : Paths.home)
        }
    }

    Process {
        id: zenityProc
        stdout: StdioCollector {
            id: zenityOut
            waitForEnd: true
        }
        stderr: StdioCollector {
            waitForEnd: true
        }
        onExited: function(exitCode, exitStatus) {
            root.browsePending = false
            if (exitCode === 0) {
                var chosen = String(zenityOut.text || "").trim()
                if (chosen !== "") {
                    root.applyCustom(chosen)
                }
            }
        }
    }

    Process {
        id: copyProc
        stdout: StdioCollector {
            waitForEnd: true
        }
        stderr: StdioCollector {
            waitForEnd: true
        }
        onExited: function(exitCode, exitStatus) {
            if (exitCode !== 0) {
                root.busy = false
                root.showError("COULD NOT STORE THAT WALLPAPER")
                return
            }
            var dest = root.pendingCustomDest
            var workspace = root.pendingCustomWorkspace
            Holds.applyWallpaperAsync(dest, root.fitModes[root.fitIndex], function(ok, message) {
                if (!ok) {
                    root.busy = false
                    root.showError(message || "COULD NOT APPLY THAT WALLPAPER")
                    return
                }
                Holds.setOverride(workspace, dest, function(recorded) {
                    root.busy = false
                    if (!recorded) {
                        root.showError("COULD NOT RECORD THE CUSTOM WALLPAPER")
                        return
                    }
                    root.statusMessage = ""
                    root.statusIsError = false
                    ShellState.closePanel()
                })
            })
        }
    }

    Item {
        id: panel
        width: root.panelW
        height: root.panelH
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onClicked: {}
        }

        // The dimmed/blurred current scene is clipped to the frame interior.
        // Nothing is painted outside the carved stone silhouette.
        Item {
            anchors.fill: parent
            anchors.margins: root.frameInset
            clip: true

            Rectangle {
                anchors.fill: parent
                color: Theme.night
            }

            Image {
                id: bgImage
                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                smooth: true
                opacity: 0.72
                property string fallbackUrl: ""
                property string fallbackUrl2: ""
                onStatusChanged: {
                    if (status !== Image.Error) {
                        return
                    }
                    if (fallbackUrl !== "" && String(source) !== fallbackUrl) {
                        source = fallbackUrl
                        return
                    }
                    if (fallbackUrl2 !== "" && String(source) !== fallbackUrl2) {
                        source = fallbackUrl2
                    }
                }
            }

            Rectangle {
                anchors.fill: parent
                color: Theme.night
                opacity: 0.28
            }
        }

        StoneFrame {
            anchors.fill: parent
        }

        Item {
            id: content
            anchors.fill: parent
            anchors.leftMargin: root.frameInset + 36
            anchors.rightMargin: root.frameInset + 36
            anchors.topMargin: root.frameInset + 12
            anchors.bottomMargin: root.frameInset + 12

            Item {
                id: header
                y: 0
                width: parent.width
                height: 68

                Column {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Text {
                        text: "THE ATLAS OF HOLDS"
                        color: Theme.gold
                        font.family: Theme.fontDisplay
                        font.pixelSize: 30
                        font.weight: Font.DemiBold
                        font.letterSpacing: 5.5
                    }

                    Text {
                        text: "EIGHT HOLDINGS · SET THE HOLD"
                        color: Theme.steel
                        font.family: Theme.fontBody
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        font.letterSpacing: 2.4
                    }
                }

                Item {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    width: 110
                    height: parent.height

                    Canvas {
                        id: compass
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: parent.top
                        width: 56
                        height: 56
                        property string direction: root.selectedHold ? String(root.selectedHold.compass || "") : ""
                        onDirectionChanged: requestPaint()
                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            var cx = width / 2
                            var cy = height / 2
                            var r = Math.min(width, height) / 2 - 2
                            ctx.lineWidth = 1
                            ctx.strokeStyle = root.css(Theme.steelShadow, 1)
                            ctx.beginPath()
                            ctx.arc(cx, cy, r, 0, Math.PI * 2)
                            ctx.stroke()
                            ctx.strokeStyle = root.css(Theme.steel, 0.55)
                            ctx.beginPath()
                            for (var i = 0; i < 8; ++i) {
                                var angle = i * Math.PI / 4
                                var inner = (i % 2 === 0) ? r - 5 : r - 3
                                ctx.moveTo(cx + Math.sin(angle) * r, cy - Math.cos(angle) * r)
                                ctx.lineTo(cx + Math.sin(angle) * inner, cy - Math.cos(angle) * inner)
                            }
                            ctx.stroke()
                            ctx.fillStyle = root.css(Theme.steel, 0.9)
                            ctx.font = '8px "Oswald"'
                            ctx.textAlign = "center"
                            ctx.textBaseline = "middle"
                            ctx.fillText("N", cx, cy - r + 10)
                            ctx.fillText("E", cx + r - 9, cy)
                            ctx.fillText("S", cx, cy + r - 10)
                            ctx.fillText("W", cx - r + 9, cy)
                            var dir = compass.direction
                            if (dir !== "" && root.compassAngles[dir] !== undefined) {
                                var rad = root.compassAngles[dir] * Math.PI / 180
                                var dx = Math.sin(rad)
                                var dy = -Math.cos(rad)
                                var tipX = cx + dx * (r - 8)
                                var tipY = cy + dy * (r - 8)
                                var tailX = cx - dx * 7
                                var tailY = cy - dy * 7
                                ctx.strokeStyle = root.css(Theme.gold, 1)
                                ctx.lineWidth = 2
                                ctx.beginPath()
                                ctx.moveTo(tailX, tailY)
                                ctx.lineTo(tipX, tipY)
                                ctx.stroke()
                                var hx = -dy
                                var hy = dx
                                ctx.lineWidth = 1.5
                                ctx.beginPath()
                                ctx.moveTo(tipX - dx * 6 + hx * 3, tipY - dy * 6 + hy * 3)
                                ctx.lineTo(tipX, tipY)
                                ctx.lineTo(tipX - dx * 6 - hx * 3, tipY - dy * 6 - hy * 3)
                                ctx.stroke()
                                ctx.fillStyle = root.css(Theme.gold, 1)
                                ctx.beginPath()
                                ctx.arc(cx, cy, 2, 0, Math.PI * 2)
                                ctx.fill()
                            }
                        }
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        text: root.selectedDirection
                        color: Theme.parchment
                        font.family: Theme.fontBody
                        font.pixelSize: 8
                        font.weight: Font.DemiBold
                        font.letterSpacing: 2
                    }
                }
            }

            Rectangle {
                id: headerRule
                y: header.y + header.height
                width: parent.width
                height: 1
                color: Theme.steelShadow
            }

            Item {
                id: body
                y: headerRule.y + 12
                width: parent.width
                height: footer.y - y - 10

                Column {
                    id: rail
                    anchors.left: parent.left
                    anchors.top: parent.top
                    width: 450
                    spacing: 4

                    Text {
                        text: "THE EIGHT HOLDS"
                        color: Theme.steel
                        font.family: Theme.fontBody
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        font.letterSpacing: 2.2
                    }

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: Theme.steelShadow
                    }

                    Item {
                        width: 1
                        height: 2
                    }

                    Repeater {
                        model: root.catalog

                        Rectangle {
                            id: row
                            readonly property var holdData: modelData
                            readonly property bool selected: index === root.selectedIndex

                            width: rail.width
                            height: 56
                            radius: 0
                            color: selected
                                ? Qt.rgba(Theme.gold.r, Theme.gold.g, Theme.gold.b, 0.11)
                                : (rowMouse.containsMouse
                                    ? Qt.rgba(Theme.gold.r, Theme.gold.g, Theme.gold.b, 0.05)
                                    : "transparent")

                            Rectangle {
                                visible: row.selected
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: 2
                                color: Theme.gold
                            }

                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                width: 26
                                horizontalAlignment: Text.AlignRight
                                text: root.romanNums[index + 1] || String(index + 1)
                                color: row.selected ? Theme.gold : Theme.steel
                                font.family: Theme.fontBody
                                font.pixelSize: 10
                                font.weight: Font.Medium
                                font.letterSpacing: 1
                            }

                            Item {
                                id: thumbBox
                                anchors.left: parent.left
                                anchors.leftMargin: 44
                                anchors.verticalCenter: parent.verticalCenter
                                width: 88
                                height: 50

                                Rectangle {
                                    anchors.fill: parent
                                    color: Theme.night
                                }

                                Image {
                                    id: thumbImage
                                    anchors.fill: parent
                                    anchors.margins: 1
                                    sourceSize.width: 176
                                    sourceSize.height: 100
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    smooth: true
                                    source: {
                                        var rev = root.previewRevision
                                        if (!root.visible) {
                                            return ""
                                        }
                                        return root.previewDone[row.holdData.scene]
                                            ? root.thumbUrl(row.holdData.scene)
                                            : root.assetUrl(row.holdData.scene)
                                    }
                                    property string fallbackUrl: root.hyprUrl(row.holdData.scene)
                                    onStatusChanged: {
                                        if (status === Image.Error && fallbackUrl !== ""
                                            && String(source) !== fallbackUrl) {
                                            source = fallbackUrl
                                        }
                                    }
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    color: "transparent"
                                    border.width: 1
                                    border.color: Qt.rgba(Theme.steelShadow.r, Theme.steelShadow.g, Theme.steelShadow.b, 0.9)
                                }
                            }

                            Column {
                                anchors.left: thumbBox.right
                                anchors.leftMargin: 12
                                anchors.right: parent.right
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 1

                                Text {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: row.holdData.hold
                                    color: row.selected ? Theme.gold : Theme.parchment
                                    font.family: Theme.fontDisplay
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                    font.letterSpacing: 1.8
                                }

                                Text {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: (String(row.holdData.scene || "").toUpperCase() + " · "
                                        + String(root.compassWords[String(row.holdData.compass || "")] || "UNBOUND"))
                                    color: Theme.steel
                                    font.family: Theme.fontBody
                                    font.pixelSize: 8
                                    font.weight: Font.Medium
                                    font.letterSpacing: 1.4
                                }
                            }

                            MouseArea {
                                id: rowMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.selectIndex(index)
                            }
                        }
                    }
                }

                Item {
                    id: heroCol
                    x: rail.width + 32
                    width: parent.width - x
                    height: parent.height

                    Item {
                        id: heroBox
                        width: parent.width
                        height: 576

                        Rectangle {
                            anchors.fill: parent
                            color: Theme.night
                        }

                        Item {
                            anchors.fill: parent
                            anchors.margins: 1
                            clip: true

                            Image {
                                id: heroA
                                anchors.fill: parent
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                smooth: true
                                opacity: 0
                                property string fallbackUrl: ""
                                property string fallbackUrl2: ""
                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: 240
                                        easing.type: Theme.motionEase
                                    }
                                }
                                onStatusChanged: {
                                    if (status !== Image.Error) {
                                        return
                                    }
                                    if (fallbackUrl !== "" && String(source) !== fallbackUrl) {
                                        source = fallbackUrl
                                        return
                                    }
                                    if (fallbackUrl2 !== "" && String(source) !== fallbackUrl2) {
                                        source = fallbackUrl2
                                    }
                                }
                            }

                            Image {
                                id: heroB
                                anchors.fill: parent
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                smooth: true
                                opacity: 0
                                property string fallbackUrl: ""
                                property string fallbackUrl2: ""
                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: 240
                                        easing.type: Theme.motionEase
                                    }
                                }
                                onStatusChanged: {
                                    if (status !== Image.Error) {
                                        return
                                    }
                                    if (fallbackUrl !== "" && String(source) !== fallbackUrl) {
                                        source = fallbackUrl
                                        return
                                    }
                                    if (fallbackUrl2 !== "" && String(source) !== fallbackUrl2) {
                                        source = fallbackUrl2
                                    }
                                }
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: root.heroLoading
                                text: "CONSULTING THE SCROLLS"
                                color: Theme.gold
                                font.family: Theme.fontBody
                                font.pixelSize: 10
                                font.weight: Font.Medium
                                font.letterSpacing: 2.4
                            }
                        }

                        Rectangle {
                            anchors.fill: parent
                            color: "transparent"
                            border.width: 1
                            border.color: Qt.rgba(Theme.steel.r, Theme.steel.g, Theme.steel.b, 0.55)
                        }
                    }

                    Rectangle {
                        id: metaRule
                        y: heroBox.y + heroBox.height + 6
                        width: parent.width
                        height: 1
                        color: Theme.steelShadow
                    }

                    Text {
                        id: nameText
                        y: metaRule.y + 9
                        text: root.selectedHold ? root.selectedHold.hold : ""
                        color: Theme.parchment
                        font.family: Theme.fontDisplay
                        font.pixelSize: 26
                        font.weight: Font.DemiBold
                        font.letterSpacing: 3
                    }

                    Text {
                        id: mottoText
                        y: nameText.y + nameText.implicitHeight + 1
                        text: root.selectedHold ? root.selectedHold.motto : ""
                        color: Theme.parchment
                        opacity: 0.85
                        font.family: Theme.fontAccent
                        font.pixelSize: 16
                        font.italic: true
                    }

                    Text {
                        id: metaText
                        y: mottoText.y + mottoText.implicitHeight + 3
                        text: root.metaLine
                        color: Theme.steel
                        font.family: Theme.fontBody
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        font.letterSpacing: 1.5
                    }

                    Text {
                        id: assignText
                        y: metaText.y + metaText.implicitHeight + 2
                        text: "ASSIGNS THE HOLD TO THIS WORKSPACE"
                        color: Theme.steel
                        opacity: 0.75
                        font.family: Theme.fontBody
                        font.pixelSize: 8
                        font.weight: Font.Medium
                        font.letterSpacing: 1.4
                    }

                    Text {
                        id: customText
                        visible: root.customOverridePath !== ""
                        y: assignText.y + assignText.implicitHeight + 2
                        text: "CUSTOM WALLPAPER · " + root.baseName(root.customOverridePath).toUpperCase()
                            + " · SET THE SCENE RESTORES THE HOLD"
                        color: Theme.gold
                        font.family: Theme.fontBody
                        font.pixelSize: 8
                        font.weight: Font.Medium
                        font.letterSpacing: 1.2
                    }
                }
            }

            Item {
                id: footer
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 30

                Row {
                    anchors.fill: parent
                    spacing: 10

                    Rectangle {
                        id: fitButton
                        width: 108
                        height: 30
                        radius: 0
                        color: fitMouse.containsMouse
                            ? Qt.rgba(Theme.gold.r, Theme.gold.g, Theme.gold.b, 0.14)
                            : "transparent"
                        border.width: 1
                        border.color: fitMouse.containsMouse ? Theme.gold : Theme.steelShadow

                        Text {
                            anchors.centerIn: parent
                            text: "FIT · " + String(root.fitModes[root.fitIndex] || "cover").toUpperCase()
                            color: fitMouse.containsMouse ? Theme.gold : Theme.parchment
                            font.family: Theme.fontBody
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.8
                        }

                        MouseArea {
                            id: fitMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.cycleFit()
                        }
                    }

                    Rectangle {
                        id: browseButton
                        width: 178
                        height: 30
                        radius: 0
                        color: browseMouse.containsMouse
                            ? Qt.rgba(Theme.gold.r, Theme.gold.g, Theme.gold.b, 0.14)
                            : "transparent"
                        border.width: 1
                        border.color: browseMouse.containsMouse ? Theme.gold : Theme.steelShadow

                        Text {
                            anchors.centerIn: parent
                            text: "BROWSE · YOUR OWN"
                            color: browseMouse.containsMouse ? Theme.gold : Theme.parchment
                            font.family: Theme.fontBody
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.8
                        }

                        MouseArea {
                            id: browseMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.browse()
                        }
                    }

                    Item {
                        width: footer.width - 108 - 178 - 168 - 40
                        height: 30

                        Text {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            text: root.statusMessage !== ""
                                ? root.statusMessage
                                : "UP/DOWN CHOOSE · ENTER SET · F FIT · B BROWSE · ESC CLOSE"
                            color: root.statusMessage !== ""
                                ? (root.statusIsError ? Theme.ember : Theme.gold)
                                : Theme.steel
                            opacity: root.statusMessage !== "" ? 1.0 : 0.8
                            font.family: Theme.fontBody
                            font.pixelSize: 9
                            font.weight: Font.Medium
                            font.letterSpacing: 1.2
                        }
                    }

                    Rectangle {
                        id: applyButton
                        width: 168
                        height: 30
                        radius: 0
                        color: applyMouse.containsMouse ? Theme.parchment : Theme.gold
                        opacity: root.busy ? 0.6 : 1.0

                        Text {
                            anchors.centerIn: parent
                            text: "SET THE SCENE"
                            color: Theme.night
                            font.family: Theme.fontBody
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            font.letterSpacing: 1.8
                        }

                        MouseArea {
                            id: applyMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.applySelected()
                        }
                    }
                }
            }
        }
    }
}
