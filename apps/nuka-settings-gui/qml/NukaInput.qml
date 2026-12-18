import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root
    property alias text: field.text
    property string placeholderText: ""
    property bool passwordMode: false
    property bool revealPassword: false
    property string leadingIcon: ""
    property bool monospace: false

    implicitHeight: 32
    radius: 7
    color: "#121218"
    border.width: field.activeFocus ? 1.5 : 1
    border.color: field.activeFocus ? "#D4AF37" : "#2A2A36"

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 8
        spacing: 7

        NukaIcon {
            visible: root.leadingIcon !== ""
            iconName: root.leadingIcon
            size: 14
            opacity: 0.8
        }

        TextInput {
            id: field
            Layout.fillWidth: true
            Layout.fillHeight: true
            verticalAlignment: TextInput.AlignVCenter
            color: "#F2F2F4"
            selectionColor: "#D4AF37"
            selectedTextColor: "#0B0B0E"
            font.family: root.monospace ? settingsBridge.monoFont : settingsBridge.uiFont
            font.pixelSize: root.monospace ? 11 : 12
            echoMode: (root.passwordMode && !root.revealPassword) ? TextInput.Password : TextInput.Normal
            clip: true

            Text {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                text: root.placeholderText
                color: "#666674"
                font: field.font
                visible: !field.text && !field.activeFocus
                elide: Text.ElideRight
            }
        }

        Item {
            visible: root.passwordMode
            Layout.preferredWidth: 22
            Layout.preferredHeight: 22

            NukaIcon {
                anchors.centerIn: parent
                iconName: root.revealPassword ? "eye-off" : "eye"
                size: 14
                opacity: 0.78
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.revealPassword = !root.revealPassword
            }
        }
    }
}
