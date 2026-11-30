import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.UPower
import Quickshell.Wayland
import qs
import qs.components
import qs.services
import qs.settings

// Floating macOS System Settings window (Super+I):
// Smoked Charcoal / Milk Glass split-pane layout with categorized sidebar search,
// live interactive previews, inset-grouped setting cards, capsule switches, and sliders.
Scope {
    id: root

    property int sel: 0
    property string searchQuery: ""
    property bool shown: false
    property real t: shown ? 1 : 0

    signal wallRequested

    readonly property var r: Rules.store
    readonly property var bat: UPower.displayDevice
    readonly property var names: Quickshell.screens.map(s => s.name)
    property string pickMon: ""
    readonly property string mon: names.includes(pickMon) ? pickMon : (names[0] || "")
    readonly property bool multi: names.length > 1

    readonly property color panelBg: Theme.light
        ? Qt.rgba(244 / 255, 246 / 255, 252 / 255, 0.84)
        : Qt.rgba(20 / 255, 22 / 255, 28 / 255, 0.72)
    readonly property color sidebarBg: Theme.light
        ? Qt.rgba(0, 0, 0, 0.035)
        : Qt.rgba(0, 0, 0, 0.24)
    readonly property color cardBorder: Theme.light
        ? Qt.rgba(0, 0, 0, 0.12)
        : Qt.rgba(255, 255, 255, 0.16)
    readonly property color hairline: Theme.light
        ? Qt.rgba(0, 0, 0, 0.08)
        : Qt.rgba(255, 255, 255, 0.10)

    readonly property var categories: [
        { group: "Personalize", id: 0, title: "Appearance", icon: "\u{F03E}", tags: "theme dark light mode wallpaper opacity glass clock 24 hour greeting name" },
        { group: "Personalize", id: 1, title: "Bar & Controls", icon: "\u{F0128}", tags: "menu bar window title status tray control center squircle caffeine media focus weather fx" },
        { group: "Workspace", id: 2, title: "Windows & Motion", icon: "\u{F0504}", tags: "windows gaps in out border rounding corners blur shadow animations motion game hyprland" },
        { group: "Workspace", id: 3, title: "Hot Corners", icon: "\u{F030C}", tags: "hot corners screen edge mouse trigger mission control quick note spotlight lock screenshot" },
        { group: "Hardware", id: 4, title: "Displays", icon: "\u{F0379}", tags: "displays monitor arrangement resolution scale refresh rate hz brightness night light warmth" },
        { group: "Hardware", id: 5, title: "Sound", icon: "\u{F057E}", tags: "sound audio volume speaker headphones output input microphone mute pipewire" },
        { group: "Hardware", id: 6, title: "Battery & Power", icon: "\u{F0079}", tags: "battery power profile saver balanced performance ultra charging" },
        { group: "Hardware", id: 7, title: "Keyboard & Trackpad", icon: "\u{F030C}", tags: "keyboard repeat delay rate touchpad natural scroll tap click pointer speed flat accel layout" },
        { group: "System", id: 8, title: "Lock & Idle", icon: "\u{F023}", tags: "idle lock screen off sleep suspend hibernate timeout caffeine" },
        { group: "System", id: 9, title: "About Shell", icon: "\u{F02FD}", tags: "about shell glass version reload switch do not disturb dnd" }
    ]

    readonly property var filteredCategories: {
        const q = searchQuery.trim().toLowerCase();
        if (!q) return categories;
        return categories.filter(c => c.title.toLowerCase().includes(q) || c.tags.includes(q));
    }

    Behavior on t {
        NumberAnimation {
            duration: 210
            easing.type: Easing.BezierSpline
            easing.bezierCurve: [0.16, 1.0, 0.3, 1.0]
        }
    }

    function open() {
        pickMon = (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name) ? Hyprland.focusedMonitor.name : "";
        searchQuery = "";
        shown = true;
        winContent.forceActiveFocus();
    }

    function openSection(idx) {
        sel = idx;
        open();
    }

    function close() {
        shown = false;
    }

    function toggle() {
        if (shown) close();
        else open();
    }

    function stepCategory(delta) {
        const list = filteredCategories;
        if (!list.length) return;
        const idx = list.findIndex(c => c.id === sel);
        const next = idx < 0 ? 0 : (idx + delta + list.length) % list.length;
        sel = list[next].id;
    }

    function list(key) {
        return key === "widgets" ? Theme.scr(mon, "widgets") : (Theme.state[key] || []);
    }

    function toggleInList(key, item) {
        const arr = list(key).slice();
        const idx = arr.indexOf(item);
        if (idx >= 0) arr.splice(idx, 1);
        else arr.push(item);
        Theme.state[key] = arr;
    }

    property var meta: ({})
    FileView {
        path: Quickshell.shellPath("rice.json")
        onLoaded: { try { root.meta = JSON.parse(text()); } catch (e) {} }
    }

    property int shells: 1
    Process {
        running: root.shown
        command: [Quickshell.env("HOME") + "/.config/quickshell/rice/rice", "list"]
        stdout: StdioCollector { onStreamFinished: root.shells = text.trim().split("\n").filter(Boolean).length }
    }

    // 1. Unblurred Dim Scrim Window on Top layer (clicks outside close Settings)
    PanelWindow {
        id: scrimWin
        visible: root.t > 0
        anchors { left: true; right: true; top: true; bottom: true }
        margins.top: 44
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "glass-scrim"

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.28)
            opacity: root.t

            MouseArea {
                anchors.fill: parent
                onClicked: root.close()
            }
        }
    }

    // 2. Centered Floating macOS System Settings Window on Overlay layer
    PanelWindow {
        id: win
        visible: root.t > 0
        implicitWidth: Math.min(960, (win.screen ? win.screen.width : 1920) - 80)
        implicitHeight: Math.min(680, (win.screen ? win.screen.height : 1080) - 96)
        mask: Region { item: panel }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.shown ? (root.multi ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive) : WlrKeyboardFocus.None
        WlrLayershell.namespace: "glass-prefs"

        Rectangle {
            id: panel
            anchors.fill: parent
            radius: 22
            color: root.panelBg
            border.width: 1
            border.color: root.cardBorder
            opacity: root.t
            scale: 0.96 + 0.04 * root.t
            clip: true

            Behavior on color { ColorAnimation { duration: 180 } }

            SpecularGlow {
                glowRadius: 140
                maxOpacity: Theme.light ? 0.10 : 0.18
            }

            Item {
                id: winContent
                anchors.fill: parent
                focus: true

                Keys.onPressed: e => {
                    if (e.key === Qt.Key_Escape) {
                        if (searchInput.text.length > 0) searchInput.text = "";
                        else root.close();
                        e.accepted = true;
                    } else if (e.key === Qt.Key_Up) {
                        root.stepCategory(-1);
                        e.accepted = true;
                    } else if (e.key === Qt.Key_Down) {
                        root.stepCategory(1);
                        e.accepted = true;
                    }
                }

                // =============================================================
                // LEFT SIDEBAR: Traffic Light + Title + Search + Grouped Nav
                // =============================================================
                Rectangle {
                    id: sidebar
                    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                    width: 232
                    color: root.sidebarBg

                    Column {
                        anchors { fill: parent; topMargin: 14; bottomMargin: 14; leftMargin: 12; rightMargin: 12 }
                        spacing: 12

                        // Window Header: macOS Close Red Dot + Title
                        Row {
                            width: parent.width
                            height: 24
                            spacing: 10
                            leftPadding: 4

                            Rectangle {
                                width: 12
                                height: 12
                                radius: 6
                                anchors.verticalCenter: parent.verticalCenter
                                color: "#FF5F56"

                                Text {
                                    anchors.centerIn: parent
                                    visible: hovCloseBtn.containsMouse
                                    text: "\u{00D7}"
                                    font.family: Theme.ui
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                    color: "#4A0000"
                                }
                                MouseArea {
                                    id: hovCloseBtn
                                    anchors.fill: parent
                                    anchors.margins: -4
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.close()
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "System Settings"
                                font.family: Theme.title
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                                color: Theme.fg
                            }
                        }

                        // Sidebar Filter Search Box
                        Rectangle {
                            width: parent.width
                            height: 32
                            radius: 9
                            color: Theme.light ? Qt.rgba(0, 0, 0, 0.06) : Qt.rgba(255, 255, 255, 0.07)
                            border.width: searchInput.activeFocus ? 1.5 : 1
                            border.color: searchInput.activeFocus ? Theme.cyan : root.hairline

                            Row {
                                anchors { fill: parent; leftMargin: 10; rightMargin: 8 }
                                spacing: 7

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "\u{F002}"
                                    font.family: Theme.nf
                                    font.pixelSize: 11
                                    color: Theme.mute
                                }

                                TextInput {
                                    id: searchInput
                                    width: parent.width - 22
                                    anchors.verticalCenter: parent.verticalCenter
                                    font.family: Theme.ui
                                    font.pixelSize: 12
                                    color: Theme.fg
                                    selectionColor: Theme.cyan
                                    clip: true
                                    onTextChanged: root.searchQuery = text
                                    Keys.onPressed: e => {
                                        if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && root.filteredCategories.length > 0) {
                                            root.sel = root.filteredCategories[0].id;
                                            winContent.forceActiveFocus();
                                            e.accepted = true;
                                        } else if (e.key === Qt.Key_Escape) {
                                            if (text.length > 0) text = "";
                                            else root.close();
                                            e.accepted = true;
                                        }
                                    }

                                    Text {
                                        visible: !searchInput.text
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "Search settings…"
                                        font: searchInput.font
                                        color: Theme.mute
                                    }
                                }
                            }
                        }

                        // Scrollable Navigation Items
                        Flickable {
                            width: parent.width
                            height: parent.height - 80
                            contentHeight: navCol.implicitHeight
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            Column {
                                id: navCol
                                width: parent.width
                                spacing: 2

                                Repeater {
                                    model: root.filteredCategories

                                    Column {
                                        id: navWrap
                                        required property var modelData
                                        required property int index
                                        readonly property bool showHeader: !root.searchQuery && (index === 0 || root.filteredCategories[index - 1].group !== modelData.group)
                                        readonly property bool active: root.sel === modelData.id

                                        width: navCol.width
                                        spacing: 2

                                        Text {
                                            visible: navWrap.showHeader
                                            topPadding: navWrap.index === 0 ? 2 : 10
                                            bottomPadding: 3
                                            leftPadding: 8
                                            text: navWrap.modelData.group.toUpperCase()
                                            font.family: Theme.ui
                                            font.pixelSize: 10
                                            font.weight: Font.Bold
                                            color: Theme.mute
                                        }

                                        Rectangle {
                                            width: parent.width
                                            height: 32
                                            radius: 9
                                            color: navWrap.active
                                                ? Theme.cyan
                                                : (hovNav.containsMouse ? (Theme.light ? Qt.rgba(0, 0, 0, 0.06) : Qt.rgba(255, 255, 255, 0.08)) : "transparent")

                                            Row {
                                                anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                                                spacing: 9

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: navWrap.modelData.icon
                                                    font.family: Theme.nf
                                                    font.pixelSize: 13
                                                    color: navWrap.active ? "#FFFFFF" : Theme.cyan
                                                }

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: navWrap.modelData.title
                                                    font.family: Theme.ui
                                                    font.pixelSize: 12
                                                    font.weight: navWrap.active ? Font.DemiBold : Font.Medium
                                                    color: navWrap.active ? "#FFFFFF" : Theme.fg
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            MouseArea {
                                                id: hovNav
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    root.sel = navWrap.modelData.id;
                                                    winContent.forceActiveFocus();
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Vertical Divider
                    Rectangle {
                        anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
                        width: 1
                        color: root.hairline
                    }
                }

                // =============================================================
                // RIGHT CONTENT PANE: Sticky Header + Scrollable Inset Cards
                // =============================================================
                Item {
                    id: rightPane
                    anchors { left: sidebar.right; right: parent.right; top: parent.top; bottom: parent.bottom }

                    // Sticky Header Bar
                    Item {
                        id: paneHeader
                        anchors { left: parent.left; right: parent.right; top: parent.top }
                        height: 56

                        readonly property var activeCat: root.categories.find(c => c.id === root.sel) || root.categories[0]

                        Row {
                            anchors { left: parent.left; leftMargin: 24; verticalCenter: parent.verticalCenter }
                            spacing: 10

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: paneHeader.activeCat.title
                                font.family: Theme.title
                                font.pixelSize: 18
                                font.weight: Font.DemiBold
                                color: Theme.fg
                            }
                        }

                        Text {
                            anchors { right: parent.right; rightMargin: 24; verticalCenter: parent.verticalCenter }
                            text: root.sel === 4 && dispPane.m
                                ? `${dispPane.m.name} · ${dispPane.m.w}×${dispPane.m.h} · ${dispPane.m.hz} Hz`
                                : (root.sel === 5 ? audView.caption : (root.sel === 9 ? "Hyprland · Quickshell" : (Theme.light ? "Light" : "Smoked Charcoal")))
                            font.family: Theme.ui
                            font.pixelSize: 11
                            color: Theme.mute
                        }

                        Rectangle {
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                            height: 1
                            color: root.hairline
                        }
                    }

                    // Scrollable Detail View
                    Flickable {
                        id: detailFlick
                        anchors { left: parent.left; right: parent.right; top: paneHeader.bottom; bottom: parent.bottom }
                        contentHeight: activePageHeight + 44
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        readonly property real paneW: width - 48
                        readonly property real activePageHeight: {
                            switch (root.sel) {
                            case 0: return page0.implicitHeight;
                            case 1: return page1.implicitHeight;
                            case 2: return page2.implicitHeight;
                            case 3: return page3.implicitHeight;
                            case 4: return dispPane.implicitHeight;
                            case 5: return page5.implicitHeight;
                            case 6: return page6.implicitHeight;
                            case 7: return inpPane.implicitHeight;
                            case 8: return idlePane.implicitHeight;
                            case 9: return page9.implicitHeight;
                            default: return 400;
                            }
                        }

                        onActivePageHeightChanged: contentY = Math.min(contentY, Math.max(0, contentHeight - height))
                        Connections {
                            target: root
                            function onSelChanged() { detailFlick.contentY = 0; }
                        }

                        // -----------------------------------------------------
                        // 0. APPEARANCE
                        // -----------------------------------------------------
                        Column {
                            id: page0
                            visible: root.sel === 0
                            x: 24; y: 20
                            width: detailFlick.paneW
                            spacing: 18

                            PrefsCard {
                                heading: "Theme & Surface"
                                content: [
                                    PrefsRow {
                                        title: "Appearance Mode"
                                        subtitle: "Syncs Light or Smoked Charcoal across shell and GTK apps"
                                        control: Pick {
                                            opts: ["Dark", "Light"]
                                            cur: Theme.light ? 1 : 0
                                            onPicked: i => Theme.setLight(i === 1)
                                        }
                                    },
                                    PrefsRow {
                                        title: "Control Center Glass Opacity"
                                        subtitle: "Adjust translucency of Control Center panels"
                                        control: Dial {
                                            width: 290
                                            from: 35
                                            to: 95
                                            step: 1
                                            unit: "%"
                                            live: true
                                            value: Math.round((Theme.state.quickOpacity !== undefined ? Theme.state.quickOpacity : 0.64) * 100)
                                            onMoved: v => Theme.state.quickOpacity = v / 100
                                        }
                                    },
                                    PrefsRow {
                                        title: "Wallpaper"
                                        subtitle: Theme.wall ? Theme.wall.split("/").pop() : "Select desktop wallpaper & accent source"
                                        divider: false
                                        control: Row {
                                            spacing: 10
                                            Rectangle {
                                                width: 48; height: 30; radius: 7
                                                anchors.verticalCenter: parent.verticalCenter
                                                color: Theme.s2
                                                border.width: 1; border.color: root.hairline
                                                clip: true
                                                Image {
                                                    anchors.fill: parent
                                                    source: Theme.wall ? Theme.url(Theme.wallSrc(Theme.wall)) : ""
                                                    fillMode: Image.PreserveAspectCrop
                                                    asynchronous: true
                                                }
                                            }
                                            PrefsButton {
                                                text: "Choose Wallpaper…"
                                                onClicked: { root.close(); root.wallRequested(); }
                                            }
                                        }
                                    }
                                ]
                            }

                            PrefsCard {
                                heading: "Clock & Lock Screen"
                                content: [
                                    PrefsRow {
                                        title: "24-Hour Clock"
                                        subtitle: "Use 24-hour time in Bar, Lock Screen, and Widget Center"
                                        control: Toggle {
                                            on: Theme.state.clock24
                                            onFlip: Theme.state.clock24 = !Theme.state.clock24
                                        }
                                    },
                                    PrefsRow {
                                        title: "Display Name"
                                        subtitle: "Greeting name shown when unlocked / locked"
                                        divider: false
                                        control: Rectangle {
                                            width: 210
                                            height: 32
                                            radius: 8
                                            color: Theme.light ? Qt.rgba(0, 0, 0, 0.06) : Qt.rgba(255, 255, 255, 0.08)
                                            border.width: nameField.activeFocus ? 1.5 : 1
                                            border.color: nameField.activeFocus ? Theme.cyan : root.hairline

                                            TextInput {
                                                id: nameField
                                                anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                                                verticalAlignment: TextInput.AlignVCenter
                                                text: Theme.state.name
                                                maximumLength: 24
                                                font.family: Theme.ui
                                                font.pixelSize: 12
                                                color: Theme.fg
                                                selectionColor: Theme.cyan
                                                clip: true
                                                onTextEdited: Theme.state.name = text

                                                Text {
                                                    visible: !nameField.text
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: Quickshell.env("USER")
                                                    font: nameField.font
                                                    color: Theme.mute
                                                }
                                            }
                                        }
                                    }
                                ]
                            }
                        }

                        // -----------------------------------------------------
                        // 1. BAR & CONTROL CENTER
                        // -----------------------------------------------------
                        Column {
                            id: page1
                            visible: root.sel === 1
                            x: 24; y: 20
                            width: detailFlick.paneW
                            spacing: 18

                            readonly property var sqOpts: [
                                { id: "night", label: "Night Light" },
                                { id: "mission", label: "Mission" },
                                { id: "caffeine", label: "Caffeine" },
                                { id: "focus", label: "Focus" },
                                { id: "shot", label: "Shot" },
                                { id: "lock", label: "Lock" }
                            ]

                            PrefsCard {
                                heading: "Menu Bar"
                                content: [
                                    PrefsRow {
                                        title: "Show Active Window Title"
                                        subtitle: "Display current app name on the left Menu Bar pill"
                                        control: Toggle {
                                            on: Theme.state.barTitle
                                            onFlip: Theme.state.barTitle = !Theme.state.barTitle
                                        }
                                    },
                                    PrefsRow {
                                        title: "Show Menu Bar on " + root.mon
                                        subtitle: "Toggle visibility on the active monitor"
                                        divider: false
                                        control: Toggle {
                                            on: Theme.scr(root.mon, "bar")
                                            onFlip: Theme.setScr(root.mon, "bar", !Theme.scr(root.mon, "bar"))
                                        }
                                    }
                                ]
                            }

                            PrefsCard {
                                heading: "Control Center Quick Actions"
                                content: [
                                    PrefsRow {
                                        title: "Action Button 1"
                                        subtitle: "Left squircle button beside Now Playing"
                                        control: Pick {
                                            seg: 56
                                            opts: page1.sqOpts.map(o => o.label.split(" ")[0])
                                            cur: Math.max(0, page1.sqOpts.findIndex(o => o.id === (Theme.state.ccSquircle1 || "night")))
                                            onPicked: i => Theme.state.ccSquircle1 = page1.sqOpts[i].id
                                        }
                                    },
                                    PrefsRow {
                                        title: "Action Button 2"
                                        subtitle: "Right squircle button beside Now Playing"
                                        divider: false
                                        control: Pick {
                                            seg: 56
                                            opts: page1.sqOpts.map(o => o.label.split(" ")[0])
                                            cur: Math.max(0, page1.sqOpts.findIndex(o => o.id === (Theme.state.ccSquircle2 || "mission")))
                                            onPicked: i => Theme.state.ccSquircle2 = page1.sqOpts[i].id
                                        }
                                    }
                                ]
                            }

                            PrefsCard {
                                heading: "Control Center Modules"
                                content: [
                                    PrefsRow {
                                        title: "Caffeine Capsule"
                                        subtitle: "Keep screen awake shortcut in connectivity column"
                                        control: Toggle { on: Theme.state.ccShowCaffeine; onFlip: Theme.state.ccShowCaffeine = !Theme.state.ccShowCaffeine }
                                    },
                                    PrefsRow {
                                        title: "Now Playing Card"
                                        subtitle: "Media artwork and playback controls"
                                        control: Toggle { on: Theme.state.ccShowMedia; onFlip: Theme.state.ccShowMedia = !Theme.state.ccShowMedia }
                                    },
                                    PrefsRow {
                                        title: "Focus / Do Not Disturb"
                                        subtitle: "Quick notification mute capsule"
                                        control: Toggle { on: Theme.state.ccShowFocus; onFlip: Theme.state.ccShowFocus = !Theme.state.ccShowFocus }
                                    },
                                    PrefsRow {
                                        title: "Atmosphere Weather FX"
                                        subtitle: "Particle overlay toggle inside Control Center"
                                        divider: false
                                        control: Toggle { on: Theme.state.ccShowAnemoi === true; onFlip: Theme.state.ccShowAnemoi = !Theme.state.ccShowAnemoi }
                                    }
                                ]
                            }
                        }

                        // -----------------------------------------------------
                        // 2. WINDOWS & MOTION
                        // -----------------------------------------------------
                        Column {
                            id: page2
                            visible: root.sel === 2
                            x: 24; y: 20
                            width: detailFlick.paneW
                            spacing: 18

                            // Live Hyprland Windows Geometry Preview
                            PrefsCard {
                                heading: "Live Preview"
                                content: [
                                    Item {
                                        width: parent.width
                                        height: 170

                                        Rectangle {
                                            id: winMock
                                            anchors.centerIn: parent
                                            width: parent.width - 28
                                            height: 146
                                            radius: 14
                                            color: Theme.light ? Qt.rgba(218 / 255, 226 / 255, 240 / 255, 0.85) : Qt.rgba(10 / 255, 13 / 255, 20 / 255, 0.82)
                                            border.width: 1
                                            border.color: root.hairline
                                            clip: true

                                            readonly property real k: 0.34
                                            readonly property real gOutPx: root.r.gapsOut * k
                                            readonly property real gInPx: root.r.gapsIn * k

                                            // Miniature bar strip
                                            Rectangle {
                                                x: 8; y: 6
                                                width: parent.width - 16
                                                height: 10
                                                radius: 5
                                                color: Theme.s1
                                                border.width: 1; border.color: root.hairline
                                            }

                                            // Two tiling preview windows
                                            Repeater {
                                                model: ["kitty", "antigravity"]
                                                Rectangle {
                                                    required property string modelData
                                                    required property int index
                                                    readonly property real topOff: 22 + winMock.gOutPx
                                                    readonly property real winW: (winMock.width - winMock.gOutPx * 2 - winMock.gInPx * 2) / 2
                                                    x: winMock.gOutPx + (index ? winW + winMock.gInPx * 2 : 0)
                                                    y: topOff
                                                    width: Math.max(40, winW)
                                                    height: Math.max(40, winMock.height - topOff - winMock.gOutPx)
                                                    radius: Theme.state.rounding * winMock.k
                                                    color: Theme.s1
                                                    border.width: root.r.border > 0 ? Math.max(1, root.r.border * winMock.k) : 0
                                                    border.color: index === 0 ? Theme.cyan : root.hairline

                                                    Behavior on x { enabled: root.r.motion; NumberAnimation { duration: 180; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }
                                                    Behavior on y { enabled: root.r.motion; NumberAnimation { duration: 180; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }
                                                    Behavior on width { enabled: root.r.motion; NumberAnimation { duration: 180; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }
                                                    Behavior on height { enabled: root.r.motion; NumberAnimation { duration: 180; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }

                                                    Text {
                                                        x: 10; y: 8
                                                        text: modelData
                                                        font.family: Theme.mono
                                                        font.pixelSize: 10
                                                        color: index === 0 ? Theme.fg : Theme.mute
                                                    }
                                                }
                                            }
                                        }
                                    }
                                ]
                            }

                            PrefsCard {
                                heading: "Compositor Effects"
                                content: [
                                    PrefsRow {
                                        title: "Window Blur"
                                        subtitle: "Frosted backdrop blur behind translucent surfaces"
                                        control: Toggle { on: root.r.blur; onFlip: { root.r.blur = !root.r.blur; Theme.apply(); } }
                                    },
                                    PrefsRow {
                                        title: "Drop Shadows"
                                        subtitle: "Soft elevation shadow beneath windows"
                                        control: Toggle { on: root.r.shadow; onFlip: { root.r.shadow = !root.r.shadow; Theme.apply(); } }
                                    },
                                    PrefsRow {
                                        title: "Window Animations"
                                        subtitle: "Spring motion when opening, moving, or switching workspaces"
                                        control: Toggle { on: root.r.motion; onFlip: { root.r.motion = !root.r.motion; Rules.motion(); } }
                                    },
                                    PrefsRow {
                                        title: "Game Mode"
                                        subtitle: "Zero gaps, tearing allowed, and minimal compositor overhead"
                                        divider: false
                                        control: Toggle { on: Rules.store.game; onFlip: Rules.store.game = !Rules.store.game }
                                    }
                                ]
                            }

                            PrefsCard {
                                heading: "Spacing & Geometry"
                                content: [
                                    PrefsRow {
                                        title: "Inner Gaps"
                                        control: Dial { width: 300; to: 30; unit: "px"; value: root.r.gapsIn; onMoved: v => { root.r.gapsIn = v; Theme.apply(); } }
                                    },
                                    PrefsRow {
                                        title: "Outer Gaps"
                                        control: Dial { width: 300; to: 60; unit: "px"; value: root.r.gapsOut; onMoved: v => { root.r.gapsOut = v; Theme.apply(); } }
                                    },
                                    PrefsRow {
                                        title: "Border Width"
                                        control: Dial { width: 300; to: 6; unit: "px"; value: root.r.border; onMoved: v => { root.r.border = v; Theme.apply(); } }
                                    },
                                    PrefsRow {
                                        title: "Window Rounding"
                                        control: Dial { width: 300; to: 40; unit: "px"; value: Theme.state.rounding; onMoved: v => Theme.state.rounding = v }
                                    },
                                    PrefsRow {
                                        title: "Shell Corner Scale"
                                        divider: false
                                        control: Dial { width: 300; to: 100; step: 5; unit: "%"; value: Theme.state.corners; onMoved: v => Theme.state.corners = v }
                                    }
                                ]
                            }
                        }

                        // -----------------------------------------------------
                        // 3. HOT CORNERS
                        // -----------------------------------------------------
                        Column {
                            id: page3
                            visible: root.sel === 3
                            x: 24; y: 20
                            width: detailFlick.paneW
                            spacing: 18

                            readonly property var actionLabels: ({
                                none: "Disabled",
                                quicknote: "Quick Note",
                                missioncontrol: "Mission Control",
                                quick: "Control Center",
                                launcher: "Spotlight Search",
                                deck: "Dashboard / Deck",
                                lock: "Lock Screen",
                                shot: "Take Screenshot"
                            })
                            readonly property var actionKeys: ["none", "quicknote", "missioncontrol", "quick", "launcher", "deck", "lock", "shot"]

                            function cycleCorner(pos) {
                                const hc = Object.assign({}, Theme.state.hotCorners || {});
                                const cur = hc[pos] || "none";
                                hc[pos] = actionKeys[(actionKeys.indexOf(cur) + 1) % actionKeys.length];
                                Theme.state.hotCorners = hc;
                            }

                            function cornerVal(pos, fallback) {
                                const hc = Theme.state.hotCorners || {};
                                return hc[pos] || fallback;
                            }

                            PrefsCard {
                                heading: "Interactive Screen Map"
                                content: [
                                    Item {
                                        width: parent.width
                                        height: 196

                                        Rectangle {
                                            id: hcScreen
                                            anchors.centerIn: parent
                                            width: 280
                                            height: 164
                                            radius: 14
                                            color: Theme.light ? Qt.rgba(218 / 255, 226 / 255, 240 / 255, 0.85) : Qt.rgba(10 / 255, 13 / 255, 20 / 255, 0.85)
                                            border.width: 1.5
                                            border.color: root.hairline
                                            clip: true

                                            Rectangle {
                                                anchors { top: parent.top; left: parent.left; right: parent.right; margins: 8 }
                                                height: 8; radius: 4
                                                color: Theme.s2
                                            }
                                            Rectangle {
                                                anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter; bottomMargin: 8 }
                                                width: 84; height: 8; radius: 4
                                                color: Theme.s2
                                            }

                                            // Four glowing corner badges
                                            Repeater {
                                                model: [
                                                    { pos: "topLeft", fb: "none", ax: 6, ay: 6 },
                                                    { pos: "topRight", fb: "quick", ax: 248, ay: 6 },
                                                    { pos: "bottomLeft", fb: "missioncontrol", ax: 6, ay: 132 },
                                                    { pos: "bottomRight", fb: "quicknote", ax: 248, ay: 132 }
                                                ]
                                                Rectangle {
                                                    required property var modelData
                                                    readonly property bool enabledCorner: page3.cornerVal(modelData.pos, modelData.fb) !== "none"
                                                    x: modelData.ax
                                                    y: modelData.ay
                                                    width: 26; height: 26; radius: 13
                                                    color: enabledCorner ? Theme.cyan : Theme.s2
                                                    opacity: enabledCorner ? 0.90 : 0.40

                                                    MouseArea {
                                                        anchors.fill: parent
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: page3.cycleCorner(modelData.pos)
                                                    }
                                                }
                                            }

                                            Text {
                                                anchors.centerIn: parent
                                                text: "Hover a screen corner for 200ms"
                                                font.family: Theme.ui
                                                font.pixelSize: 11
                                                color: Theme.mute
                                            }
                                        }
                                    }
                                ]
                            }

                            PrefsCard {
                                heading: "Corner Actions"
                                content: [
                                    PrefsRow {
                                        title: "Top Left"
                                        subtitle: "Click pill to cycle action"
                                        control: PrefsButton { text: page3.actionLabels[page3.cornerVal("topLeft", "none")]; onClicked: page3.cycleCorner("topLeft") }
                                    },
                                    PrefsRow {
                                        title: "Top Right"
                                        subtitle: "Click pill to cycle action"
                                        control: PrefsButton { text: page3.actionLabels[page3.cornerVal("topRight", "quick")]; onClicked: page3.cycleCorner("topRight") }
                                    },
                                    PrefsRow {
                                        title: "Bottom Left"
                                        subtitle: "Click pill to cycle action"
                                        control: PrefsButton { text: page3.actionLabels[page3.cornerVal("bottomLeft", "missioncontrol")]; onClicked: page3.cycleCorner("bottomLeft") }
                                    },
                                    PrefsRow {
                                        title: "Bottom Right"
                                        subtitle: "Click pill to cycle action"
                                        divider: false
                                        control: PrefsButton { text: page3.actionLabels[page3.cornerVal("bottomRight", "quicknote")]; onClicked: page3.cycleCorner("bottomRight") }
                                    }
                                ]
                            }
                        }

                        // -----------------------------------------------------
                        // 4. DISPLAYS & NIGHT LIGHT
                        // -----------------------------------------------------
                        Column {
                            id: dispPane
                            visible: root.sel === 4
                            x: 24; y: 20
                            width: detailFlick.paneW
                            spacing: 18

                            readonly property var m: Rules.mons.find(x => x.name === root.mon) || Rules.mon
                            readonly property var w: Rules.want(m)

                            PrefsCard {
                                heading: "Monitor Arrangement"
                                content: [
                                    Item {
                                        id: map
                                        width: parent.width
                                        height: 190
                                        readonly property var ms: Rules.mons
                                        property string held: ""
                                        property var at: null
                                        onMsChanged: held = ""
                                        readonly property real x0: Math.min(...ms.map(m => m.x))
                                        readonly property real y0: Math.min(...ms.map(m => m.y))
                                        readonly property real bw: Math.max(...ms.map(m => m.x + m.lw)) - x0
                                        readonly property real bh: Math.max(...ms.map(m => m.y + m.lh)) - y0
                                        readonly property real k: Math.min((width - 40) / Math.max(1, bw), (height - 32) / Math.max(1, bh))

                                        Repeater {
                                            model: map.ms
                                            Rectangle {
                                                id: sc
                                                required property var modelData
                                                readonly property bool on: modelData.name === root.mon
                                                readonly property var p: map.held === modelData.name && map.at ? map.at : modelData

                                                x: (map.width - map.bw * map.k) / 2 + (p.x - map.x0) * map.k + 4
                                                y: (map.height - map.bh * map.k) / 2 + (p.y - map.y0) * map.k + 4
                                                z: map.held === modelData.name ? 1 : 0
                                                width: Math.max(60, modelData.lw * map.k - 8)
                                                height: Math.max(40, modelData.lh * map.k - 8)
                                                radius: 12
                                                color: sc.on
                                                    ? (Theme.light ? Qt.rgba(0, 122 / 255, 1, 0.14) : Qt.rgba(112 / 255, 192 / 255, 208 / 255, 0.18))
                                                    : Theme.s2
                                                border.width: sc.on ? 2 : 1
                                                border.color: sc.on ? Theme.cyan : root.hairline

                                                Column {
                                                    anchors.centerIn: parent
                                                    spacing: 3
                                                    Text {
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        text: sc.modelData.name
                                                        font.family: Theme.ui
                                                        font.pixelSize: 12
                                                        font.weight: Font.DemiBold
                                                        color: Theme.fg
                                                    }
                                                    Text {
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        text: `${sc.modelData.lw}×${sc.modelData.lh}`
                                                        font.family: Theme.mono
                                                        font.pixelSize: 10
                                                        color: Theme.sub
                                                    }
                                                }

                                                TapHandler { onTapped: root.pickMon = sc.modelData.name }
                                                HoverHandler { cursorShape: root.multi ? Qt.OpenHandCursor : Qt.PointingHandCursor }
                                                DragHandler {
                                                    target: null
                                                    enabled: root.multi && (!map.held || active)
                                                    cursorShape: Qt.ClosedHandCursor
                                                    onActiveTranslationChanged: {
                                                        if (!active) return;
                                                        const m = sc.modelData;
                                                        map.at = Rules.dock(
                                                            { x: m.x + activeTranslation.x / map.k, y: m.y + activeTranslation.y / map.k, w: m.lw, h: m.lh },
                                                            map.ms.filter(o => o.name !== m.name),
                                                            16 / map.k
                                                        );
                                                    }
                                                    onActiveChanged: {
                                                        const m = sc.modelData;
                                                        if (active) {
                                                            root.pickMon = m.name;
                                                            map.at = null;
                                                            map.held = m.name;
                                                            return;
                                                        }
                                                        if (map.at && (map.at.x !== m.x || map.at.y !== m.y)) Rules.place(m.name, map.at.x, map.at.y);
                                                        else map.held = "";
                                                    }
                                                }
                                            }
                                        }
                                    }
                                ]
                            }

                            PrefsCard {
                                heading: "Resolution & Scaling (" + (dispPane.m ? dispPane.m.name : "") + ")"
                                content: [
                                    PrefsRow {
                                        title: "Display Scale"
                                        control: Pick {
                                            opts: Rules.scales
                                            cur: dispPane.w.scale ? Rules.scales.indexOf(String(dispPane.w.scale)) : 0
                                            onPicked: i => Rules.set(dispPane.m.name, "scale", i ? +Rules.scales[i] : 0)
                                        }
                                    },
                                    PrefsRow {
                                        title: "Refresh Rate (Hz)"
                                        divider: Object.keys(Rules.store.outs).length > 0
                                        control: Pick {
                                            seg: Math.min(64, 340 / Math.max(1, opts.length))
                                            opts: dispPane.m ? dispPane.m.rates.map(String) : ["60"]
                                            cur: dispPane.m ? Math.max(0, dispPane.m.rates.indexOf(dispPane.w.refresh)) : 0
                                            onPicked: i => Rules.set(dispPane.m.name, "refresh", dispPane.m.rates[i])
                                        }
                                    },
                                    PrefsRow {
                                        visible: Object.keys(Rules.store.outs).length > 0
                                        title: "External Monitor Config"
                                        subtitle: "Reset custom monitor placement & refresh overrides"
                                        divider: false
                                        control: PrefsButton { text: "Reset Overrides"; onClicked: Rules.forget() }
                                    }
                                ]
                            }

                            PrefsCard {
                                heading: "Brightness & Night Light"
                                content: [
                                    PrefsRow {
                                        visible: Sys.hasBri && dispPane.m && dispPane.m.name === Rules.mon.name
                                        title: "Built-in Panel Brightness"
                                        control: Dial {
                                            width: 290
                                            live: true
                                            unit: "%"
                                            value: Math.round(Sys.bri * 100)
                                            onMoved: v => Sys.setBri(v / 100)
                                        }
                                    },
                                    PrefsRow {
                                        visible: Sys.hasBri
                                        title: "Brightness Key Step"
                                        control: Pick {
                                            opts: ["2.5%", "5%", "10%"]
                                            cur: Math.max(0, [40, 20, 10].indexOf(Theme.state.briSteps))
                                            onPicked: i => Theme.state.briSteps = [40, 20, 10][i]
                                        }
                                    },
                                    PrefsRow {
                                        title: "Night Light"
                                        subtitle: "Warm color filter across all displays"
                                        control: Toggle { on: Sys.night; onFlip: Sys.toggleNight() }
                                    },
                                    PrefsRow {
                                        title: "Color Temperature"
                                        divider: false
                                        control: Dial {
                                            width: 290
                                            from: 2500
                                            to: 6500
                                            step: 100
                                            unit: "K"
                                            value: root.r.warmth
                                            onMoved: v => { root.r.warmth = v; if (root.r.night) Rules.night(); }
                                        }
                                    }
                                ]
                            }
                        }

                        // -----------------------------------------------------
                        // 5. SOUND
                        // -----------------------------------------------------
                        Column {
                            id: page5
                            visible: root.sel === 5
                            x: 24; y: 20
                            width: detailFlick.paneW
                            spacing: 18

                            Audio {
                                id: audView
                                width: parent.width
                                live: page5.visible && root.shown
                            }
                        }

                        // -----------------------------------------------------
                        // 6. BATTERY & POWER
                        // -----------------------------------------------------
                        Column {
                            id: page6
                            visible: root.sel === 6
                            x: 24; y: 20
                            width: detailFlick.paneW
                            spacing: 18

                            PrefsCard {
                                heading: "Battery Status"
                                content: [
                                    PrefsRow {
                                        title: (root.bat && root.bat.state === UPowerDeviceState.Charging) ? "Charging" : "On Battery Power"
                                        subtitle: PowerProfiles.hasPerformanceProfile ? "Power profile switches CPU governor & display rate" : "Balanced / Saver profiles available"
                                        divider: false
                                        control: Row {
                                            spacing: 10
                                            Rectangle {
                                                width: 110; height: 8; radius: 4
                                                anchors.verticalCenter: parent.verticalCenter
                                                color: Theme.s2
                                                Rectangle {
                                                    readonly property real pct: root.bat ? (root.bat.percentage || 0) : 1
                                                    width: Math.max(6, parent.width * Math.min(1, pct))
                                                    height: parent.height
                                                    radius: 4
                                                    color: pct < 0.2 ? Theme.red : (root.bat && root.bat.state === UPowerDeviceState.Charging ? Theme.green : Theme.cyan)
                                                }
                                            }
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: `${Math.round((root.bat ? (root.bat.percentage || 0) : 1) * 100)}%`
                                                font.family: Theme.mono
                                                font.pixelSize: 12
                                                font.weight: Font.Bold
                                                color: Theme.fg
                                            }
                                        }
                                    }
                                ]
                            }

                            PrefsCard {
                                heading: "Power Profile"
                                content: [
                                    Grid {
                                        width: parent.width
                                        columns: 2
                                        rowSpacing: 8
                                        columnSpacing: 8
                                        padding: 8

                                        Repeater {
                                            model: Rules.modes.slice(0, Rules.modeCount)

                                            Rectangle {
                                                id: pCard
                                                required property var modelData
                                                required property int index
                                                readonly property bool active: Rules.mode === index

                                                width: (parent.width - 24) / 2
                                                height: 82
                                                radius: 12
                                                color: pCard.active
                                                    ? (Theme.light ? Qt.rgba(0, 122 / 255, 1, 0.14) : Qt.rgba(112 / 255, 192 / 255, 208 / 255, 0.16))
                                                    : (hovProf.containsMouse ? Theme.s2 : "transparent")
                                                border.width: pCard.active ? 1.5 : 1
                                                border.color: pCard.active ? Theme.cyan : root.hairline

                                                Column {
                                                    anchors { fill: parent; margins: 12 }
                                                    spacing: 4

                                                    Row {
                                                        width: parent.width
                                                        spacing: 8
                                                        Text {
                                                            text: pCard.modelData.name
                                                            font.family: Theme.ui
                                                            font.pixelSize: 13
                                                            font.weight: Font.DemiBold
                                                            color: Theme.fg
                                                        }
                                                        Rectangle {
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            visible: pCard.active
                                                            width: 6; height: 6; radius: 3
                                                            color: Theme.cyan
                                                        }
                                                    }

                                                    Text {
                                                        width: parent.width
                                                        text: pCard.modelData.what
                                                        font.family: Theme.ui
                                                        font.pixelSize: 11
                                                        color: Theme.sub
                                                        wrapMode: Text.WordWrap
                                                    }
                                                }

                                                MouseArea {
                                                    id: hovProf
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: Rules.setMode(pCard.index)
                                                }
                                            }
                                        }
                                    }
                                ]
                            }
                        }

                        // -----------------------------------------------------
                        // 7. KEYBOARD & TRACKPAD
                        // -----------------------------------------------------
                        Column {
                            id: inpPane
                            visible: root.sel === 7
                            x: 24; y: 20
                            width: detailFlick.paneW
                            spacing: 18

                            property int pulseCount: 0
                            Timer {
                                running: inpPane.visible && root.shown
                                repeat: true
                                interval: inpPane.pulseCount === 0 ? 700 : inpPane.pulseCount === 1 ? delaySld.v : 1000 / Math.max(1, rateSld.v)
                                onTriggered: inpPane.pulseCount = (inpPane.pulseCount + 1) % 30
                            }

                            PrefsCard {
                                heading: "Keyboard"
                                content: [
                                    // Live Key Repeat Visualizer Row
                                    Item {
                                        width: parent.width
                                        height: 52

                                        Row {
                                            anchors { left: parent.left; right: parent.right; leftMargin: 14; rightMargin: 14; verticalCenter: parent.verticalCenter }
                                            spacing: 12

                                            Rectangle {
                                                width: 28; height: 28; radius: 7
                                                anchors.verticalCenter: parent.verticalCenter
                                                color: inpPane.pulseCount > 0 ? Theme.cyan : Theme.s2
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "A"
                                                    font.family: Theme.mono
                                                    font.pixelSize: 13
                                                    font.weight: Font.Bold
                                                    color: inpPane.pulseCount > 0 ? "#FFFFFF" : Theme.fg
                                                }
                                            }

                                            Rectangle {
                                                width: parent.width - 170
                                                height: 6
                                                radius: 3
                                                anchors.verticalCenter: parent.verticalCenter
                                                color: Theme.s2
                                                Rectangle {
                                                    height: parent.height
                                                    width: parent.width * (inpPane.pulseCount / 29)
                                                    radius: 3
                                                    color: Theme.cyan
                                                }
                                            }

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: `${Math.round(delaySld.v)}ms · ${Math.round(rateSld.v)}/s`
                                                font.family: Theme.mono
                                                font.pixelSize: 11
                                                color: Theme.mute
                                            }
                                        }

                                        Rectangle {
                                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 14; rightMargin: 14 }
                                            height: 1; color: root.hairline
                                        }
                                    },
                                    PrefsRow {
                                        title: "Repeat Delay"
                                        control: Dial { id: delaySld; width: 290; from: 150; to: 600; step: 10; unit: "ms"; value: root.r.repeatDelay; onMoved: v => { root.r.repeatDelay = v; Rules.input(); } }
                                    },
                                    PrefsRow {
                                        title: "Repeat Rate"
                                        control: Dial { id: rateSld; width: 290; from: 10; to: 60; step: 1; unit: "/s"; value: root.r.repeatRate; onMoved: v => { root.r.repeatRate = v; Rules.input(); } }
                                    },
                                    PrefsRow {
                                        title: "Input Source Switch"
                                        divider: false
                                        control: Pick {
                                            seg: 78
                                            opts: Rules.switches.map(s => s[0])
                                            cur: root.r.kbSwitch
                                            onPicked: i => { root.r.kbSwitch = i; Rules.input(); }
                                        }
                                    }
                                ]
                            }

                            PrefsCard {
                                heading: "Trackpad & Mouse"
                                content: [
                                    PrefsRow {
                                        title: "Pointer Speed"
                                        control: Dial { width: 290; from: -100; to: 100; step: 5; value: root.r.sens; onMoved: v => { root.r.sens = v; Rules.input(); } }
                                    },
                                    PrefsRow {
                                        title: "Scroll Factor"
                                        control: Dial { width: 290; from: 10; to: 100; step: 5; unit: "%"; value: root.r.scroll; onMoved: v => { root.r.scroll = v; Rules.input(); } }
                                    },
                                    PrefsRow {
                                        title: "Natural Scrolling"
                                        control: Toggle { on: root.r.natural; onFlip: { root.r.natural = !root.r.natural; Rules.input(); } }
                                    },
                                    PrefsRow {
                                        title: "Tap to Click"
                                        control: Toggle { on: root.r.tap; onFlip: { root.r.tap = !root.r.tap; Rules.input(); } }
                                    },
                                    PrefsRow {
                                        title: "Disable Trackpad While Typing"
                                        control: Toggle { on: root.r.typingOff; onFlip: { root.r.typingOff = !root.r.typingOff; Rules.input(); } }
                                    },
                                    PrefsRow {
                                        title: "Flat Pointer Acceleration"
                                        divider: false
                                        control: Toggle { on: root.r.flat; onFlip: { root.r.flat = !root.r.flat; Rules.input(); } }
                                    }
                                ]
                            }
                        }

                        // -----------------------------------------------------
                        // 8. LOCK & IDLE
                        // -----------------------------------------------------
                        Column {
                            id: idlePane
                            visible: root.sel === 8
                            x: 24; y: 20
                            width: detailFlick.paneW
                            spacing: 18

                            PrefsCard {
                                heading: "Inactivity Timeline"
                                content: [
                                    Item {
                                        width: parent.width
                                        height: 68

                                        Rectangle {
                                            id: idleBar
                                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16; topMargin: 20 }
                                            height: 8
                                            radius: 4
                                            color: Theme.s2

                                            readonly property real lkX: lkSld.v > 0 ? Math.min(1, lkSld.v / 60) * width : -1
                                            readonly property real dpX: dpmsSld.v > 0 ? Math.min(1, dpmsSld.v / 60) * width : -1
                                            readonly property real zzX: zzSld.v > 0 ? Math.min(1, zzSld.v / 60) * width : -1

                                            Rectangle {
                                                visible: idleBar.lkX >= 0
                                                x: Math.max(0, idleBar.lkX - 5); y: -3
                                                width: 14; height: 14; radius: 7
                                                color: Theme.cyan
                                            }
                                            Rectangle {
                                                visible: idleBar.dpX >= 0
                                                x: Math.max(0, idleBar.dpX - 5); y: -3
                                                width: 14; height: 14; radius: 7
                                                color: Theme.lavender
                                            }
                                            Rectangle {
                                                visible: idleBar.zzX >= 0
                                                x: Math.max(0, idleBar.zzX - 5); y: -3
                                                width: 14; height: 14; radius: 7
                                                color: Theme.yellow
                                            }
                                        }

                                        Row {
                                            anchors { left: parent.left; bottom: parent.bottom; margins: 16; bottomMargin: 10 }
                                            spacing: 18
                                            Row {
                                                spacing: 6
                                                Rectangle { width: 8; height: 8; radius: 4; color: Theme.cyan; anchors.verticalCenter: parent.verticalCenter }
                                                Text { text: lkSld.v ? `Lock (${Math.round(lkSld.v)}m)` : "Lock: Never"; font.family: Theme.ui; font.pixelSize: 11; color: Theme.sub }
                                            }
                                            Row {
                                                spacing: 6
                                                Rectangle { width: 8; height: 8; radius: 4; color: Theme.lavender; anchors.verticalCenter: parent.verticalCenter }
                                                Text { text: dpmsSld.v ? `Screen Off (${Math.round(dpmsSld.v)}m)` : "Screen Off: Never"; font.family: Theme.ui; font.pixelSize: 11; color: Theme.sub }
                                            }
                                            Row {
                                                spacing: 6
                                                Rectangle { width: 8; height: 8; radius: 4; color: Theme.yellow; anchors.verticalCenter: parent.verticalCenter }
                                                Text { text: zzSld.v ? `Sleep (${Math.round(zzSld.v)}m)` : "Sleep: Never"; font.family: Theme.ui; font.pixelSize: 11; color: Theme.sub }
                                            }
                                        }
                                    }
                                ]
                            }

                            PrefsCard {
                                heading: "Timeouts & Sleep"
                                content: [
                                    PrefsRow {
                                        title: "Lock Screen After"
                                        subtitle: "0 = Never auto-lock"
                                        control: Dial { id: lkSld; width: 290; from: 0; to: 60; step: 1; unit: "m"; text: v === 0 ? "Never" : `${Math.round(v)} m`; value: root.r.lockAfter; onMoved: v => { root.r.lockAfter = v; Rules.idle(); } }
                                    },
                                    PrefsRow {
                                        title: "Turn Display Off After"
                                        subtitle: "0 = Never blank screen"
                                        control: Dial { id: dpmsSld; width: 290; from: 0; to: 60; step: 1; unit: "m"; text: v === 0 ? "Never" : `${Math.round(v)} m`; value: root.r.dpmsAfter; onMoved: v => { root.r.dpmsAfter = v; Rules.idle(); } }
                                    },
                                    PrefsRow {
                                        title: "System Sleep After"
                                        subtitle: "0 = Never sleep"
                                        control: Dial { id: zzSld; width: 290; from: 0; to: 60; step: 1; unit: "m"; text: v === 0 ? "Never" : `${Math.round(v)} m`; value: root.r.sleepAfter; onMoved: v => { root.r.sleepAfter = v; Rules.idle(); } }
                                    },
                                    PrefsRow {
                                        visible: Rules.canHibernate
                                        title: "Sleep Action"
                                        control: Pick {
                                            opts: ["Suspend", "Hibernate"]
                                            cur: root.r.hibernate ? 1 : 0
                                            onPicked: i => { root.r.hibernate = (i === 1); Rules.idle(); }
                                        }
                                    },
                                    PrefsRow {
                                        title: "Caffeine (Keep Awake)"
                                        subtitle: "Inhibit idle timers while active"
                                        divider: false
                                        control: Toggle { on: Sys.caffeine; onFlip: Sys.caffeine = !Sys.caffeine }
                                    }
                                ]
                            }
                        }

                        // -----------------------------------------------------
                        // 9. ABOUT SHELL
                        // -----------------------------------------------------
                        Column {
                            id: page9
                            visible: root.sel === 9
                            x: 24; y: 20
                            width: detailFlick.paneW
                            spacing: 18

                            PrefsCard {
                                content: [
                                    Item {
                                        width: parent.width
                                        height: 112

                                        Row {
                                            anchors { fill: parent; margins: 18 }
                                            spacing: 18

                                            Rectangle {
                                                width: 68; height: 68; radius: 18
                                                anchors.verticalCenter: parent.verticalCenter
                                                color: Theme.light ? Qt.rgba(0, 122 / 255, 1, 0.14) : Qt.rgba(112 / 255, 192 / 255, 208 / 255, 0.16)
                                                border.width: 1
                                                border.color: Theme.cyan

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "\u{F031E}"
                                                    font.family: Theme.nf
                                                    font.pixelSize: 28
                                                    color: Theme.cyan
                                                }
                                            }

                                            Column {
                                                anchors.verticalCenter: parent.verticalCenter
                                                spacing: 4
                                                Text {
                                                    text: root.meta.name ? `Daedalus · ${root.meta.name}` : "Daedalus · glass"
                                                    font.family: Theme.title
                                                    font.pixelSize: 22
                                                    font.weight: Font.Bold
                                                    color: Theme.fg
                                                }
                                                Text {
                                                    text: root.meta.tagline || "Liquid Frosted Acrylic · Smoked Charcoal"
                                                    font.family: Theme.ui
                                                    font.pixelSize: 12
                                                    color: Theme.sub
                                                }
                                            }
                                        }
                                    }
                                ]
                            }

                            PrefsCard {
                                heading: "Session & Notifications"
                                content: [
                                    PrefsRow {
                                        title: "Do Not Disturb"
                                        subtitle: "Mute Dynamic Island notification banners"
                                        control: Toggle { on: Theme.state.dnd; onFlip: Theme.state.dnd = !Theme.state.dnd }
                                    },
                                    PrefsRow {
                                        title: "Reload Shell Configuration"
                                        subtitle: "Hot-reload Quickshell QML scene"
                                        divider: root.shells > 1
                                        control: PrefsButton { text: "Reload"; onClicked: Quickshell.reload(false) }
                                    },
                                    PrefsRow {
                                        visible: root.shells > 1
                                        title: "Shell Switcher"
                                        subtitle: "Switch between installed Daedalus profiles"
                                        divider: false
                                        control: PrefsButton {
                                            text: "Switch Shell…"
                                            onClicked: {
                                                root.close();
                                                Quickshell.execDetached(["qs", "-c", "rice"]);
                                            }
                                        }
                                    }
                                ]
                            }
                        }
                    }
                }
            }
        }
    }

    // Sleek macOS action button pill
    component PrefsButton: Rectangle {
        id: pBtn
        property string text: ""
        signal clicked

        width: Math.max(88, btnLbl.implicitWidth + 24)
        height: 30
        radius: 8
        color: hovBtn.containsMouse
            ? (Theme.light ? Qt.rgba(0, 0, 0, 0.11) : Qt.rgba(255, 255, 255, 0.16))
            : (Theme.light ? Qt.rgba(0, 0, 0, 0.06) : Qt.rgba(255, 255, 255, 0.09))
        border.width: 1
        border.color: root.hairline

        Behavior on color { ColorAnimation { duration: 140 } }

        Text {
            id: btnLbl
            anchors.centerIn: parent
            text: pBtn.text
            font.family: Theme.ui
            font.pixelSize: 12
            font.weight: Font.Medium
            color: Theme.fg
        }

        MouseArea {
            id: hovBtn
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pBtn.clicked()
        }
    }
}
