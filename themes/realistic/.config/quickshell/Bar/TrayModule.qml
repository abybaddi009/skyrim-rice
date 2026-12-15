import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import "../Core"

Item {
    id: root

    readonly property var trayItems: (SystemTray.items && SystemTray.items.values) ? SystemTray.items.values : []

    visible: trayItems.length > 0
    implicitHeight: Theme.barHeight
    implicitWidth: visible ? frame.implicitWidth : 0

    function mappedIcon(id) {
        var key = String(id || "")
        if (key === "udiskie" || key.indexOf("udiskie") === 0) {
            return Paths.asset("icons/udiskie.png")
        }
        if (key === "steam") {
            return Paths.asset("icons/steam.png")
        }
        if (key === "discord" || key === "discord-canary") {
            return Paths.asset("icons/discord.png")
        }
        if (key === "TelegramDesktop" || key === "telegram") {
            return Paths.asset("icons/telegram.png")
        }
        if (key === "spotify") {
            return Paths.asset("icons/spotify.png")
        }
        if (key === "syncthing") {
            return Paths.asset("icons/syncthing.png")
        }
        if (key === "dropbox" || key.indexOf("dropbox-client-") === 0) {
            return Paths.asset("icons/dropbox.png")
        }
        if (key === "copyq") {
            return Paths.asset("icons/copyq.png")
        }
        if (key === "remmina-icon" || key === "satchel") {
            return Paths.asset("icons/satchel.png")
        }
        if (key === "volumeicon" || key === "pasystray") {
            return Paths.asset("icons/volume.png")
        }
        if (key === "blueman" || key === "blueman-applet") {
            return Paths.asset("icons/blueman.png")
        }
        if (key === "nm-applet" || key === "network") {
            return Paths.asset("icons/network.png")
        }
        return ""
    }

    function iconSource(item) {
        if (!item) {
            return ""
        }
        var mapped = mappedIcon(item.id)
        if (mapped !== "") {
            return Paths.fileUrl(mapped)
        }
        var icon = item.icon ? String(item.icon) : ""
        if (icon.indexOf("image://") === 0 || icon.indexOf("file://") === 0) {
            return icon
        }
        if (icon !== "") {
            var themed = Quickshell.iconPath(icon)
            if (themed && themed !== "") {
                return themed
            }
        }
        return Paths.fileUrl(Paths.asset("icons/satchel.png"))
    }

    Rectangle {
        id: frame
        anchors.verticalCenter: parent.verticalCenter
        width: row.implicitWidth + 14
        height: 22
        color: Theme.night
        border.color: Theme.stone
        border.width: 2

        Row {
            id: row
            anchors.centerIn: parent
            spacing: 6

            Repeater {
                model: root.trayItems

                delegate: Item {
                    id: trayItem
                    required property var modelData

                    readonly property bool passive: modelData.status === Status.Passive
                    readonly property bool attention: modelData.status === Status.NeedsAttention
                    property bool hovered: false

                    width: 16
                    height: 16

                    Rectangle {
                        anchors.fill: parent
                        color: trayItem.hovered
                            ? Qt.rgba(Theme.bronze.r, Theme.bronze.g, Theme.bronze.b, 0.18)
                            : "transparent"
                    }

                    Image {
                        anchors.fill: parent
                        source: root.iconSource(trayItem.modelData)
                        sourceSize.width: 16
                        sourceSize.height: 16
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        opacity: trayItem.passive ? 0.52 : 1.0
                    }

                    Rectangle {
                        visible: trayItem.attention
                        anchors.right: parent.right
                        anchors.top: parent.top
                        width: 3
                        height: 3
                        color: Theme.ember
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                        onEntered: trayItem.hovered = true
                        onExited: trayItem.hovered = false
                        onClicked: function(mouse) {
                            if (!trayItem.modelData) {
                                return
                            }
                            if (mouse.button === Qt.LeftButton) {
                                trayItem.modelData.activate()
                            } else if (mouse.button === Qt.RightButton) {
                                trayItem.modelData.secondaryActivate()
                            } else {
                                trayItem.modelData.secondaryActivate()
                            }
                        }
                    }
                }
            }
        }
    }
}
