import QtQuick 2.15

QtObject {
    objectName: "hardware"
    property int battery: 82
    property int brightness: 60
    property int volume: 40
    property bool wifi: true
    property bool bluetooth: false

    function setBrightness(percent) { brightness = Math.max(0, Math.min(100, percent)) }
    function setVolume(percent) { volume = Math.max(0, Math.min(100, percent)) }
    function setWifi(enabled) { wifi = enabled }
    function setBluetooth(enabled) { bluetooth = enabled }
}
