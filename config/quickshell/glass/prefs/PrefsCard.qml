import QtQuick
import qs

// macOS System Settings inset-grouped card container.
Rectangle {
    id: root

    property string heading: ""
    property alias content: innerCol.data

    width: parent ? parent.width : 640
    implicitHeight: (heading ? headLbl.implicitHeight + 8 : 0) + cardBox.height
    color: "transparent"

    Text {
        id: headLbl
        visible: !!root.heading
        x: 6
        text: root.heading
        font.family: Theme.ui
        font.pixelSize: 12
        font.weight: Font.DemiBold
        color: Theme.sub
    }

    Rectangle {
        id: cardBox
        anchors.top: root.heading ? headLbl.bottom : parent.top
        anchors.topMargin: root.heading ? 8 : 0
        width: parent.width
        height: innerCol.implicitHeight + 8
        radius: 14
        color: Theme.light ? Qt.rgba(0, 0, 0, 0.035) : Qt.rgba(255, 255, 255, 0.05)
        border.width: 1
        border.color: Theme.light ? Qt.rgba(0, 0, 0, 0.08) : Qt.rgba(255, 255, 255, 0.09)
        clip: true

        Column {
            id: innerCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 4 }
        }
    }
}
