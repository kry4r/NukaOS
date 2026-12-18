import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root
    property var options: []   // Array of { label: "...", value: "..." }
    property string currentValue: ""
    signal selected(string value)

    implicitWidth: Math.max(168, pillRow.implicitWidth + 28)
    implicitHeight: 34

    function currentLabel() {
        for (var i = 0; i < options.length; i++) {
            if (options[i].value === currentValue) return options[i].label
        }
        return currentValue
    }

    Rectangle {
        id: trigger
        anchors.fill: parent
        radius: 10
        color: triggerArea.containsMouse || menuPopup.opened ? "#2C2C36" : "#25252E"
        border.width: 1
        border.color: menuPopup.opened ? "#D4AF37" : Qt.rgba(1, 1, 1, 0.09)

        RowLayout {
            id: pillRow
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 10
            spacing: 8

            Text {
                Layout.fillWidth: true
                text: root.currentLabel()
                color: "#EBEBF0"
                font.family: installer.uiFont
                font.pixelSize: 12
                font.weight: Font.Medium
                elide: Text.ElideRight
            }

            NukaIcon {
                iconName: "chevron-down"
                size: 14
                opacity: 0.75
            }
        }

        MouseArea {
            id: triggerArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: menuPopup.opened ? menuPopup.close() : menuPopup.open()
        }
    }

    Popup {
        id: menuPopup
        y: trigger.height + 6
        x: trigger.width - width
        width: Math.max(trigger.width, 210)
        padding: 6
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent

        background: Rectangle {
            radius: 12
            color: "#1B1B22"
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.12)
        }

        contentItem: ColumnLayout {
            spacing: 2

            Repeater {
                model: root.options
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool isCurrent: modelData.value === root.currentValue
                    Layout.fillWidth: true
                    height: 34
                    radius: 8
                    color: optArea.containsMouse ? "#282833" : (isCurrent ? Qt.rgba(0.831, 0.686, 0.216, 0.12) : "transparent")

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: modelData.label
                            color: isCurrent ? "#F5E2A4" : "#E4E4EC"
                            font.family: installer.uiFont
                            font.pixelSize: 12
                            font.weight: isCurrent ? Font.DemiBold : Font.Normal
                            elide: Text.ElideRight
                        }

                        NukaIcon {
                            visible: isCurrent
                            iconName: "check-green"
                            size: 14
                        }
                    }

                    MouseArea {
                        id: optArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.currentValue = modelData.value
                            root.selected(modelData.value)
                            menuPopup.close()
                        }
                    }
                }
            }
        }
    }
}
