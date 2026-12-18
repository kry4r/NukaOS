import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Button {
    id: root
    property bool pill: false
    property bool compact: false
    property string iconName: ""
    implicitHeight: compact ? 32 : 38
    implicitWidth: Math.max(compact ? 84 : 92, contentRow.implicitWidth + (compact ? 24 : 32))
    hoverEnabled: true
    HoverHandler { cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }

    contentItem: RowLayout {
        id: contentRow
        spacing: 6

        Item { Layout.fillWidth: true }

        NukaIcon {
            visible: root.iconName !== ""
            iconName: root.iconName
            size: compact ? 13 : 14
            opacity: root.enabled ? 0.88 : 0.45
        }

        Text {
            id: label
            text: root.text
            font.family: installer.uiFont
            font.pixelSize: compact ? 12 : 13
            font.weight: Font.Medium
            color: root.enabled ? "#E4E4EC" : "#6E6E7A"
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }

        Item { Layout.fillWidth: true }
    }

    background: Rectangle {
        radius: root.pill ? height / 2 : 10
        color: !root.enabled ? "#1E1E25" : (root.down ? "#2E2E39" : (root.hovered ? "#2C2C36" : "#25252E"))
        border.width: 1
        border.color: root.hovered ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.09)
    }
}
