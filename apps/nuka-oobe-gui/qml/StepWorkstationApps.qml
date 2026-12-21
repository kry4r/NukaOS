import QtQuick
import QtQuick.Layouts

Item {
    id: root

    Column {
        width: 620
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        spacing: 18

        // Header Row
        Item {
            width: parent.width
            height: 34

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: oobeBridge.tr("apps_title", oobeBridge.langKey)
                color: oobeBridge.textPrimary
                font.family: oobeBridge.uiFont
                font.pixelSize: 21
                font.weight: Font.DemiBold
            }

            Rectangle {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: cntTxt.implicitWidth + 18
                height: 24
                radius: 12
                color: oobeBridge.bgPill
                border.width: 1
                border.color: oobeBridge.border

                Text {
                    id: cntTxt
                    anchors.centerIn: parent
                    text: oobeBridge.selectedPackCount + " / " + oobeBridge.workstationPacks.length
                    color: oobeBridge.textSecondary
                    font.family: oobeBridge.monoFont
                    font.pixelSize: 11
                }
            }
        }

        // 2x2 Architectural Workstation Pack Cards (crisp SVG icons, ZERO gray descriptions)
        Grid {
            width: parent.width
            columns: 2
            columnSpacing: 14
            rowSpacing: 14

            Repeater {
                model: oobeBridge.workstationPacks
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool picked: Boolean(modelData.selected)
                    width: 303
                    height: 118
                    radius: 10
                    color: picked ? (oobeBridge.isDark ? oobeBridge.bgSurface : oobeBridge.bgSelected) : oobeBridge.bgSurface
                    border.width: picked ? 1.5 : 1
                    border.color: picked ? oobeBridge.gold : (cardMa.containsMouse ? oobeBridge.borderHover : oobeBridge.border)

                    MouseArea {
                        id: cardMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: oobeBridge.toggleWorkstationPack(modelData.id, !picked)
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 16
                        spacing: 0

                        RowLayout {
                            Layout.fillWidth: true

                            // 36x36 flat SVG icon tile
                            Rectangle {
                                Layout.preferredWidth: 36
                                Layout.preferredHeight: 36
                                radius: 9
                                color: oobeBridge.bgPill
                                border.width: 1
                                border.color: oobeBridge.border

                                Image {
                                    anchors.centerIn: parent
                                    width: 18; height: 18
                                    sourceSize: Qt.size(36, 36)
                                    source: oobeBridge.iconUrl(modelData.icon || "flatpak", oobeBridge.themeKey)
                                    smooth: true
                                }
                            }

                            Item { Layout.fillWidth: true }

                            NukaSwitch {
                                checked: picked
                                onToggled: oobeBridge.toggleWorkstationPack(modelData.id, checked)
                            }
                        }

                        Item { Layout.fillHeight: true }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                Layout.fillWidth: true
                                text: oobeBridge.isZh ? modelData.title_zh : modelData.title
                                color: oobeBridge.textPrimary
                                font.family: oobeBridge.uiFont
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            Rectangle {
                                implicitWidth: tagLbl.implicitWidth + 12
                                implicitHeight: 20
                                radius: 5
                                color: oobeBridge.bgKeycap
                                border.width: 1
                                border.color: oobeBridge.border

                                Text {
                                    id: tagLbl
                                    anchors.centerIn: parent
                                    text: modelData.tag || ""
                                    color: oobeBridge.textSecondary
                                    font.family: oobeBridge.monoFont
                                    font.pixelSize: 10
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
