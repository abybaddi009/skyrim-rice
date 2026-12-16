import QtQuick
import "../Core"
import "../Components"

Item {
    id: root

    width: 430
    height: 398

    readonly property var tamrielMonths: [
        "Morning Star", "Sun's Dawn", "First Seed", "Rain's Hand",
        "Second Seed", "Mid Year", "Sun's Height", "Last Seed",
        "Hearthfire", "Frostfall", "Sun's Dusk", "Evening Star"
    ]
    readonly property var gregorianMonths: [
        "January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December"
    ]
    readonly property var weekdays: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    readonly property var moonPhases: [
        "NEW MOON", "WAXING CRESCENT", "FIRST QUARTER", "WAXING GIBBOUS",
        "FULL MOON", "WANING GIBBOUS", "LAST QUARTER", "WANING CRESCENT"
    ]

    property date today: new Date()
    property int viewYear: today.getFullYear()
    property int viewMonth: today.getMonth()

    readonly property int moonPhase: computeMoonPhase(today)
    readonly property string tamrielicText: tamrielicDate(today)
    readonly property var cells: buildCells(viewYear, viewMonth)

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
        var day = Date.UTC(d.getFullYear(), d.getMonth(), d.getDate())
        return Math.floor((day - start) / 86400000) + 1
    }

    function tamrielicDate(d) {
        var doy = dayOfYear(d)
        var day = (Math.floor(doy * 360 / 366) % 30) + 1
        var month = Math.floor(doy * 12 / 366) % 12
        return ordinal(day) + " of " + tamrielMonths[month] + ", 4E 201"
    }

    function computeMoonPhase(d) {
        var reference = Date.UTC(2000, 0, 6)
        var current = Date.UTC(d.getFullYear(), d.getMonth(), d.getDate())
        var days = (current - reference) / 86400000
        var period = 29.530588853
        var age = ((days % period) + period) % period
        var phase = Math.round(age / period * 8) % 8
        if (phase < 0) {
            phase += 8
        }
        return phase
    }

    function sameDay(a, b) {
        return a.getFullYear() === b.getFullYear()
            && a.getMonth() === b.getMonth()
            && a.getDate() === b.getDate()
    }

    function buildCells(year, month) {
        var list = []
        var firstWeekday = new Date(year, month, 1).getDay()
        var startDay = 1 - firstWeekday
        for (var i = 0; i < 42; ++i) {
            var date = new Date(year, month, startDay + i)
            list.push({
                key: date.getFullYear() + "-" + date.getMonth() + "-" + date.getDate(),
                day: date.getDate(),
                inMonth: date.getMonth() === month && date.getFullYear() === year,
                isToday: sameDay(date, today)
            })
        }
        return list
    }

    function shiftMonth(delta) {
        var total = viewYear * 12 + viewMonth + delta
        viewYear = Math.floor(total / 12)
        viewMonth = ((total % 12) + 12) % 12
    }

    function shiftYear(delta) {
        viewYear += delta
    }

    function resetToToday() {
        today = new Date()
        viewYear = today.getFullYear()
        viewMonth = today.getMonth()
    }

    function focusFirst() {
        monthPrev.forceActiveFocus()
    }

    Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Left) {
            root.shiftMonth(-1)
            event.accepted = true
        } else if (event.key === Qt.Key_Right) {
            root.shiftMonth(1)
            event.accepted = true
        }
    }

    Connections {
        target: ShellState
        function onActivePanelChanged() {
            if (ShellState.activePanel === "calendar") {
                root.resetToToday()
            }
        }
    }

    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: {
            var now = new Date()
            if (!root.sameDay(now, root.today)) {
                root.today = now
            }
        }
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

        Text {
            id: title
            anchors.left: parent.left
            anchors.top: parent.top
            text: "CALENDAR"
            color: Theme.gold
            font.family: Theme.fontDisplay
            font.pixelSize: 15
            font.weight: Font.DemiBold
            font.letterSpacing: 3
        }

        Item {
            id: subtitleRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: title.bottom
            anchors.topMargin: 8
            height: 22

            Text {
                id: subtitle
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: root.tamrielicText
                color: Theme.steel
                font.family: Theme.fontAccent
                font.pixelSize: 12
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.moonPhases[root.moonPhase]
                    color: Theme.steel
                    opacity: 0.85
                    font.family: Theme.fontBody
                    font.pixelSize: 8
                    font.weight: Font.Medium
                    font.letterSpacing: 1.2
                }

                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 20
                    height: 20
                    source: Paths.fileUrl(Paths.asset("ui/moon-" + root.moonPhase + ".png"))
                    sourceSize.width: 20
                    sourceSize.height: 20
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                }
            }
        }

        Rectangle {
            id: gridBox
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: subtitleRow.bottom
            anchors.topMargin: 10
            anchors.bottom: parent.bottom
            color: "transparent"
            border.width: 1
            border.color: Theme.steelShadow

            Item {
                id: controlsRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                height: 44

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    StoneButton {
                        id: monthPrev
                        width: 26
                        height: 22
                        label: "◀"
                        fontSize: 8
                        letterSpacing: 0
                        onTriggered: root.shiftMonth(-1)
                    }

                    Rectangle {
                        width: 100
                        height: 22
                        color: "transparent"
                        border.width: 1
                        border.color: Theme.steelShadow

                        Text {
                            anchors.centerIn: parent
                            text: root.gregorianMonths[root.viewMonth]
                            color: Theme.parchment
                            font.family: Theme.fontAccent
                            font.pixelSize: 13
                        }
                    }

                    StoneButton {
                        id: monthNext
                        width: 26
                        height: 22
                        label: "▶"
                        fontSize: 8
                        letterSpacing: 0
                        onTriggered: root.shiftMonth(1)
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    StoneButton {
                        id: yearPrev
                        width: 26
                        height: 22
                        label: "◀"
                        fontSize: 8
                        letterSpacing: 0
                        onTriggered: root.shiftYear(-1)
                    }

                    Rectangle {
                        width: 58
                        height: 22
                        color: "transparent"
                        border.width: 1
                        border.color: Theme.steelShadow

                        Text {
                            anchors.centerIn: parent
                            text: String(root.viewYear)
                            color: Theme.parchment
                            font.family: Theme.fontAccent
                            font.pixelSize: 13
                        }
                    }

                    StoneButton {
                        id: yearNext
                        width: 26
                        height: 22
                        label: "▶"
                        fontSize: 8
                        letterSpacing: 0
                        onTriggered: root.shiftYear(1)
                    }
                }
            }

            Rectangle {
                id: controlsRule
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.topMargin: 44
                height: 1
                color: Theme.steelShadow
                opacity: 0.85
            }

            Item {
                id: weekdaysRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: controlsRule.bottom
                height: 28

                Repeater {
                    model: 7

                    delegate: Text {
                        required property int index
                        x: index * (weekdaysRow.width / 7)
                        width: weekdaysRow.width / 7
                        anchors.verticalCenter: parent.verticalCenter
                        horizontalAlignment: Text.AlignHCenter
                        text: root.weekdays[index]
                        color: Theme.steel
                        font.family: Theme.fontAccent
                        font.pixelSize: 11
                    }
                }
            }

            Item {
                id: dayGrid
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: weekdaysRow.bottom
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 8

                Repeater {
                    model: root.cells

                    delegate: Item {
                        required property var modelData
                        required property int index

                        x: (index % 7) * (dayGrid.width / 7)
                        y: Math.floor(index / 7) * (dayGrid.height / 6)
                        width: dayGrid.width / 7
                        height: dayGrid.height / 6

                        Rectangle {
                            visible: modelData.isToday
                            anchors.centerIn: parent
                            width: Math.min(parent.width - 4, 48)
                            height: 25
                            radius: 0
                            color: Theme.gold
                        }

                        Text {
                            anchors.centerIn: parent
                            text: String(modelData.day)
                            color: modelData.isToday
                                ? Theme.night
                                : (modelData.inMonth
                                    ? Theme.parchment
                                    : Qt.rgba(Theme.steel.r, Theme.steel.g, Theme.steel.b, 0.42))
                            font.family: Theme.fontAccent
                            font.pixelSize: 14
                            font.weight: modelData.isToday ? Font.DemiBold : Font.Normal
                        }
                    }
                }
            }
        }
    }
}
