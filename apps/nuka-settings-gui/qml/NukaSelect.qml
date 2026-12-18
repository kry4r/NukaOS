import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root
    property var options: [] // Array of { label: "...", value: "..." }
    property string currentValue: ""
    property bool monospace: false
    property int fontSize: 11
    signal selected(string value)

    implicitWidth: Math.max(138, pillRow.implicitWidth + 24)
    implicitHeight: 28

    function currentLabel() {
        for (var i = 0; i < options.length; i++) {
            if (String(options[i].value) === String(currentValue)) {
                return options[i].label
            }
        }
        return currentValue
    }

    Rectangle {
        id: trigger
        anchors.fill: parent
        radius: 7
        color: triggerArea.containsMouse || menuPopup.opened ? "#22222E" : "#1A1A23"
        border.width: 1
        border.color: menuPopup.opened ? "#D4AF37" : (triggerArea.containsMouse ? "#353544" : "#2A2A36")

        RowLayout {
            id: pillRow
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 8
            spacing: 6

            Text {
                Layout.fillWidth: true
                text: root.currentLabel()
                color: "#E8E8F0"
                font.family: root.monospace ? settingsBridge.monoFont : settingsBridge.uiFont
                font.pixelSize: root.fontSize
                font.weight: Font.Medium
                elide: Text.ElideRight
            }

            NukaIcon {
                iconName: "chevron-down"
                size: 13
                opacity: 0.78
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
        y: trigger.height + 4
        x: Math.min(0, trigger.width - width)
        width: Math.max(trigger.width, 212)
        padding: 5
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent

        background: Rectangle {
            radius: 9
            color: "#181820"
            border.width: 1
            border.color: "#323242"
        }

        contentItem: Flickable {
            id: menuFlick
            implicitWidth: Math.max(trigger.width - 10, 202)
            implicitHeight: Math.min(260, optionsCol.implicitHeight)
            contentWidth: width
            contentHeight: optionsCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: optionsCol
                width: menuFlick.width
                spacing: 2

                Repeater {
                    model: root.options
                    delegate: Item {
                        required property var modelData
                        readonly property bool isCurrent: String(modelData.value) === String(root.currentValue)
                        Layout.fillWidth: true
                        implicitHeight: 30

                        Rectangle {
                            anchors.fill: parent
                            radius: 6
                            color: optArea.containsMouse ? "#252532" : (isCurrent ? "#221E15" : "transparent")
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 9
                            anchors.rightMargin: 9
                            spacing: 6

                            Text {
                                Layout.fillWidth: true
                                text: modelData.label
                                color: isCurrent ? "#ECD078" : "#DCDCE6"
                                font.family: root.monospace ? settingsBridge.monoFont : settingsBridge.uiFont
                                font.pixelSize: 11
                                font.weight: isCurrent ? Font.DemiBold : Font.Normal
                                elide: Text.ElideRight
                            }

                            NukaIcon {
                                visible: isCurrent
                                iconName: "check-gold"
                                size: 13
                            }
                        }

                        MouseArea {
                            id: optArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.currentValue = String(modelData.value)
                                root.selected(String(modelData.value))
                                menuPopup.close()
                            }
                        }
                    }
                }
            }
        }
    }
}
