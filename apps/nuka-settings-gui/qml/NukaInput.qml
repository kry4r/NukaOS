import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root
    property string text: ""
    property string placeholderText: ""
    property bool passwordMode: false
    property bool revealPassword: false
    property string leadingIcon: ""
    property bool monospace: false
    readonly property string inputText: field.text
    signal textEdited(string text)
    function clearInput() {
        field.text = ""
        root.text = ""
    }

    onTextChanged: {
        if (field.text !== root.text) {
            field.text = root.text
        }
    }

    implicitHeight: 32
    radius: 7
    color: settingsBridge.bgInput
    border.width: field.activeFocus ? 1.5 : 1
    border.color: field.activeFocus ? settingsBridge.goldPrimary : settingsBridge.borderSubtle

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
            text: root.text
            Layout.fillWidth: true
            Layout.fillHeight: true
            verticalAlignment: TextInput.AlignVCenter
            color: settingsBridge.textPrimary
            selectionColor: settingsBridge.goldPrimary
            selectedTextColor: settingsBridge.goldFg
            font.family: root.monospace ? settingsBridge.monoFont : settingsBridge.uiFont
            font.pixelSize: root.monospace ? 11 : 12
            echoMode: (root.passwordMode && !root.revealPassword) ? TextInput.Password : TextInput.Normal
            clip: true
            onTextEdited: root.textEdited(field.text)

            Text {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                text: root.placeholderText
                color: settingsBridge.textMuted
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
