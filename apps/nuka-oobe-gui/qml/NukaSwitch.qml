import QtQuick
import QtQuick.Controls

Switch {
    id: root
    implicitWidth: 40
    implicitHeight: 22
    activeFocusOnTab: true
    hoverEnabled: true

    HoverHandler {
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
    }

    background: Item {}

    indicator: Rectangle {
        implicitWidth: 40
        implicitHeight: 22
        radius: 11
        color: root.checked ? oobeBridge.statusOkDot : (root.hovered ? oobeBridge.switchOffHover : oobeBridge.switchOffBg)
        border.width: 1
        border.color: root.checked ? oobeBridge.statusOkBorder : oobeBridge.switchOffBorder

        Behavior on color { ColorAnimation { duration: 130 } }

        Rectangle {
            x: root.checked ? parent.width - width - 3 : 3
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            radius: 8
            color: root.checked ? "#FFFFFF" : oobeBridge.switchKnobOff

            Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
        }
    }

    contentItem: Item {}
}
