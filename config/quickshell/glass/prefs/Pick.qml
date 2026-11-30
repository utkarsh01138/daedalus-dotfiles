import QtQuick
import qs

// macOS segmented control pill bar.
Row {
    id: root

    property var opts: []
    property int cur: 0
    property string label: ""
    property real seg: 0
    signal picked(int i)

    spacing: 12
    height: 30

    Text {
        visible: !!root.label
        anchors.verticalCenter: parent.verticalCenter
        text: root.label
        font.family: Theme.ui
        font.pixelSize: 13
        font.weight: Font.Medium
        color: Theme.fg
    }

    Rectangle {
        id: bar
        height: 30
        width: segRow.implicitWidth + 6
        radius: 9
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.light ? Qt.rgba(0, 0, 0, 0.06) : Qt.rgba(255, 255, 255, 0.08)
        border.width: 1
        border.color: Theme.light ? Qt.rgba(0, 0, 0, 0.08) : Qt.rgba(255, 255, 255, 0.10)

        activeFocusOnTab: true
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Left && root.opts.length) root.picked((root.cur - 1 + root.opts.length) % root.opts.length);
            else if ((e.key === Qt.Key_Right || e.key === Qt.Key_Space) && root.opts.length) root.picked((root.cur + 1) % root.opts.length);
            else return;
            e.accepted = true;
        }

        Row {
            id: segRow
            anchors.centerIn: parent
            spacing: 2

            Repeater {
                model: root.opts

                Rectangle {
                    id: pill
                    required property string modelData
                    required property int index
                    readonly property bool active: index === root.cur

                    height: 24
                    width: root.seg > 0 ? Math.max(44, root.seg) : Math.max(52, lbl.implicitWidth + 20)
                    radius: 7
                    color: pill.active
                        ? (Theme.light ? "#FFFFFF" : Qt.rgba(255, 255, 255, 0.16))
                        : (hov.containsMouse ? (Theme.light ? Qt.rgba(0, 0, 0, 0.04) : Qt.rgba(255, 255, 255, 0.06)) : "transparent")
                    border.width: pill.active ? 1 : 0
                    border.color: Theme.light ? Qt.rgba(0, 0, 0, 0.10) : Qt.rgba(255, 255, 255, 0.18)

                    Behavior on color { ColorAnimation { duration: 140 } }

                    Text {
                        id: lbl
                        anchors.centerIn: parent
                        text: pill.modelData
                        font.family: Theme.ui
                        font.pixelSize: 11
                        font.weight: pill.active ? Font.DemiBold : Font.Medium
                        color: pill.active ? Theme.fg : Theme.sub
                    }

                    MouseArea {
                        id: hov
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            bar.forceActiveFocus();
                            root.picked(pill.index);
                        }
                    }
                }
            }
        }
    }
}
