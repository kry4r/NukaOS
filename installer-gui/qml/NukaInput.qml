import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root
    property alias text: field.text
    property string placeholderText: ""
    property bool passwordMode: false
    property bool revealPassword: false
    property string leadingIcon: ""
    property string trailingIcon: ""
    property bool monospace: false

    implicitHeight: 40
    radius: 10
    color: "#15151A"
    border.width: field.activeFocus ? 1.5 : 1
    border.color: field.activeFocus ? "#D4AF37" : Qt.rgba(1, 1, 1, 0.09)

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 10
        spacing: 8

        NukaIcon {
            visible: root.leadingIcon !== ""
            iconName: root.leadingIcon
            size: 16
            opacity: 0.78
        }

        TextInput {
            id: field
            Layout.fillWidth: true
            Layout.fillHeight: true
            verticalAlignment: TextInput.AlignVCenter
            color: "#F2F2F4"
            selectionColor: "#D4AF37"
            selectedTextColor: "#0B0B0E"
            font.family: root.monospace ? installer.monoFont : installer.uiFont
            font.pixelSize: 13
            echoMode: (root.passwordMode && !root.revealPassword) ? TextInput.Password : TextInput.Normal
            clip: true

            Text {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                text: root.placeholderText
                color: "#686876"
                font: field.font
                visible: !field.text && !field.activeFocus
                elide: Text.ElideRight
            }
        }

        MouseArea {
            visible: root.passwordMode && root.trailingIcon === ""
            Layout.preferredWidth: 24
            Layout.preferredHeight: 24
            cursorShape: Qt.PointingHandCursor
            onClicked: root.revealPassword = !root.revealPassword

            NukaIcon {
                anchors.centerIn: parent
                iconName: root.revealPassword ? "eye-off" : "eye"
                size: 16
                opacity: 0.72
            }
        }

        NukaIcon {
            visible: root.trailingIcon !== ""
            iconName: root.trailingIcon
            size: 16
        }
    }
}
