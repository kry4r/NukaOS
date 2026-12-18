import QtQuick
import QtQuick.Controls

Switch {
    id: root
    implicitWidth: 38
    implicitHeight: 20
    hoverEnabled: true
    HoverHandler { cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }

    indicator: Rectangle {
        implicitWidth: 38
        implicitHeight: 20
        radius: 10
        color: root.checked ? "#D4AF37" : (root.hovered ? "#323240" : "#272733")
        border.width: 1
        border.color: root.checked ? "#E5C65D" : "#343442"

        Behavior on color { ColorAnimation { duration: 130 } }

        Rectangle {
            x: root.checked ? parent.width - width - 3 : 3
            anchors.verticalCenter: parent.verticalCenter
            width: 14
            height: 14
            radius: 7
            color: root.checked ? "#FFFFFF" : "#C8C8D4"

            Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
        }
    }

    contentItem: Item {}
}
