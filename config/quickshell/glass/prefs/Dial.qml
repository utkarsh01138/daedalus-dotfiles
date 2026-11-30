import QtQuick
import qs

// macOS capsule horizontal slider + tabular numeric badge (replaces dot-ring dials).
Item {
    id: root

    property real value: 0
    property real from: 0
    property real to: 100
    property real step: 1
    property int n: 40
    property real size: 300
    property string label: ""
    property string unit: ""
    property bool live: false
    property real v: value
    property string text: `${Math.round(v)}${unit ? " " + unit : ""}`
    signal moved(real v)

    implicitWidth: size > 0 && size < 200 ? 250 : Math.max(240, size)
    implicitHeight: 34
    width: implicitWidth
    height: 34
    activeFocusOnTab: true

    function put(x) {
        const clamped = Math.max(from, Math.min(to, from + Math.round((x - from) / step) * step));
        if (Math.abs(clamped - v) < 0.0001) return;
        v = clamped;
        if (live) moved(clamped);
        else wait.restart();
    }

    onValueChanged: if (!area.pressed && !wait.running) v = value
    Timer { id: wait; interval: 220; onTriggered: if (!area.pressed && Math.abs(root.v - root.value) > 0.0001) root.moved(root.v) }

    Keys.onPressed: e => {
        if (e.key === Qt.Key_Left) put(v - step);
        else if (e.key === Qt.Key_Right) put(v + step);
        else return;
        e.accepted = true;
    }

    readonly property real frac: (to === from) ? 0 : Math.max(0, Math.min(1, (v - from) / (to - from)))

    Row {
        anchors.fill: parent
        spacing: 14

        Text {
            id: lblText
            visible: !!root.label
            width: visible ? (root.width < 270 ? implicitWidth : 140) : 0
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            font.family: Theme.ui
            font.pixelSize: 13
            font.weight: Font.Medium
            color: Theme.fg
            elide: Text.ElideRight
        }

        // Capsule slider track + white circular thumb
        Item {
            id: trackBox
            width: Math.max(80, parent.width - (root.label ? lblText.width + 14 : 0) - readout.width - 14)
            height: 24
            anchors.verticalCenter: parent.verticalCenter

            Rectangle {
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                height: 6
                radius: 3
                color: Theme.light ? Qt.rgba(0, 0, 0, 0.14) : Qt.rgba(255, 255, 255, 0.16)

                Rectangle {
                    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                    width: Math.max(6, parent.width * root.frac)
                    radius: 3
                    color: Theme.cyan
                }
            }

            Rectangle {
                id: thumb
                width: 16
                height: 16
                radius: 8
                x: Math.max(0, Math.min(trackBox.width - width, trackBox.width * root.frac - width / 2))
                anchors.verticalCenter: parent.verticalCenter
                color: "#FFFFFF"
                border.width: root.activeFocus ? 1.5 : 0.5
                border.color: root.activeFocus ? Theme.cyan : Qt.rgba(0, 0, 0, 0.25)
            }

            MouseArea {
                id: area
                anchors.fill: parent
                anchors.margins: -4
                cursorShape: Qt.PointingHandCursor
                preventStealing: true

                function applyPos(px) {
                    root.forceActiveFocus();
                    const f = Math.max(0, Math.min(1, px / Math.max(1, trackBox.width)));
                    root.put(root.from + f * (root.to - root.from));
                }

                onPressed: e => applyPos(e.x)
                onPositionChanged: e => { if (pressed) applyPos(e.x); }
                onReleased: {
                    wait.stop();
                    if (Math.abs(root.v - root.value) > 0.0001) root.moved(root.v);
                }
                onWheel: e => {
                    root.forceActiveFocus();
                    root.put(root.v + (e.angleDelta.y > 0 ? root.step : -root.step));
                }
            }
        }

        // Crisp tabular readout pill
        Rectangle {
            id: readout
            width: 68
            height: 24
            radius: 7
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.light ? Qt.rgba(0, 0, 0, 0.06) : Qt.rgba(255, 255, 255, 0.08)
            border.width: 1
            border.color: Theme.light ? Qt.rgba(0, 0, 0, 0.08) : Qt.rgba(255, 255, 255, 0.10)

            Text {
                anchors.centerIn: parent
                text: root.text
                font.family: Theme.mono
                font.pixelSize: 11
                font.weight: Font.Medium
                color: Theme.sub
            }
        }
    }
}
