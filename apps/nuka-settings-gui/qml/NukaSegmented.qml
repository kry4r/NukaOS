import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root
    property var options: [] // Array of { label: "...", value: "..." }
    property string currentValue: ""
    property int itemPaddingH: 11
    signal selected(string value)

    implicitHeight: 28
    implicitWidth: row.implicitWidth + 6
    radius: 7
    color: "#111117"
    border.width: 1
    border.color: "#262630"

    RowLayout {
        id: row
        anchors.fill: parent
        anchors.margins: 3
        spacing: 2

        Repeater {
            model: root.options
            delegate: Item {
                required property var modelData
                readonly property bool active: String(modelData.value) === String(root.currentValue)
                Layout.fillHeight: true
                implicitWidth: segLabel.implicitWidth + root.itemPaddingH * 2

                Rectangle {
                    anchors.fill: parent
                    radius: 5
                    color: active ? "#272734" : (segMouse.containsMouse ? "#1B1B24" : "transparent")
                    border.width: active ? 1 : 0
                    border.color: active ? "#353545" : "transparent"
                }

                Text {
                    id: segLabel
                    anchors.centerIn: parent
                    text: modelData.label
                    color: active ? "#F2F2F4" : "#8E8E9E"
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 11
                    font.weight: active ? Font.DemiBold : Font.Medium
                }

                MouseArea {
                    id: segMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.currentValue = String(modelData.value)
                        root.selected(String(modelData.value))
                    }
                }
            }
        }
    }
}
