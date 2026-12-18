import QtQuick
import QtQuick.Controls

Button {
    id: root
    property bool pill: false
    property bool compact: false
    implicitHeight: compact ? 32 : 38
    implicitWidth: Math.max(compact ? 84 : 92, label.implicitWidth + (compact ? 24 : 32))
    hoverEnabled: true
    HoverHandler { cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }

    contentItem: Text {
        id: label
        text: root.text
        font.family: installer.uiFont
        font.pixelSize: compact ? 12 : 13
        font.weight: Font.Medium
        color: root.enabled ? "#E4E4EC" : "#6E6E7A"
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    background: Rectangle {
        radius: root.pill ? height / 2 : 10
        color: !root.enabled ? "#1E1E25" : (root.down ? "#2E2E39" : (root.hovered ? "#2C2C36" : "#25252E"))
        border.width: 1
        border.color: root.hovered ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.09)
    }
}
