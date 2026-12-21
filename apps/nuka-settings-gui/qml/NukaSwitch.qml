import QtQuick
import QtQuick.Controls

Switch {
    id: root
    implicitWidth: 38
    implicitHeight: 20
    activeFocusOnTab: true
    hoverEnabled: true
    HoverHandler { cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }

    indicator: Rectangle {
        implicitWidth: 38
        implicitHeight: 20
        radius: 10
        color: root.checked
               ? settingsBridge.switchTrackOn
               : (root.hovered ? settingsBridge.switchTrackOffHover : settingsBridge.switchTrackOff)
        border.width: 1
        border.color: root.checked ? settingsBridge.switchTrackOnBorder : settingsBridge.borderStrong

        Behavior on color { ColorAnimation { duration: 130 } }

        Rectangle {
            x: root.checked ? parent.width - width - 3 : 3
            anchors.verticalCenter: parent.verticalCenter
            width: 14
            height: 14
            radius: 7
            color: root.checked ? "#FFFFFF" : settingsBridge.switchKnobOff

            Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
        }
    }

    contentItem: Item {}
}
