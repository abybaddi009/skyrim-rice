import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications
import "../Core"

PanelWindow {
    id: root

    anchors {
        top: true
        right: true
    }
    margins {
        // The compositor offsets top-anchored panels past the bar's 32px exclusive zone.
        top: 8
        right: 10
    }
    implicitWidth: 348
    implicitHeight: Math.max(1, stack.implicitHeight)
    color: "transparent"
    exclusiveZone: 0
    focusable: false
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "skyrim-notifications"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    readonly property int maxVisible: 4
    readonly property int lowTimeout: 5000
    readonly property int normalTimeout: 6000

    NotificationServer {
        id: server
        keepOnReload: false
        persistenceSupported: false
        bodySupported: true
        bodyMarkupSupported: false
        bodyHyperlinksSupported: false
        bodyImagesSupported: false
        actionsSupported: true
        actionIconsSupported: false
        imageSupported: false
        inlineReplySupported: false

        onNotification: function(notification) {
            if (notification) {
                notification.tracked = true
            }
        }
    }

    Item {
        id: container
        anchors.fill: parent

        Column {
            id: stack
            width: parent.width
            spacing: 8

            Repeater {
                id: repeater
                model: server.trackedNotifications

                delegate: Rectangle {
                    id: card

                    required property var modelData
                    required property int index
                    readonly property var notification: modelData

                    readonly property int urgency: {
                        if (!notification || notification.urgency === undefined) {
                            return NotificationUrgency.Normal
                        }
                        return Number(notification.urgency)
                    }
                    readonly property bool isLow: urgency === NotificationUrgency.Low
                    readonly property bool isCritical: urgency === NotificationUrgency.Critical
                    readonly property string urgencyArt: isCritical
                        ? "stone-edge-critical.png"
                        : (isLow ? "stone-edge-low.png" : "stone-edge.png")
                    readonly property string summaryText: {
                        if (!notification || notification.summary === undefined || notification.summary === null) {
                            return ""
                        }
                        return String(notification.summary)
                    }
                    readonly property string bodyText: {
                        if (!notification || notification.body === undefined || notification.body === null) {
                            return ""
                        }
                        return String(notification.body)
                    }
                    readonly property string appNameText: {
                        if (!notification || notification.appName === undefined || notification.appName === null) {
                            return ""
                        }
                        return String(notification.appName)
                    }
                    readonly property string iconSource: {
                        if (!notification) {
                            return ""
                        }
                        var icon = notification.appIcon ? String(notification.appIcon) : ""
                        if (icon.indexOf("file://") === 0 || icon.indexOf("image://") === 0) {
                            return icon
                        }
                        if (icon.indexOf("/") === 0) {
                            return "file://" + icon
                        }
                        if (icon !== "") {
                            var themed = Quickshell.iconPath(icon)
                            if (themed && themed !== "") {
                                return themed
                            }
                        }
                        var desktop = notification.desktopEntry ? String(notification.desktopEntry) : ""
                        if (desktop !== "") {
                            var desktopIcon = Quickshell.iconPath(desktop)
                            if (desktopIcon && desktopIcon !== "") {
                                return desktopIcon
                            }
                        }
                        return ""
                    }
                    readonly property bool hasMeta: appNameText !== "" || iconSource !== ""
                    readonly property var inlineActions: {
                        var result = []
                        if (!notification) {
                            return result
                        }
                        var actions = notification.actions
                        if (!actions) {
                            return result
                        }
                        for (var i = 0; i < actions.length; ++i) {
                            var action = actions[i]
                            if (action && String(action.identifier) !== "default") {
                                result.push(action)
                            }
                        }
                        return result
                    }

                    width: stack.width
                    height: visible ? (bodyColumn.implicitHeight + 20) : 0
                    visible: index >= repeater.count - root.maxVisible
                    color: hovered
                        ? Qt.rgba(Theme.slate.r, Theme.slate.g, Theme.slate.b, 0.96)
                        : Qt.rgba(Theme.deep.r, Theme.deep.g, Theme.deep.b, 0.96)
                    radius: 0
                    property bool hovered: false

                    function timeoutFor() {
                        if (!notification) {
                            return 0
                        }
                        if (isCritical) {
                            return 0
                        }
                        var requested = notification.expireTimeout !== undefined
                            ? Number(notification.expireTimeout)
                            : -1
                        if (requested > 0) {
                            return requested
                        }
                        return isLow ? root.lowTimeout : root.normalTimeout
                    }

                    function armTimer() {
                        expiryTimer.stop()
                        var ms = timeoutFor()
                        if (ms > 0) {
                            expiryTimer.interval = ms
                            expiryTimer.restart()
                        }
                    }

                    function expireNotification() {
                        if (notification) {
                            notification.expire()
                        }
                    }

                    function dismissNotification() {
                        if (notification) {
                            notification.dismiss()
                        }
                    }

                    function invokeDefault() {
                        if (!notification) {
                            return
                        }
                        var current = notification
                        var actions = current.actions
                        if (actions) {
                            for (var i = 0; i < actions.length; ++i) {
                                var action = actions[i]
                                if (action && String(action.identifier) === "default") {
                                    action.invoke()
                                    current.dismiss()
                                    return
                                }
                            }
                        }
                        current.dismiss()
                    }

                    function invokeAction(action) {
                        if (!action) {
                            return
                        }
                        var current = notification
                        action.invoke()
                        if (current) {
                            current.dismiss()
                        }
                    }

                    Component.onCompleted: armTimer()

                    Connections {
                        target: card.notification
                        function onUrgencyChanged() {
                            card.armTimer()
                        }
                        function onExpireTimeoutChanged() {
                            card.armTimer()
                        }
                    }

                    Timer {
                        id: expiryTimer
                        repeat: false
                        onTriggered: card.expireNotification()
                    }

                    BorderImage {
                        anchors.fill: parent
                        source: Paths.fileUrl(Paths.themeRoot + "/.config/swaync/" + card.urgencyArt)
                        border.left: 1
                        border.right: 1
                        border.top: 1
                        border.bottom: 1
                        horizontalTileMode: BorderImage.Repeat
                        verticalTileMode: BorderImage.Repeat
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        hoverEnabled: true
                        onEntered: card.hovered = true
                        onExited: card.hovered = false
                        onClicked: card.invokeDefault()
                    }

                    Item {
                        id: inner
                        anchors.fill: parent
                        anchors.margins: 10

                        Column {
                            id: bodyColumn
                            anchors.left: parent.left
                            anchors.top: parent.top
                            width: parent.width - 26
                            spacing: 4

                            Item {
                                width: bodyColumn.width
                                height: visible ? 18 : 0
                                visible: card.hasMeta

                                Image {
                                    id: appIcon
                                    visible: card.iconSource !== ""
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 16
                                    height: 16
                                    source: card.iconSource
                                    sourceSize.width: 16
                                    sourceSize.height: 16
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                }

                                Text {
                                    anchors.left: appIcon.visible ? appIcon.right : parent.left
                                    anchors.leftMargin: appIcon.visible ? 6 : 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - x
                                    text: card.appNameText
                                    visible: text !== ""
                                    elide: Text.ElideRight
                                    color: Theme.steel
                                    font.family: Theme.fontBody
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    font.letterSpacing: 1.2
                                    textFormat: Text.PlainText
                                }
                            }

                            Text {
                                id: summaryItem
                                width: bodyColumn.width
                                text: card.summaryText
                                visible: text !== ""
                                wrapMode: Text.Wrap
                                textFormat: Text.PlainText
                                color: Theme.parchment
                                font.family: Theme.fontBody
                                font.pixelSize: 13
                                font.weight: Font.Medium
                            }

                            Text {
                                id: bodyItem
                                width: bodyColumn.width
                                text: card.bodyText
                                visible: text !== ""
                                wrapMode: Text.Wrap
                                textFormat: Text.PlainText
                                color: Theme.parchment
                                opacity: 0.86
                                font.family: Theme.fontBody
                                font.pixelSize: 12
                                lineHeight: 1.12
                            }

                            Flow {
                                id: actionsFlow
                                width: bodyColumn.width
                                visible: card.inlineActions.length > 0
                                height: visible ? implicitHeight : 0
                                spacing: 6

                                Repeater {
                                    model: card.inlineActions

                                    delegate: Rectangle {
                                        id: actionButton
                                        required property var modelData
                                        required property int index
                                        readonly property bool hovered: actionMouse.containsMouse

                                        width: actionLabel.implicitWidth + 16
                                        height: 24
                                        radius: 0
                                        color: hovered
                                            ? Qt.rgba(Theme.gold.r, Theme.gold.g, Theme.gold.b, 0.18)
                                            : Theme.slate
                                        border.width: 1
                                        border.color: hovered ? Theme.gold : Theme.steel

                                        Text {
                                            id: actionLabel
                                            anchors.centerIn: parent
                                            text: actionButton.modelData && actionButton.modelData.text
                                                ? String(actionButton.modelData.text)
                                                : ""
                                            color: actionButton.hovered ? Theme.gold : Theme.parchment
                                            font.family: Theme.fontBody
                                            font.pixelSize: 11
                                            font.weight: Font.Medium
                                            font.letterSpacing: 0.8
                                            textFormat: Text.PlainText
                                        }

                                        MouseArea {
                                            id: actionMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            acceptedButtons: Qt.LeftButton
                                            onClicked: card.invokeAction(actionButton.modelData)
                                        }
                                    }
                                }
                            }
                        }

                        Rectangle {
                            id: closeButton
                            anchors.top: parent.top
                            anchors.right: parent.right
                            width: 18
                            height: 18
                            radius: 0
                            color: closeMouse.containsMouse ? Theme.stone : Theme.steelShadow

                            Text {
                                anchors.centerIn: parent
                                text: "×"
                                color: closeMouse.containsMouse ? Theme.night : Theme.parchment
                                font.family: Theme.fontBody
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                            }

                            MouseArea {
                                id: closeMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton
                                onClicked: card.dismissNotification()
                            }
                        }
                    }
                }
            }
        }
    }
}
