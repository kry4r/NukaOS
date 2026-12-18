import QtQuick
import QtQuick.Controls

Switch {
    id: control
    implicitWidth: 48
    implicitHeight: 26

    indicator: Rectangle {
        implicitWidth: 48
        implicitHeight: 26
        x: control.leftPadding
        y: parent.height / 2 - height / 2
        radius: 13
        color: control.checked ? "#D4AF37" : "#25252E"
        border.width: 1
        border.color: control.checked ? "#F7E5A8" : Qt.rgba(0.93, 0.93, 0.94, 0.16)
        Behavior on color { ColorAnimation { duration: 160 } }

        Rectangle {
            x: control.checked ? parent.width - width - 3 : 3
            y: 3
            width: 20
            height: 20
            radius: 10
            color: control.checked ? "#08080A" : "#C6C6D0"
            Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        }
    }
}
