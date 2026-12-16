import QtQuick
import "../Core"
import "../Panels"

// Maccy-style configuration view for the clipboard archive. Changes are
// applied live through clipboard-store.py config.
Item {
    id: root

    property var config: ({
        autoPaste: true,
        maxItems: 100,
        captureImages: true,
        clearKeepsPinned: true,
        wtypeAvailable: false
    })
    property bool hasItems: false
    signal settingChanged(string key, var value)
    signal clearRequested()

    property bool clearConfirm: false
    property bool maxDirty: false
    property real maxDraft: 100

    readonly property var toggleDefs: [
        { key: "autoPaste", label: "PASTE AUTOMATICALLY", hint: "ENTER OR DOUBLE-CLICK PASTES" },
        { key: "captureImages", label: "CAPTURE IMAGES", hint: "STORE COPIED SCREENSHOTS AND IMAGES" },
        { key: "clearKeepsPinned", label: "CLEAR KEEPS PINNED", hint: "WIPE UNPINNED HISTORY ONLY" }
    ]

    function syncDraft() {
        if (config && config.maxItems !== undefined) {
            maxDraft = Math.max(10, Math.min(1000, Number(config.maxItems)))
        }
    }

    function adjustMax(delta) {
        var next = Math.max(10, Math.min(1000, Math.round(root.maxDraft) + delta))
        if (next === Math.round(root.maxDraft)) {
            return
        }
        root.maxDirty = true
        root.maxDraft = next
        limitCommit.restart()
    }

    Component.onCompleted: syncDraft()
    onConfigChanged: {
        if (!maxDirty) {
            syncDraft()
        }
    }
    onVisibleChanged: {
        if (!visible) {
            clearConfirm = false
            confirmTimer.stop()
            maxDirty = false
            syncDraft()
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.night
        border.width: 1
        border.color: Theme.steelShadow
    }

    Item {
        id: content
        anchors.fill: parent
        anchors.margins: 14

        Text {
            id: title
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            text: "SETTINGS"
            color: Theme.gold
            font.family: Theme.fontBody
            font.pixelSize: 11
            font.weight: Font.DemiBold
            font.letterSpacing: 1.8
        }

        Column {
            id: toggles
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: title.bottom
            anchors.topMargin: 8
            spacing: 0

            Repeater {
                model: root.toggleDefs

                Item {
                    id: toggleRow
                    required property var modelData

                    width: toggles.width
                    height: 40

                    Text {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.topMargin: 5
                        text: toggleRow.modelData.label
                        color: Theme.parchment
                        font.family: Theme.fontBody
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.2
                    }

                    Text {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.topMargin: 20
                        width: parent.width - 52
                        text: toggleRow.modelData.hint
                        color: Theme.steel
                        font.family: Theme.fontBody
                        font.pixelSize: 8
                        font.letterSpacing: 0.8
                        elide: Text.ElideRight
                    }

                    StoneSwitch {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        checked: root.config[toggleRow.modelData.key] === true
                        onToggled: function(value) {
                            root.settingChanged(toggleRow.modelData.key, value)
                        }
                    }
                }
            }
        }

        Item {
            id: limitRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: toggles.bottom
            anchors.topMargin: 4
            height: 46

            Text {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.topMargin: 5
                text: "HISTORY LIMIT"
                color: Theme.parchment
                font.family: Theme.fontBody
                font.pixelSize: 10
                font.weight: Font.DemiBold
                font.letterSpacing: 1.2
            }

            Text {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.topMargin: 20
                width: parent.width - 128
                text: "10-1000 ENTRIES"
                color: Theme.steel
                font.family: Theme.fontBody
                font.pixelSize: 8
                font.letterSpacing: 0.8
                elide: Text.ElideRight
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                StoneButton {
                    width: 24
                    height: 22
                    label: "-"
                    fontSize: 11
                    letterSpacing: 0
                    enabled: root.maxDraft > 10
                    onTriggered: root.adjustMax(-10)
                }

                Text {
                    width: 64
                    height: 22
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: Math.round(root.maxDraft) + " ITEMS"
                    color: Theme.gold
                    font.family: Theme.fontBody
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.8
                }

                StoneButton {
                    width: 24
                    height: 22
                    label: "+"
                    fontSize: 11
                    letterSpacing: 0
                    enabled: root.maxDraft < 1000
                    onTriggered: root.adjustMax(10)
                }
            }
        }

        Text {
            id: pasteHint
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: limitRow.bottom
            anchors.topMargin: 4
            text: root.config.wtypeAvailable === true
                ? "AUTO-PASTE READY (wtype)"
                : "wtype MISSING - AUTO-PASTE FALLS BACK TO COPY"
            color: root.config.wtypeAvailable === true ? Theme.steel : Theme.ember
            font.family: Theme.fontBody
            font.pixelSize: 8
            font.letterSpacing: 0.9
            elide: Text.ElideRight
        }

        StoneButton {
            id: clearButton
            anchors.left: parent.left
            anchors.top: pasteHint.bottom
            anchors.topMargin: 10
            width: 132
            height: 24
            label: root.clearConfirm ? "CONFIRM CLEAR" : "CLEAR HISTORY"
            fontSize: 9
            letterSpacing: 1.0
            highlighted: root.clearConfirm
            enabled: root.hasItems
            onTriggered: {
                if (root.clearConfirm) {
                    root.clearConfirm = false
                    confirmTimer.stop()
                    root.clearRequested()
                } else {
                    root.clearConfirm = true
                    confirmTimer.restart()
                }
            }
        }

        Text {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 14
            text: root.config.clearKeepsPinned === true
                ? "PINNED ENTRIES ARE KEPT"
                : "CLEAR WIPES EVERYTHING"
            color: Theme.steel
            font.family: Theme.fontBody
            font.pixelSize: 8
            font.letterSpacing: 0.9
        }

        Text {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            text: "SENSITIVE COPIES ARE NEVER STORED"
            color: Theme.steel
            opacity: 0.8
            font.family: Theme.fontBody
            font.pixelSize: 8
            font.letterSpacing: 0.9
            elide: Text.ElideRight
        }
    }

    Timer {
        id: confirmTimer
        interval: 3500
        repeat: false
        onTriggered: root.clearConfirm = false
    }

    Timer {
        id: limitCommit
        interval: 260
        repeat: false
        onTriggered: {
            root.maxDirty = false
            root.settingChanged("maxItems", Math.round(root.maxDraft))
        }
    }
}
