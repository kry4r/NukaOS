import QtQuick
import QtQuick.Controls

Button {
    id: root
    implicitHeight: 30
    implicitWidth: Math.max(96, label.implicitWidth + 28)
    hoverEnabled: true
    HoverHandler { cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }

    contentItem: Text {
        id: label
        text: root.text
        font.family: settingsBridge.uiFont
        font.pixelSize: 12
        font.weight: Font.DemiBold
        color: root.enabled ? "#0B0B0E" : "#6A6A78"
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    background: Rectangle {
        radius: 7
        color: !root.enabled ? "#2D2D38" : (root.down ? "#B89323" : (root.hovered ? "#E1BF4D" : "#D4AF37"))
        border.width: 1
        border.color: root.enabled ? "#E7C968" : "#353542"
    }
}
