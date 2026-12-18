import QtQuick
import QtQuick.Controls

Switch {
    id: root
    implicitWidth: 44
    implicitHeight: 24
    hoverEnabled: true
    HoverHandler { cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }

    indicator: Rectangle {
        implicitWidth: 44
        implicitHeight: 24
        radius: 12
        color: root.checked ? "#D4AF37" : (root.hovered ? "#424250" : "#363642")
        border.width: 1
        border.color: root.checked ? Qt.rgba(0.97, 0.90, 0.66, 0.40) : Qt.rgba(1, 1, 1, 0.08)

        Behavior on color { ColorAnimation { duration: 150 } }

        Rectangle {
            x: root.checked ? parent.width - width - 3 : 3
            anchors.verticalCenter: parent.verticalCenter
            width: 18
            height: 18
            radius: 9
            color: root.checked ? "#FFFFFF" : "#D2D2DC"

            Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        }
    }

    contentItem: Item {}
}
