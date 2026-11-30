import QtQuick
import qs

// macOS / iOS capsule toggle switch for System Settings rows.
Rectangle {
    id: root

    property bool on: false
    property string text: ""
    signal flip

    implicitWidth: 42
    implicitHeight: 24
    width: implicitWidth
    height: implicitHeight
    radius: 12
    color: root.on
        ? Theme.cyan
        : (hov.containsMouse
            ? (Theme.light ? Qt.rgba(0, 0, 0, 0.22) : Qt.rgba(255, 255, 255, 0.24))
            : (Theme.light ? Qt.rgba(0, 0, 0, 0.16) : Qt.rgba(255, 255, 255, 0.16)))
    border.width: root.activeFocus ? 1.5 : 0
    border.color: Theme.fg
    activeFocusOnTab: true

    Behavior on color { ColorAnimation { duration: 150 } }

    Keys.onPressed: e => {
        if (e.key === Qt.Key_Space || e.key === Qt.Key_Return || e.key === Qt.Key_Enter) root.flip();
        else if (e.key === Qt.Key_Left || e.key === Qt.Key_Right) {
            if (root.on !== (e.key === Qt.Key_Right)) root.flip();
        } else return;
        e.accepted = true;
    }

    Rectangle {
        id: knob
        y: 3
        x: root.on ? (root.width - width - 3) : 3
        width: 18
        height: 18
        radius: 9
        color: "#FFFFFF"
        border.width: 0.5
        border.color: Qt.rgba(0, 0, 0, 0.22)

        Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.16, 1.0, 0.3, 1.0] } }
    }

    MouseArea {
        id: hov
        anchors.fill: parent
        anchors.margins: -4
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.flip()
    }
}
