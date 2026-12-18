import QtQuick

Rectangle {
    property string iconName: ""
    property int badgeSize: 36
    property int iconSize: 18
    property color badgeColor: "#282832"

    implicitWidth: badgeSize
    implicitHeight: badgeSize
    width: badgeSize
    height: badgeSize
    radius: badgeSize / 2
    color: badgeColor
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.06)

    NukaIcon {
        anchors.centerIn: parent
        iconName: parent.iconName
        size: parent.iconSize
    }
}
