import QtQuick
import QtQuick.Controls

Slider {
    id: root
    implicitWidth: 168
    implicitHeight: 22
    hoverEnabled: true
    HoverHandler { cursorShape: Qt.PointingHandCursor }

    background: Rectangle {
        x: root.leftPadding
        y: root.topPadding + root.availableHeight / 2 - height / 2
        width: root.availableWidth
        height: 4
        radius: 2
        color: "#2A2A36"

        Rectangle {
            width: root.visualPosition * parent.width
            height: parent.height
            radius: 2
            color: "#D4AF37"
        }
    }

    handle: Rectangle {
        x: root.leftPadding + root.visualPosition * (root.availableWidth - width)
        y: root.topPadding + root.availableHeight / 2 - height / 2
        width: 14
        height: 14
        radius: 7
        color: root.pressed ? "#262216" : "#15151C"
        border.width: 1.5
        border.color: root.hovered || root.pressed ? "#E7C862" : "#D4AF37"
    }
}
