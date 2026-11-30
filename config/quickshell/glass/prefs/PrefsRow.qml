import QtQuick
import qs

// Individual settings row inside a PrefsCard (title, optional subtitle, right-aligned control slot, optional hairline divider).
Item {
    id: root

    property string title: ""
    property string subtitle: ""
    property bool divider: true
    property alias control: slot.data

    width: parent ? parent.width : 600
    height: Math.max(46, textCol.implicitHeight + 18, slot.implicitHeight + 16)

    Column {
        id: textCol
        anchors { left: parent.left; leftMargin: 14; right: slot.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
        spacing: 2

        Text {
            width: parent.width
            text: root.title
            font.family: Theme.ui
            font.pixelSize: 13
            font.weight: Font.Medium
            color: Theme.fg
            elide: Text.ElideRight
        }

        Text {
            visible: !!root.subtitle
            width: parent.width
            text: root.subtitle
            font.family: Theme.ui
            font.pixelSize: 11
            color: Theme.mute
            wrapMode: Text.WordWrap
        }
    }

    Row {
        id: slot
        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
        spacing: 10
    }

    Rectangle {
        visible: root.divider
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 14; rightMargin: 14 }
        height: 1
        color: Theme.light ? Qt.rgba(0, 0, 0, 0.06) : Qt.rgba(255, 255, 255, 0.07)
    }
}
