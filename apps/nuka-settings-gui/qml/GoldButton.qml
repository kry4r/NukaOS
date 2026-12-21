import QtQuick
import QtQuick.Controls

Button {
    id: root
    activeFocusOnTab: true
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
        color: root.enabled ? settingsBridge.ctaFg : settingsBridge.textDisabled
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    background: Rectangle {
        radius: 7
        color: !root.enabled
               ? settingsBridge.bgDisabled
               : (root.down
                  ? settingsBridge.ctaPressed
                  : (root.hovered ? settingsBridge.ctaHover : settingsBridge.ctaBg))
        border.width: 1
        border.color: root.enabled ? settingsBridge.ctaBorder : settingsBridge.borderSubtle
    }
}
