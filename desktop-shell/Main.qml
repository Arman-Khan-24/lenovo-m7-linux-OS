import QtQuick 2.15
import QtQuick.Window 2.15

Window {
    id: desktop
    width: 1024
    height: 600
    visible: true
    title: "M7 Desktop"
    color: dark ? "#182336" : "#c2dae7"

    property bool dark: true
    property string panel: ""
    property string clock: Qt.formatTime(new Date(), "hh:mm")
    property QtObject hardware: MockHardware {}
    property string notification: ""
    property var launchApp: function(id) {
        return typeof appLauncher !== "undefined" && appLauncher.open(id)
    }
    readonly property var apps: [
        { id: "files", label: "Files", keywords: "file manager folders" },
        { id: "terminal", label: "Terminal", keywords: "shell command console" },
        { id: "settings", label: "Settings", keywords: "quick settings wifi brightness" }
    ]
    readonly property var matches: apps.filter(function(app) {
        var query = search.text.trim().toLowerCase()
        return (app.label + " " + app.keywords).toLowerCase().indexOf(query) >= 0
    })

    function activateApp(app) {
        panel = app.id === "settings" ? "settings" : ""
        if (app.id !== "settings" && !launchApp(app.id)) {
            notification = app.label + " could not start."
            panel = "notifications"
        }
    }
    readonly property color surface: dark ? "#1b283b" : "#f4f8fa"
    readonly property color foreground: dark ? "#f0f5fb" : "#1c293b"
    readonly property color control: dark ? "#2a3950" : "#e0ebf2"
    readonly property color accent: dark ? "#a6dfff" : "#185077"
    readonly property string face: "Inter"

    function togglePanel(name) {
        panel = panel === name ? "" : name
    }

    Timer {
        interval: 15000
        running: true
        repeat: true
        onTriggered: desktop.clock = Qt.formatTime(new Date(), "hh:mm")
    }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: desktop.dark ? "#223c52" : "#c3dde9" }
            GradientStop { position: 1; color: desktop.dark ? "#172135" : "#859fbe" }
        }
    }

    Rectangle {
        id: statusBar
        width: parent.width
        height: 48
        color: desktop.surface

        TapButton {
            x: 12
            width: 124
            text: "Applications"
            onClicked: desktop.togglePanel("applications")
        }

        Text {
            objectName: "status-clock"
            anchors.verticalCenter: parent.verticalCenter
            x: Math.min((parent.width - width) / 2, notificationsButton.x - width - 12)
            text: desktop.clock
            color: desktop.foreground
            font.family: desktop.face
            font.pixelSize: 16
        }

        TapButton {
            id: notificationsButton
            objectName: "status-notifications"
            anchors.right: statusSettings.left
            anchors.rightMargin: 8
            width: 146
            text: desktop.notification ? "Notifications · 1" : "Notifications"
            onClicked: desktop.togglePanel("notifications")
        }

        TapButton {
            id: statusSettings
            anchors.right: parent.right
            anchors.rightMargin: 12
            width: 148
            text: "Settings   " + desktop.hardware.battery + "%"
            onClicked: desktop.togglePanel("settings")
        }
    }

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 14
        width: dock.implicitWidth + 18
        height: 64
        radius: 19
        color: desktop.surface

        Row {
            id: dock
            anchors.centerIn: parent
            spacing: 8

            TapButton { width: 130; text: "Applications"; onClicked: desktop.togglePanel("applications") }
            Repeater {
                model: desktop.apps
                TapButton {
                    objectName: "dock-" + modelData.id
                    width: 98
                    text: modelData.label
                    onClicked: desktop.activateApp(modelData)
                }
            }
        }
    }

    Rectangle {
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.top: statusBar.bottom
        anchors.topMargin: 10
        width: Math.min(330, parent.width - 24)
        height: settings.implicitHeight + 28
        radius: 16
        color: desktop.surface
        visible: desktop.panel === "settings"

        Column {
            id: settings
            width: parent.width - 28
            anchors.centerIn: parent
            spacing: 8

            Text {
                text: "Quick settings · Mock hardware"
                color: desktop.foreground
                font.family: desktop.face
                font.pixelSize: 16
                font.bold: true
            }
            Row {
                spacing: 8
                TapButton {
                    objectName: "wifiToggle"
                    width: 128
                    text: desktop.hardware.wifi ? "Wi-Fi on" : "Wi-Fi off"
                    onClicked: desktop.hardware.setWifi(!desktop.hardware.wifi)
                }
                TapButton {
                    width: 142
                    text: desktop.hardware.bluetooth ? "Bluetooth on" : "Bluetooth off"
                    onClicked: desktop.hardware.setBluetooth(!desktop.hardware.bluetooth)
                }
            }
            Row {
                spacing: 8
                TapButton { width: 143; text: "Brightness −"; onClicked: desktop.hardware.setBrightness(desktop.hardware.brightness - 10) }
                TapButton { objectName: "brighter"; width: 143; text: "Brightness +"; onClicked: desktop.hardware.setBrightness(desktop.hardware.brightness + 10) }
            }
            Text {
                text: "Brightness " + desktop.hardware.brightness + "%"
                color: desktop.foreground
                font.family: desktop.face
                font.pixelSize: 15
            }
            Row {
                spacing: 8
                TapButton { width: 143; text: "Volume −"; onClicked: desktop.hardware.setVolume(desktop.hardware.volume - 10) }
                TapButton { objectName: "louder"; width: 143; text: "Volume +"; onClicked: desktop.hardware.setVolume(desktop.hardware.volume + 10) }
            }
            Text {
                text: "Volume " + desktop.hardware.volume + "%"
                color: desktop.foreground
                font.family: desktop.face
                font.pixelSize: 15
            }
            TapButton {
                objectName: "themeToggle"
                width: 150
                text: desktop.dark ? "Use light mode" : "Use dark mode"
                onClicked: desktop.dark = !desktop.dark
            }
        }
    }

    Rectangle {
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.top: statusBar.bottom
        anchors.topMargin: 10
        width: Math.min(350, parent.width - 24)
        height: applications.implicitHeight + 28
        radius: 16
        color: desktop.surface
        visible: desktop.panel === "applications"

        Column {
            id: applications
            anchors.centerIn: parent
            width: parent.width - 28
            spacing: 8

            Rectangle {
                width: parent.width
                height: 44
                radius: 10
                color: desktop.control
                border.color: search.activeFocus ? desktop.accent : "transparent"
                TextInput {
                    id: search
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: desktop.face
                    font.pixelSize: 16
                    color: desktop.foreground
                    clip: true
                    Accessible.name: "Search applications"
                    onAccepted: if (desktop.matches.length) desktop.activateApp(desktop.matches[0])
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    x: 12
                    text: "Search applications"
                    visible: !search.text.length
                    font.family: desktop.face
                    font.pixelSize: 16
                    color: desktop.foreground
                }
            }

            Repeater {
                model: desktop.matches
                TapButton {
                    width: applications.width
                    text: modelData.label
                    onClicked: desktop.activateApp(modelData)
                }
            }
            Text {
                visible: desktop.matches.length === 0
                text: "No matching applications"
                color: desktop.foreground
                font.family: desktop.face
                font.pixelSize: 16
                height: 44
                verticalAlignment: Text.AlignVCenter
            }
        }

        onVisibleChanged: if (visible) {
            search.clear()
            search.forceActiveFocus()
        }
    }

    Rectangle {
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.top: statusBar.bottom
        anchors.topMargin: 10
        width: Math.min(330, parent.width - 24)
        height: notificationContents.implicitHeight + 28
        radius: 16
        color: desktop.surface
        visible: desktop.panel === "notifications"

        Column {
            id: notificationContents
            anchors.centerIn: parent
            width: parent.width - 28
            spacing: 12

            Text {
                text: "Notifications"
                color: desktop.foreground
                font.family: desktop.face
                font.pixelSize: 16
                font.bold: true
            }
            Text {
                text: desktop.notification || "No new notifications"
                color: desktop.foreground
                font.family: desktop.face
                font.pixelSize: 16
                width: parent.width
                wrapMode: Text.Wrap
            }
            TapButton {
                objectName: "dismiss-notification"
                width: 104
                text: "Dismiss"
                visible: desktop.notification.length > 0
                onClicked: desktop.notification = ""
            }
        }
    }

    Shortcut { sequence: "Escape"; onActivated: desktop.panel = "" }
}
