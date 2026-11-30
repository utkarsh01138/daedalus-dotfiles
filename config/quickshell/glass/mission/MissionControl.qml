import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs
import qs.components

// Profile 4: glass — Mission Control / Exposé (macOS Sonoma / visionOS liquid frosted acrylic).
// Fullscreen overview grid of all active windows across all workspaces.
// Supports direct window focus, closing windows, workspace switching, and instant search filtering.
PanelWindow {
    id: root

    property bool open: false
    property string filterQuery: ""

    function toggle() {
        if (open) close();
        else show();
    }

    function show() {
        open = true;
        filterQuery = "";
        searchField.text = "";
        searchField.forceActiveFocus();
    }

    function close() {
        open = false;
        filterQuery = "";
    }

    // Dispatch focuswindow slightly after closing so Hyprland has released Exclusive keyboard focus from this overlay
    Timer {
        id: focusT
        property string addr: ""
        interval: 90
        onTriggered: {
            if (!addr) return;
            const hex = addr.startsWith("0x") ? addr : ("0x" + addr);
            Hyprland.dispatch(`hl.dsp.focus({ window = "address:${hex}" })`);
            addr = "";
        }
    }

    visible: t > 0
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "glass-mission"

    property real t: open ? 1 : 0
    Behavior on t { NumberAnimation { duration: Theme.t; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }

    function findWaylandToplevel(modelData) {
        if (!modelData) return null;
        const cls = ((modelData.lastIpcObject && modelData.lastIpcObject.class) ? modelData.lastIpcObject.class : "").toLowerCase();
        const title = (modelData.title ?? "").toLowerCase();
        const tls = ToplevelManager.toplevels.values;
        let match = tls.find(w => {
            const wApp = (w.appId ?? "").toLowerCase();
            const wTitle = (w.title ?? "").toLowerCase();
            const appMatches = wApp === cls || (wApp && cls.includes(wApp)) || (cls && wApp.includes(cls));
            const titleMatches = wTitle === title || (wTitle && title.includes(wTitle)) || (title && wTitle.includes(title));
            return appMatches && titleMatches;
        });
        if (match) return match;
        if (title) {
            match = tls.find(w => {
                const wTitle = (w.title ?? "").toLowerCase();
                return wTitle === title || (wTitle && title.includes(wTitle)) || (title && wTitle.includes(title));
            });
            if (match) return match;
        }
        if (cls) {
            match = tls.find(w => {
                const wApp = (w.appId ?? "").toLowerCase();
                return wApp === cls || (wApp && cls.includes(wApp));
            });
            if (match) return match;
        }
        return null;
    }

    function getAppIcon(cls) {
        return Quickshell.iconPath((cls || "application-x-executable").toLowerCase(), "application-x-executable");
    }

    // Active workspaces sorted by id (positive IDs only)
    readonly property var activeWorkspaces: {
        const ws = Hyprland.workspaces.values.filter(w => w.id > 0);
        return ws.sort((a, b) => a.id - b.id);
    }

    // Active windows across all workspaces, filtered by query
    readonly property var activeWindows: {
        const tops = Hyprland.toplevels.values.filter(t => {
            const cls = ((t.lastIpcObject && t.lastIpcObject.class) ? t.lastIpcObject.class : "").toLowerCase();
            const title = (t.title ?? "").toLowerCase();
            const wsId = (t.workspace && t.workspace.id) ? t.workspace.id : 0;
            if (wsId <= 0 || cls === "" || cls.includes("quickshell")) return false;
            if (!root.filterQuery) return true;
            const q = root.filterQuery.toLowerCase();
            return cls.includes(q) || title.includes(q);
        });

        // Sort by workspace, then title
        return tops.sort((a, b) => {
            const wa = (a.workspace && a.workspace.id) ? a.workspace.id : 99;
            const wb = (b.workspace && b.workspace.id) ? b.workspace.id : 99;
            if (wa !== wb) return wa - wb;
            return (a.title ?? "").localeCompare(b.title ?? "");
        });
    }

    // Frosted acrylic scrim backdrop (desktop and windows softly blurred beneath)
    Rectangle {
        id: scrim
        anchors.fill: parent
        color: Qt.rgba(13 / 255, 16 / 255, 23 / 255, 0.28 * root.t)
        opacity: root.t

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }

        // --- Compact Current Desktop Indicator ---
        Rectangle {
            id: topBar
            anchors { top: parent.top; topMargin: 18; horizontalCenter: parent.horizontalCenter }
            height: 36
            width: curWsRow.implicitWidth + 28
            radius: 18
            color: Theme.s1
            border.width: 1
            border.color: Theme.s3

            Row {
                id: curWsRow
                anchors.centerIn: parent
                spacing: 10

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    Rectangle {
                        width: 7
                        height: 7
                        radius: 3.5
                        color: Theme.cyan
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        readonly property int curId: (Hyprland.focusedMonitor && Hyprland.focusedMonitor.activeWorkspace) ? Hyprland.focusedMonitor.activeWorkspace.id : 1
                        text: `Desktop ${curId}`
                        font.family: Theme.ui
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: Theme.fg
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Rectangle {
                    width: 1
                    height: 12
                    color: Theme.s3
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.activeWorkspaces.length > 1
                }

                // Minimal workspace indicator dots (no repetitive "Desktop 1 Desktop 2..." pills)
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    visible: root.activeWorkspaces.length > 1

                    Repeater {
                        model: root.activeWorkspaces
                        Rectangle {
                            id: wsDot
                            required property var modelData
                            readonly property bool isCurrent: (Hyprland.focusedMonitor && Hyprland.focusedMonitor.activeWorkspace) ? (modelData.id === Hyprland.focusedMonitor.activeWorkspace.id) : false
                            width: isCurrent ? 14 : 6
                            height: 6
                            radius: 3
                            color: isCurrent ? Theme.cyan : (hovWsDot.containsMouse ? Theme.fg : Qt.rgba(1, 1, 1, 0.28))

                            Behavior on width { NumberAnimation { duration: 160 } }

                            MouseArea {
                                id: hovWsDot
                                anchors.fill: parent
                                anchors.margins: -4
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Hyprland.dispatch(`hl.dsp.focus({ workspace = "${wsDot.modelData.id}" })`)
                            }
                        }
                    }
                }
            }
        }

        // --- Center Window Grid ---
        Item {
            id: gridArea
            anchors {
                top: topBar.bottom
                topMargin: 24
                bottom: bottomBar.top
                bottomMargin: 16
                left: parent.left
                right: parent.right
                leftMargin: 40
                rightMargin: 40
            }

            // Dynamic column count and justified card sizing
            readonly property int gridCols: {
                const count = root.activeWindows.length;
                if (count <= 2) return Math.max(1, count);
                if (count <= 4) return 2;
                if (count <= 9) return 3;
                return 4;
            }
            readonly property real gridSpacing: 20
            readonly property real cardWidth: {
                const available = gridArea.width - (gridCols - 1) * gridSpacing;
                return Math.max(240, Math.floor(available / gridCols));
            }
            readonly property real cardHeight: {
                const count = root.activeWindows.length;
                if (count <= 4) return 260;
                if (count <= 8) return 230;
                return 210;
            }

            Flickable {
                id: flick
                anchors.fill: parent
                contentWidth: width
                contentHeight: grid.height + 20
                clip: true

                Grid {
                    id: grid
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Math.max(0, Math.floor((gridArea.height - height) / 2))
                    columns: gridArea.gridCols
                    spacing: gridArea.gridSpacing

                    Repeater {
                        model: root.activeWindows
                        Rectangle {
                            id: winCard
                            required property var modelData
                            required property int index

                            readonly property var waylandToplevel: root.findWaylandToplevel(modelData)

                            width: gridArea.cardWidth
                            height: gridArea.cardHeight
                            radius: 16
                            color: Theme.light ? Qt.rgba(1, 1, 1, 0.72) : Qt.rgba(20 / 255, 24 / 255, 34 / 255, 0.74)
                            border.width: hovWin.containsMouse ? 1.5 : 1
                            border.color: hovWin.containsMouse ? Theme.cyan : Theme.s3

                            scale: hovWin.containsMouse ? 1.025 : 1.0
                            Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutQuad } }
                            Behavior on border.color { ColorAnimation { duration: 180 } }

                            // Card Header: Traffic Light close + App icon + class + workspace badge
                            Rectangle {
                                id: cardHeader
                                z: 2
                                anchors { top: parent.top; left: parent.left; right: parent.right }
                                height: 38
                                radius: 16
                                color: Theme.light ? Qt.rgba(0, 0, 0, 0.04) : Qt.rgba(255, 255, 255, 0.04)

                                Row {
                                    anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                                    spacing: 8

                                    // Red traffic light close dot
                                    Rectangle {
                                        width: 12
                                        height: 12
                                        radius: 6
                                        color: Theme.red
                                        anchors.verticalCenter: parent.verticalCenter

                                        Text {
                                            anchors.centerIn: parent
                                            visible: hovCloseWin.containsMouse
                                            text: "\u{F00D}"
                                            font.family: Theme.nf
                                            font.pixelSize: 8
                                            color: Qt.rgba(0, 0, 0, 0.6)
                                        }

                                        MouseArea {
                                            id: hovCloseWin
                                            anchors.fill: parent
                                            anchors.margins: -4
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                const rawAddr = String((winCard.modelData.lastIpcObject && winCard.modelData.lastIpcObject.address) ? winCard.modelData.lastIpcObject.address : (winCard.modelData.address || ""));
                                                if (!rawAddr) return;
                                                const hex = rawAddr.startsWith("0x") ? rawAddr : ("0x" + rawAddr);
                                                Hyprland.dispatch(`hl.dsp.window.close({ window = "address:${hex}" })`);
                                            }
                                        }
                                    }

                                    // App Icon
                                    Image {
                                        width: 18
                                        height: 18
                                        source: root.getAppIcon(winCard.modelData.lastIpcObject ? winCard.modelData.lastIpcObject.class : "")
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                        anchors.verticalCenter: parent.verticalCenter
                                    }

                                    // App Name / Class
                                    Text {
                                        text: (winCard.modelData.lastIpcObject && winCard.modelData.lastIpcObject.class) ? winCard.modelData.lastIpcObject.class : "Window"
                                        font.family: Theme.ui
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        color: Theme.fg
                                        elide: Text.ElideRight
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                // Compact workspace number pill on the right
                                Rectangle {
                                    anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                    height: 20
                                    width: wsBadgeText.implicitWidth + 12
                                    radius: 10
                                    color: Theme.s2

                                    Text {
                                        id: wsBadgeText
                                        anchors.centerIn: parent
                                        text: String((winCard.modelData.workspace && winCard.modelData.workspace.id) ? winCard.modelData.workspace.id : 1)
                                        font.family: Theme.mono
                                        font.pixelSize: 9
                                        font.weight: Font.Bold
                                        color: Theme.sub
                                    }
                                }
                            }

                            // Card Body: Window Snapshot (or fallback if unavailable)
                            Rectangle {
                                id: snapContainer
                                anchors {
                                    top: cardHeader.bottom
                                    left: parent.left
                                    right: parent.right
                                    bottom: parent.bottom
                                    margins: 8
                                }
                                radius: 12
                                color: Qt.rgba(0, 0, 0, 0.35)
                                clip: true
                                border.width: 1
                                border.color: Qt.rgba(255, 255, 255, 0.06)

                                ScreencopyView {
                                    id: snapView
                                    anchors.fill: parent
                                    captureSource: winCard.waylandToplevel
                                    live: root.open
                                    paintCursor: false
                                    visible: hasContent
                                }

                                // Fallback display with app icon and title when no snapshot buffer is ready
                                Item {
                                    anchors.fill: parent
                                    visible: !snapView.hasContent

                                    Column {
                                        anchors.centerIn: parent
                                        width: parent.width - 24
                                        spacing: 8

                                        Image {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: 40
                                            height: 40
                                            source: root.getAppIcon(winCard.modelData.lastIpcObject ? winCard.modelData.lastIpcObject.class : "")
                                            fillMode: Image.PreserveAspectFit
                                            smooth: true
                                            opacity: 0.8
                                        }

                                        Text {
                                            width: parent.width
                                            text: winCard.modelData.title || (winCard.modelData.lastIpcObject ? winCard.modelData.lastIpcObject.class : "") || "Untitled"
                                            font.family: Theme.title
                                            font.pixelSize: 13
                                            font.weight: Font.Bold
                                            color: Theme.fg
                                            wrapMode: Text.Wrap
                                            maximumLineCount: 2
                                            elide: Text.ElideRight
                                            horizontalAlignment: Text.AlignHCenter
                                        }

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: "Click to focus"
                                            font.family: Theme.ui
                                            font.pixelSize: 10
                                            color: Theme.mute
                                        }
                                    }
                                }

                                // Translucent title banner at bottom of snapshot card
                                Rectangle {
                                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                                    height: 26
                                    color: Qt.rgba(13 / 255, 16 / 255, 23 / 255, 0.78)

                                    Text {
                                        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                                        verticalAlignment: Text.AlignVCenter
                                        text: winCard.modelData.title || (winCard.modelData.lastIpcObject ? winCard.modelData.lastIpcObject.class : "") || "Window"
                                        font.family: Theme.ui
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        color: "#FFFFFF"
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            MouseArea {
                                id: hovWin
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const rawAddr = String((winCard.modelData.lastIpcObject && winCard.modelData.lastIpcObject.address) ? winCard.modelData.lastIpcObject.address : (winCard.modelData.address || ""));
                                    if (rawAddr) {
                                        focusT.addr = rawAddr;
                                        focusT.restart();
                                    }
                                    root.close();
                                }
                            }
                        }
                    }
                }
            }

            // Empty state if no windows are open
            Column {
                anchors.centerIn: parent
                visible: root.activeWindows.length === 0
                spacing: 12

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "\u{F031E}"
                    font.family: Theme.nf
                    font.pixelSize: 42
                    color: Theme.mute
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "No open windows on this display"
                    font.family: Theme.title
                    font.pixelSize: 16
                    font.weight: Font.Bold
                    color: Theme.mute
                }
            }
        }

        // --- Bottom Helper & Search Strip ---
        Row {
            id: bottomBar
            anchors { bottom: parent.bottom; bottomMargin: 20; horizontalCenter: parent.horizontalCenter }
            spacing: 16

            // Search pill to filter windows
            Rectangle {
                width: 240
                height: 34
                radius: 17
                color: Theme.s1
                border.width: 1
                border.color: Theme.s3

                Row {
                    anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                    spacing: 8

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\u{F002}"
                        font.family: Theme.nf
                        font.pixelSize: 11
                        color: Theme.mute
                    }

                    TextInput {
                        id: searchField
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 24
                        font.family: Theme.ui
                        font.pixelSize: 12
                        color: Theme.fg
                        clip: true
                        onTextChanged: root.filterQuery = text

                        Text {
                            anchors.fill: parent
                            visible: !searchField.text
                            text: "Type to filter windows..."
                            font: parent.font
                            color: Theme.mute
                        }
                    }
                }
            }

            // Keyboard hints
            Rectangle {
                height: 34
                width: hintText.implicitWidth + 24
                radius: 17
                color: Theme.s1
                border.width: 1
                border.color: Theme.s3

                Text {
                    id: hintText
                    anchors.centerIn: parent
                    text: "↵ Click to focus · Esc to dismiss"
                    font.family: Theme.ui
                    font.pixelSize: 11
                    color: Theme.sub
                }
            }
        }
    }

    // Dismiss on Escape
    Shortcut {
        sequence: "Escape"
        enabled: root.open
        onActivated: root.close()
    }
}
