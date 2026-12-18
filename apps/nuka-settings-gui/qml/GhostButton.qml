import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Button {
    id: root
    property string iconName: ""
    property bool compact: true
    property bool danger: false
    implicitHeight: compact ? 26 : 30
    implicitWidth: Math.max(compact ? 58 : 80, contentRow.implicitWidth + (compact ? 18 : 24))
    hoverEnabled: true
    HoverHandler { cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }

    contentItem: RowLayout {
        id: contentRow
        spacing: 4

        Item { Layout.fillWidth: true }

        NukaIcon {
            visible: root.iconName !== ""
            iconName: root.iconName
            size: 13
            opacity: root.enabled ? 0.9 : 0.45
        }

        Text {
            text: root.text
            font.family: settingsBridge.uiFont
            font.pixelSize: 11
            font.weight: Font.Medium
            color: !root.enabled ? "#656574" : (root.danger ? "#E27D7D" : "#E0E0EA")
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }

        Item { Layout.fillWidth: true }
    }

    background: Rectangle {
        radius: 7
        color: !root.enabled ? "#17171E" : (root.down ? "#292935" : (root.hovered ? "#23232F" : "#1B1B24"))
        border.width: 1
        border.color: root.danger ? "#4C282C" : (root.hovered ? "#383846" : "#2A2A36")
    }
}
