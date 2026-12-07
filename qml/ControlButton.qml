import QtQuick
import org.kde.kirigami as Kirigami

Item {
    id: button

    property string iconName
    property int iconSize: 20
    property color iconColor: palette.windowText
    signal clicked()

    width: iconSize + 12
    height: iconSize + 12
    opacity: enabled ? 1 : 0.35
    scale: mouse.pressed ? 0.88 : mouse.containsMouse ? 1.08 : 1.0
    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    Behavior on opacity { NumberAnimation { duration: 160 } }

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: palette.windowText
        opacity: mouse.pressed ? 0.16 : mouse.containsMouse ? 0.09 : 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
    }

    Kirigami.Icon {
        anchors.centerIn: parent
        width: button.iconSize
        height: button.iconSize
        source: button.iconName
        color: button.iconColor
        Behavior on color { ColorAnimation { duration: 160 } }
        isMask: true
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: button.clicked()
    }
}
