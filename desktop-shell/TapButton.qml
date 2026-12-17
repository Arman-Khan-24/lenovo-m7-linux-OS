import QtQuick 2.15

Rectangle {
    id: button
    property alias text: label.text
    signal clicked()
    height: 44
    radius: 11
    color: pointer.pressed ? desktop.accent : desktop.control
    border.color: activeFocus ? desktop.accent : "transparent"
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.onPressAction: clicked()
    Keys.onSpacePressed: clicked()
    Keys.onReturnPressed: clicked()

    Text {
        id: label
        anchors.centerIn: parent
        color: pointer.pressed ? desktop.surface : desktop.foreground
        font.family: desktop.face
        font.pixelSize: 16
    }

    MouseArea {
        id: pointer
        anchors.fill: parent
        onClicked: {
            button.forceActiveFocus()
            button.clicked()
        }
    }
}
