import QtQuick

Item {
    property string iconName: ""
    property int size: 15

    implicitWidth: size
    implicitHeight: size
    width: size
    height: size

    Image {
        anchors.fill: parent
        source: {
            var _ = settingsBridge.themeRevision
            return parent.iconName ? settingsBridge.iconUrl(parent.iconName) : ""
        }
        sourceSize: Qt.size(parent.size * 2, parent.size * 2)
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
    }
}
