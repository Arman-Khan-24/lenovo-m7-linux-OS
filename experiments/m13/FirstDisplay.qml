import QtQuick 2.15
import QtQuick.Window 2.15

Window {
    visible: true
    width: 1024
    height: 600
    color: "#172433"
    property bool firstSwapLogged: false

    onFrameSwapped: {
        if (!firstSwapLogged) {
            firstSwapLogged = true
            console.info("M13_FRAME_SWAPPED")
        }
    }

    Text {
        anchors.centerIn: parent
        color: "#f0f4f8"
        font.pixelSize: 32
        text: "Lenovo Tab M7 · Linux"
    }
}
