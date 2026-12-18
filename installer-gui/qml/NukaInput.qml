import QtQuick
import QtQuick.Controls

TextField {
    id: control
    implicitHeight: 42
    leftPadding: 14
    rightPadding: 14
    color: "#F2F2F4"
    placeholderTextColor: "#757584"
    selectionColor: "#D4AF37"
    selectedTextColor: "#08080A"
    font.family: "Inter"
    font.pixelSize: 14

    property bool validState: true

    background: Rectangle {
        radius: 10
        color: "#0D0D11"
        border.width: control.activeFocus ? 1.5 : 1
        border.color: !control.validState
            ? "#D96B6B"
            : (control.activeFocus ? "#D4AF37" : Qt.rgba(0.93, 0.93, 0.94, 0.14))
        Behavior on border.color { ColorAnimation { duration: 160 } }
    }
}
