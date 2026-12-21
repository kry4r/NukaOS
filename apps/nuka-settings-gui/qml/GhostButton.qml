import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Button {
    id: root
    property string iconName: ""
    property bool compact: true
    property bool danger: false
    activeFocusOnTab: true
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
            color: !root.enabled
                   ? settingsBridge.textDisabled
                   : (root.danger ? settingsBridge.statusDanger : settingsBridge.textPrimary)
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }

        Item { Layout.fillWidth: true }
    }

    background: Rectangle {
        radius: 7
        color: !root.enabled
               ? settingsBridge.bgDisabled
               : (root.down
                  ? settingsBridge.bgPressed
                  : (root.hovered ? settingsBridge.bgHover : settingsBridge.bgSelected))
        border.width: 1
        border.color: root.danger
                      ? settingsBridge.statusDangerBorder
                      : (root.hovered ? settingsBridge.borderStrong : settingsBridge.borderSubtle)
    }
}
