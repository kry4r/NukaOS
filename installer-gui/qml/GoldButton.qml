import QtQuick
import QtQuick.Controls

Button {
    id: root
    property bool pill: false
    implicitHeight: 38
    implicitWidth: Math.max(114, label.implicitWidth + 36)
    hoverEnabled: true
    HoverHandler { cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }

    contentItem: Text {
        id: label
        text: root.text
        font.family: installer.uiFont
        font.pixelSize: 13
        font.weight: Font.DemiBold
        color: root.enabled ? "#0B0B0E" : "#6E6E7A"
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    background: Rectangle {
        radius: root.pill ? height / 2 : 10
        opacity: root.enabled ? 1.0 : 0.45
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop {
                position: 0.0
                color: !root.enabled ? "#363640" : (root.down ? "#B48C1F" : (root.hovered ? "#D4AC38" : "#C69E2B"))
            }
            GradientStop {
                position: 1.0
                color: !root.enabled ? "#363640" : (root.down ? "#D4B24B" : (root.hovered ? "#EED171" : "#E3C25A"))
            }
        }
        border.width: 1
        border.color: root.enabled ? Qt.rgba(0.97, 0.90, 0.66, 0.45) : Qt.rgba(1, 1, 1, 0.08)
    }
}
