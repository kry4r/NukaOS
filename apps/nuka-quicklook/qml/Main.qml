import QtQuick
import QtQuick.Controls

ApplicationWindow {
    id: win
    visible: true
    width: 780
    height: 520
    minimumWidth: 780
    minimumHeight: 520
    maximumWidth: 780
    maximumHeight: 520
    title: "nuka-quicklook"
    flags: Qt.Window | Qt.FramelessWindowHint
    color: "transparent"

    // Close immediately on Space or Escape
    Shortcut {
        sequence: "Space"
        onActivated: ql.closeWindow()
    }
    Shortcut {
        sequence: "Escape"
        onActivated: ql.closeWindow()
    }
    Shortcut {
        sequence: "Left"
        enabled: ql.previewMode === "pdf"
        onActivated: ql.pdfPrevPage()
    }
    Shortcut {
        sequence: "Right"
        enabled: ql.previewMode === "pdf"
        onActivated: ql.pdfNextPage()
    }

    QuickLookCard {
        anchors.fill: parent
        onDragRequested: win.startSystemMove()
    }
}
