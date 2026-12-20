import QtQuick
import QtQuick.Layouts

Rectangle {
    id: pill
    width: 454
    height: 48
    radius: 14
    color: shot.pal.glassBg
    border.width: 1
    border.color: shot.pal.specularBorder

    // Subtle top specular glint
    Rectangle {
        anchors.top: parent.top
        anchors.topMargin: 1
        anchors.left: parent.left
        anchors.leftMargin: 16
        anchors.right: parent.right
        anchors.rightMargin: 16
        height: 1
        color: shot.pal.innerGlint
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 7
        anchors.rightMargin: 7
        spacing: 4

        // 1. Copy
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 34

            Rectangle {
                anchors.fill: parent
                radius: 9
                color: copyMa.containsMouse ? shot.pal.btnHover : "transparent"
            }

            Row {
                anchors.centerIn: parent
                spacing: 6

                Image {
                    width: 14
                    height: 14
                    sourceSize.width: 14
                    sourceSize.height: 14
                    anchors.verticalCenter: parent.verticalCenter
                    source: shot.iconUrl("copy", shot.themeKey)
                }

                Text {
                    text: shot.tr("copy", shot.langKey)
                    color: shot.pal.textPrimary
                    font.family: shot.uiFont
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            MouseArea {
                id: copyMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: shot.copyImage()
            }
        }

        // Hairline divider 1
        Rectangle {
            Layout.preferredWidth: 1
            Layout.preferredHeight: 20
            color: shot.pal.divider
        }

        // 2. Annotate
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 34

            Rectangle {
                anchors.fill: parent
                radius: 9
                color: annMa.containsMouse ? shot.pal.btnHover : "transparent"
            }

            Row {
                anchors.centerIn: parent
                spacing: 6

                Image {
                    width: 14
                    height: 14
                    sourceSize.width: 14
                    sourceSize.height: 14
                    anchors.verticalCenter: parent.verticalCenter
                    source: shot.iconUrl("annotate", shot.themeKey)
                }

                Text {
                    text: shot.tr("annotate", shot.langKey)
                    color: shot.pal.textPrimary
                    font.family: shot.uiFont
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            MouseArea {
                id: annMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: shot.annotateImage()
            }
        }

        // Hairline divider 2
        Rectangle {
            Layout.preferredWidth: 1
            Layout.preferredHeight: 20
            color: shot.pal.divider
        }

        // 3. OCR Text
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 34

            Rectangle {
                anchors.fill: parent
                radius: 9
                color: ocrMa.containsMouse ? shot.pal.btnHover : "transparent"
            }

            Row {
                anchors.centerIn: parent
                spacing: 6

                Image {
                    width: 14
                    height: 14
                    sourceSize.width: 14
                    sourceSize.height: 14
                    anchors.verticalCenter: parent.verticalCenter
                    source: shot.iconUrl("ocr", shot.themeKey)
                }

                Text {
                    text: shot.tr("ocr", shot.langKey)
                    color: shot.pal.textPrimary
                    font.family: shot.uiFont
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            MouseArea {
                id: ocrMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: shot.ocrText()
            }
        }

        // Hairline divider 3
        Rectangle {
            Layout.preferredWidth: 1
            Layout.preferredHeight: 20
            color: shot.pal.divider
        }

        // 4. Record Region (`nuka-capture record toggle region`)
        Item {
            Layout.preferredWidth: 62
            Layout.preferredHeight: 34

            Rectangle {
                anchors.fill: parent
                radius: 9
                color: recMa.containsMouse ? shot.pal.btnHover : "transparent"
            }

            Row {
                anchors.centerIn: parent
                spacing: 5

                Image {
                    width: 14
                    height: 14
                    sourceSize.width: 14
                    sourceSize.height: 14
                    anchors.verticalCenter: parent.verticalCenter
                    source: shot.iconUrl("record", shot.themeKey)
                }

                Text {
                    text: shot.tr("record", shot.langKey)
                    color: shot.pal.textPrimary
                    font.family: shot.uiFont
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            MouseArea {
                id: recMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: shot.recordRegion()
            }
        }

        // Hairline divider 4
        Rectangle {
            Layout.preferredWidth: 1
            Layout.preferredHeight: 20
            color: shot.pal.divider
        }

        // 5. High-contrast Ask AI pill button
        Rectangle {
            Layout.preferredWidth: Math.max(82, aiBtnRow.implicitWidth + 20)
            Layout.preferredHeight: 32
            radius: 9
            border.width: 1
            border.color: shot.pal.goldBtnBorder

            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop {
                    position: 0.0
                    color: aiMa.containsMouse ? shot.pal.goldBtnHoverStart : shot.pal.goldBtnStart
                }
                GradientStop {
                    position: 1.0
                    color: aiMa.containsMouse ? shot.pal.goldBtnHoverEnd : shot.pal.goldBtnEnd
                }
            }

            Row {
                id: aiBtnRow
                anchors.centerIn: parent
                spacing: 5

                Image {
                    width: 13
                    height: 13
                    sourceSize.width: 13
                    sourceSize.height: 13
                    anchors.verticalCenter: parent.verticalCenter
                    source: shot.iconUrl("sparkle", shot.themeKey)
                }

                Text {
                    text: shot.tr("ask_ai", shot.langKey)
                    color: shot.pal.goldBtnFg
                    font.family: shot.uiFont
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            MouseArea {
                id: aiMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: shot.askAi()
            }
        }
    }
}
