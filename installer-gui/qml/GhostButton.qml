import QtQuick
import QtQuick.Controls

Button {
    id: control
    implicitHeight: 42
    implicitWidth: Math.max(110, label.implicitWidth + 32)
    hoverEnabled: true

    contentItem: Text {
        id: label
        text: control.text
        font.family: "Inter"
        font.pixelSize: 13
        font.weight: Font.Medium
        color: control.enabled ? (control.hovered ? "#F7E5A8" : "#D4D4DC") : "#5A5A66"
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    background: Rectangle {
        radius: 10
        color: control.down ? "#2B2B34" : (control.hovered ? "#22222A" : "#16161C")
        border.width: 1
        border.color: control.hovered ? "#D4AF37" : Qt.rgba(0.93, 0.93, 0.94, 0.14)
        Behavior on border.color { ColorAnimation { duration: 150 } }
    }
}
