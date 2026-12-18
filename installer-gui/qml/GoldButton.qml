import QtQuick
import QtQuick.Controls

Button {
    id: control
    implicitHeight: 44
    implicitWidth: Math.max(150, label.implicitWidth + 44)
    hoverEnabled: true

    contentItem: Text {
        id: label
        text: control.text
        font.family: "Inter"
        font.pixelSize: 14
        font.weight: Font.DemiBold
        font.letterSpacing: 0.4
        color: control.enabled ? "#08080A" : "#5A5A66"
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    background: Rectangle {
        radius: 10
        opacity: control.enabled ? (control.down ? 0.85 : 1.0) : 0.4
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: control.hovered ? "#C99F28" : "#B88E1E" }
            GradientStop { position: 0.52; color: control.hovered ? "#F0D57C" : "#E4C45E" }
            GradientStop { position: 1.0; color: control.hovered ? "#FFF0BC" : "#F7E5A8" }
        }
        border.width: 1
        border.color: "#F7E5A8"
        Behavior on opacity { NumberAnimation { duration: 140 } }
    }
}
