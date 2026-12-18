import QtQuick
import QtQuick.Controls

ApplicationWindow {
    id: win
    visible: true
    width: 390
    height: 48
    minimumWidth: 390
    minimumHeight: 48
    maximumWidth: 390
    maximumHeight: 48
    title: "nuka-shot-bar"
    flags: Qt.Window | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    color: "transparent"

    Shortcut {
        sequence: "Escape"
        onActivated: shot.closeWindow()
    }
    Shortcut {
        sequence: "C"
        onActivated: shot.copyImage()
    }
    Shortcut {
        sequence: "A"
        onActivated: shot.annotateImage()
    }
    Shortcut {
        sequence: "O"
        onActivated: shot.ocrText()
    }
    Shortcut {
        sequence: "Return"
        onActivated: shot.askAi()
    }

    ShotBarPill {
        anchors.fill: parent
    }
}
