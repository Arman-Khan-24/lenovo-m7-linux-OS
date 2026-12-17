import QtQuick 2.15
import QtQuick.Window 2.15

Window {
    id: app
    title: "M7 popup test"
    width: 320
    height: 200
    visible: true
    color: "#273853"
    property bool firstFrame: false
    onFrameSwapped: {
        if (!firstFrame) {
            firstFrame = true
            openPopup.start()
        }
    }

    Window {
        id: popup
        flags: Qt.ToolTip | Qt.FramelessWindowHint
        transientParent: app
        width: 160
        height: 80
        x: app.x + 40
        y: app.y + 40
        visible: false
        color: "#81b4df"
        onFrameSwapped: finish.start()
    }

    Timer { id: openPopup; interval: 100; onTriggered: popup.show() }
    Timer { id: finish; interval: 250; onTriggered: Qt.quit() }
}
