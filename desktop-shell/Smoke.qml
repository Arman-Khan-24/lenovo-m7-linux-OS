import QtQuick 2.15

Main {
    onFrameSwapped: {
        console.log("M7_SHELL_RENDERED")
        Qt.quit()
    }
}
