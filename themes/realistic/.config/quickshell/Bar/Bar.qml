import QtQuick
import Quickshell
import "../Core"

PanelWindow {
    id: barWindow

    anchors {
        top: true
        left: true
        right: true
    }

    implicitHeight: Theme.barHeight
    exclusiveZone: Theme.barHeight
    color: Theme.night
    focusable: false

    property date now: new Date()

    readonly property var tamrielMonths: [
        "Morning Star", "Sun's Dawn", "First Seed", "Rain's Hand",
        "Second Seed", "Mid Year", "Sun's Height", "Last Seed",
        "Hearthfire", "Frostfall", "Sun's Dusk", "Evening Star"
    ]

    function ordinal(n) {
        var mod100 = n % 100
        if (mod100 >= 10 && mod100 <= 20) {
            return n + "th"
        }
        switch (n % 10) {
        case 1: return n + "st"
        case 2: return n + "nd"
        case 3: return n + "rd"
        default: return n + "th"
        }
    }

    function dayOfYear(d) {
        var start = Date.UTC(d.getFullYear(), 0, 1)
        var today = Date.UTC(d.getFullYear(), d.getMonth(), d.getDate())
        return Math.floor((today - start) / 86400000) + 1
    }

    function tamrielicDate(d) {
        var doy = dayOfYear(d)
        var day = (Math.floor(doy * 360 / 366) % 30) + 1
        var month = Math.floor(doy * 12 / 366) % 12
        return ordinal(day) + " of " + tamrielMonths[month] + ", 4E 201"
    }

    function pad2(n) {
        return n < 10 ? "0" + n : String(n)
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: barWindow.now = new Date()
    }

    Item {
        id: content
        anchors.fill: parent

        // Left: eight-hold compass and keybind cheatsheet button.
        Item {
            id: leftGroup
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            height: parent.height
            width: leftRow.implicitWidth

            Row {
                id: leftRow
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                Compass {
                    holds: Holds.holds
                    activeWorkspace: Holds.activeWorkspace
                }

                Item {
                    id: keysButton
                    width: 22
                    height: Theme.barHeight
                    anchors.verticalCenter: parent.verticalCenter

                    Rectangle {
                        anchors.fill: parent
                        anchors.topMargin: 4
                        anchors.bottomMargin: 4
                        color: keysMouse.containsMouse
                            ? Qt.rgba(Theme.steel.r, Theme.steel.g, Theme.steel.b, 0.12)
                            : "transparent"
                    }

                    Text {
                        anchors.centerIn: parent
                        text: "?"
                        color: keysMouse.containsMouse ? Theme.gold : Theme.bronze
                        font.family: Theme.fontBody
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }

                    MouseArea {
                        id: keysMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton
                        onClicked: ShellState.openJournal("keys")
                    }
                }
            }
        }

        // Center: active hold wordmark.
        Item {
            id: centerGroup
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            height: parent.height
            width: holdText.implicitWidth

            Text {
                id: holdText
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: -1
                text: "◆ " + Holds.activeHoldName
                color: Theme.gold
                font.family: Theme.fontDisplay
                font.pixelSize: 12
                font.weight: Font.DemiBold
                font.letterSpacing: 3.5
            }
        }

        // Right: date, clock, media, tray, settings cog.
        Item {
            id: rightGroup
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            height: parent.height
            width: rightRow.implicitWidth

            Row {
                id: rightRow
                anchors.verticalCenter: parent.verticalCenter
                spacing: 14

                Item {
                    id: dateButton
                    anchors.verticalCenter: parent.verticalCenter
                    width: dateText.implicitWidth
                    height: Theme.barHeight

                    Text {
                        id: dateText
                        anchors.verticalCenter: parent.verticalCenter
                        text: barWindow.tamrielicDate(barWindow.now)
                        color: dateMouse.containsMouse ? Theme.gold : Theme.steel
                        font.family: Theme.fontBody
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        font.letterSpacing: 1.5
                    }

                    MouseArea {
                        id: dateMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton
                        onClicked: ShellState.togglePanel("calendar")
                    }
                }

                Item {
                    id: clockBox
                    anchors.verticalCenter: parent.verticalCenter
                    width: clockText.implicitWidth
                    height: Theme.barHeight

                    Text {
                        id: clockText
                        anchors.verticalCenter: parent.verticalCenter
                        text: barWindow.pad2(barWindow.now.getHours()) + ":" + barWindow.pad2(barWindow.now.getMinutes())
                        color: Theme.parchment
                        font.family: Theme.fontBody
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        font.letterSpacing: 2
                    }
                }

                MediaModule {
                    anchors.verticalCenter: parent.verticalCenter
                }

                TrayModule {
                    anchors.verticalCenter: parent.verticalCenter
                }

                Item {
                    id: settingsButton
                    width: 24
                    height: Theme.barHeight
                    anchors.verticalCenter: parent.verticalCenter

                    Rectangle {
                        anchors.fill: parent
                        anchors.topMargin: 4
                        anchors.bottomMargin: 4
                        color: settingsMouse.containsMouse
                            ? Qt.rgba(Theme.steel.r, Theme.steel.g, Theme.steel.b, 0.12)
                            : "transparent"
                    }

                    Text {
                        anchors.centerIn: parent
                        text: "⚙"
                        color: settingsMouse.containsMouse ? Theme.gold : Theme.steel
                        font.family: Theme.fontBody
                        font.pixelSize: 14
                    }

                    MouseArea {
                        id: settingsMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton
                        onClicked: ShellState.togglePanel("control-center")
                    }
                }
            }
        }
    }

    // 1px stone rule cut from the frame, pinned to the bottom edge.
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 1
        color: Theme.stone
        opacity: 0.55
    }

    Image {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 1
        source: Paths.fileUrl(Paths.asset("chrome/stone-rule.png"))
        fillMode: Image.Stretch
        smooth: true
    }
}
