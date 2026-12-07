import QtQuick

// Content of one of the island's states: fades and settles gently in when shown, out when not.
Item {
    id: slide
    property bool shown
    anchors.fill: parent
    clip: true
    opacity: shown ? 1 : 0
    visible: opacity > 0
    scale: shown ? 1.0 : 0.96
    // Old content leaves cleanly and the new one glides smoothly in without overlap.
    Behavior on opacity {
        SequentialAnimation {
            PauseAnimation { duration: slide.shown ? 70 : 0 }
            NumberAnimation {
                duration: slide.shown ? 250 : 140
                easing.type: slide.shown ? Easing.OutCubic : Easing.OutQuad
            }
        }
    }
    Behavior on scale {
        NumberAnimation {
            duration: slide.shown ? 320 : 150
            easing.type: slide.shown ? Easing.BezierSpline : Easing.OutQuad
            easing.bezierCurve: [0.22, 0.96, 0.36, 1.0, 1.0, 1.0]
        }
    }
    transform: Translate {
        y: slide.shown ? 0 : -3
        Behavior on y {
            NumberAnimation {
                duration: slide.shown ? 300 : 150
                easing.type: slide.shown ? Easing.OutCubic : Easing.OutQuad
            }
        }
    }
}
