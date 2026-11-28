import QtQuick
import QtQuick.Controls
import QtQuick.Shapes
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Networking
import Quickshell.Services.Mpris
import Quickshell.Services.UPower
import Quickshell.Wayland
import qs
import qs.components
import qs.services
import qs.settings

// Profile 4: glass — iPadOS-Style Sliding Cover Sheet / Notification & Widget Center.
// Pulls down from the top edge like an iPad lock screen:
// 1. Peeks the Desktop with Wallpaper Curtain:
//    - The full sheet drops down from -screenH to 0 with Apple spring physics,
//      displaying the desktop wallpaper with a subtle dark wash and the widgets.
// 2. Lock Screen Typography:
//    - Centered top date & battery status capsule.
//    - Massive 92px lockscreen clock with soft drop shadow.
// 3. Landscape Two-Column Grid:
//    - Left Column: Modular iPad widgets (Mini Calendar, Live Weather, Gauges, Media player, Quick toggles).
//    - Right Column: Stacked Notification Center with header, count badge, Clear All, and dismiss actions.
// 4. iPad Home Indicator:
//    - Signature bottom grabber bar pill to dismiss or swipe back up.
PanelWindow {
    id: root

    property bool open: false
    function toggle() { open = !open; }
    function show() { open = true; }
    function close() { open = false; }

    signal wallRequested
    signal prefsRequested

    // Screen height reference (always known, avoids 0-height first frame glitches)
    readonly property real screenH: root.screen?.height ?? 1200

    // Fluid Apple Spring slide-down animation
    property real t: 0.0

    NumberAnimation {
        id: openAnim
        target: root
        property: "t"
        to: 1.0
        duration: 450
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.16, 1.0, 0.3, 1.0]
    }

    NumberAnimation {
        id: closeAnim
        target: root
        property: "t"
        to: 0.0
        duration: 300
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.32, 0.0, 0.67, 0.0]
        onFinished: {
            if (!root.open) root.visible = false;
        }
    }

    onOpenChanged: {
        Sys.widgetsOpen = open;
        if (open) {
            SysStats.detailed = true;
            Weather.refresh();
            t = 0.0;
            root.visible = true;
            closeAnim.stop();
            openAnim.restart();
        } else {
            SysStats.detailed = false;
            openAnim.stop();
            closeAnim.restart();
        }
    }

    visible: open || t > 0
    anchors { top: true; bottom: true; right: true; left: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "glass-widgets"

    readonly property var bat: UPower.displayDevice
    readonly property var btDevs: Bluetooth.devices.values.filter(d => d.connected)
    SystemClock { id: sysClock; precision: SystemClock.Minutes }

    // Ambient dimming over underlying application windows while curtain descends
    Rectangle {
        id: backdrop
        anchors.fill: parent
        color: "#000000"
        opacity: 0.35 * root.t
        visible: root.t > 0
        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }
    }

    // Physical Sliding iPadOS Cover Sheet (Sweeps down from off the top screen edge)
    Item {
        id: sheet
        anchors.fill: parent
        visible: root.t > 0
        transform: Translate {
            y: -root.screenH * (1.0 - root.t)
        }

        // 1. Wallpaper Curtain: Peeks the desktop wallpaper!
        Rectangle {
            anchors.fill: parent
            color: "#0D1017"
        }

        Wall {
            id: wallCurtain
            anchors.fill: parent
            path: Theme.wallSrc(Theme.scr(root.screen?.name, "wall"))
            animate: false
        }

        // Gentle cinematic dark wash so text and glass cards pop crisply over any wallpaper
        Rectangle {
            anchors.fill: parent
            color: "#000000"
            opacity: 0.28
        }

        // Global dismiss click area for empty space on wallpaper
        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }

        // =====================================================================
        // 1. IPADOS CLOCK & DATE HEADER (Lock Screen Anchor)
        // =====================================================================
        Column {
            id: clockSection
            anchors.top: parent.top
            anchors.topMargin: Math.max(18, Math.round(parent.height * 0.04))
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 4
            z: 2

            // Date & Battery Status Capsule
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 12

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.formatDateTime(sysClock.date, "dddd, MMMM d")
                    font.family: Theme.ui
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                    color: "#FFFFFF"
                    style: Text.Raised
                    styleColor: Qt.rgba(0, 0, 0, 0.45)
                }

                // Battery status pill
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    height: 24
                    width: batCapsule.implicitWidth + 16
                    radius: 12
                    color: Qt.rgba(20 / 255, 26 / 255, 38 / 255, 0.85)
                    border.width: 1
                    border.color: Qt.rgba(255, 255, 255, 0.25)

                    Row {
                        id: batCapsule
                        anchors.centerIn: parent
                        spacing: 6
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: (root.bat && root.bat.state === UPowerDeviceState.Charging) ? "\u{F0E7}" : "\u{F0079}"
                            font.family: Theme.nf
                            font.pixelSize: 12
                            color: (root.bat && root.bat.state === UPowerDeviceState.Charging) ? Theme.cyan : "#FFFFFF"
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: `${Math.round(((root.bat ? root.bat.percentage : 1) ?? 1) * 100)}%`
                            font.family: Theme.ui
                            font.pixelSize: 12
                            font.weight: Font.Bold
                            color: "#FFFFFF"
                        }
                    }
                }
            }

            // Massive iPad Typographic Lockscreen Clock
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDateTime(sysClock.date, Theme.state.clock24 ? "hh:mm" : "h:mm")
                font.family: Theme.title
                font.pixelSize: 92
                font.weight: Font.Bold
                color: "#FFFFFF"
                style: Text.Raised
                styleColor: Qt.rgba(0, 0, 0, 0.45)
            }
        }

        // =====================================================================
        // 2. TWO-COLUMN IPADOS CARDS GRID (Widgets & Notifications)
        // =====================================================================
        Row {
            id: columnsRow
            anchors.top: clockSection.bottom
            anchors.topMargin: 20
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(1080, parent.width - 48)
            spacing: 20
            z: 1

            // -----------------------------------------------------------------
            // LEFT COLUMN: MODULAR IPAD WIDGETS
            // -----------------------------------------------------------------
            Column {
                width: (parent.width - 20) * 0.48
                spacing: 14

                // Row 1: Two Square 2x2 Widgets (Mini Calendar & Live Weather)
                Row {
                    width: parent.width
                    spacing: 12

                    // Square Widget A: Mini Calendar
                    GlassCard {
                        id: calWidget
                        width: (parent.width - 12) / 2
                        height: 168

                        property int monthOffset: 0
                        readonly property var curDate: new Date(sysClock.date.getFullYear(), sysClock.date.getMonth() + monthOffset, 1)
                        readonly property int curYear: curDate.getFullYear()
                        readonly property int curMonth: curDate.getMonth()
                        readonly property int daysInMonth: new Date(curYear, curMonth + 1, 0).getDate()
                        readonly property int firstDayOfWeek: (new Date(curYear, curMonth, 1).getDay() + 6) % 7

                        Column {
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 6

                            // Calendar Header
                            Item {
                                width: parent.width
                                height: 20

                                Text {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Qt.formatDateTime(calWidget.curDate, "MMM yyyy")
                                    font.family: Theme.ui
                                    font.pixelSize: 12
                                    font.weight: Font.Bold
                                    color: "#FFFFFF"
                                }

                                Row {
                                    spacing: 4
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter

                                    Rectangle {
                                        width: 18; height: 18; radius: 5
                                        color: hovPrev.containsMouse ? Qt.rgba(255, 255, 255, 0.25) : "transparent"
                                        Text { anchors.centerIn: parent; text: "\u{F0057}"; font.family: Theme.nf; font.pixelSize: 9; color: Qt.rgba(255, 255, 255, 0.85) }
                                        MouseArea { id: hovPrev; anchors.fill: parent; hoverEnabled: true; onClicked: calWidget.monthOffset-- }
                                    }
                                    Rectangle {
                                        width: 18; height: 18; radius: 5
                                        color: hovNext.containsMouse ? Qt.rgba(255, 255, 255, 0.25) : "transparent"
                                        Text { anchors.centerIn: parent; text: "\u{F0058}"; font.family: Theme.nf; font.pixelSize: 9; color: Qt.rgba(255, 255, 255, 0.85) }
                                        MouseArea { id: hovNext; anchors.fill: parent; hoverEnabled: true; onClicked: calWidget.monthOffset++ }
                                    }
                                }
                            }

                            // Day of week headers (M T W T F S S)
                            Row {
                                width: parent.width
                                Repeater {
                                    model: ["M", "T", "W", "T", "F", "S", "S"]
                                    Text {
                                        required property string modelData
                                        width: parent.width / 7
                                        horizontalAlignment: Text.AlignHCenter
                                        text: modelData
                                        font.family: Theme.ui
                                        font.pixelSize: 9
                                        font.weight: Font.Bold
                                        color: Qt.rgba(255, 255, 255, 0.50)
                                    }
                                }
                            }

                            // Day Grid (7 cols x 5 rows)
                            Grid {
                                columns: 7
                                width: parent.width
                                spacing: 1

                                Repeater {
                                    model: 35
                                    Item {
                                        required property int index
                                        readonly property int dayNum: index - calWidget.firstDayOfWeek + 1
                                        readonly property bool isCurrentMonth: dayNum >= 1 && dayNum <= calWidget.daysInMonth
                                        readonly property bool isToday: calWidget.monthOffset === 0 && dayNum === sysClock.date.getDate()

                                        width: parent.width / 7
                                        height: 18

                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: 18
                                            height: 18
                                            radius: 9
                                            color: isToday ? Theme.cyan : "transparent"

                                            Text {
                                                anchors.centerIn: parent
                                                text: isCurrentMonth ? String(dayNum) : ""
                                                font.family: Theme.ui
                                                font.pixelSize: 10
                                                font.weight: isToday ? Font.Bold : Font.Normal
                                                color: isToday ? Theme.bg : isCurrentMonth ? "#FFFFFF" : "transparent"
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Square Widget B: Live Weather
                    GlassCard {
                        width: (parent.width - 12) / 2
                        height: 168

                        Column {
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 8

                            Row {
                                width: parent.width
                                Text {
                                    text: "WEATHER"
                                    font.family: Theme.ui
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                    color: Qt.rgba(255, 255, 255, 0.65)
                                }
                                Item { width: 1; height: 1 }
                            }

                            Row {
                                spacing: 10
                                anchors.horizontalCenter: parent.horizontalCenter

                                Text {
                                    text: Weather.now ? Weather.glyph(Weather.now.code, Weather.now.day) : "\u{F0599}"
                                    font.family: Theme.nf
                                    font.pixelSize: 34
                                    color: Theme.cyan
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    text: `${Math.round(Weather.now?.temp ?? 22)}°`
                                    font.family: Theme.title
                                    font.pixelSize: 36
                                    font.weight: Font.Bold
                                    color: "#FFFFFF"
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            Column {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 2
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: Weather.now ? Weather.name(Weather.now.code).toUpperCase() : "CLEAR SKY"
                                    font.family: Theme.ui
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    color: "#FFFFFF"
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: Weather.days.length > 0 ? `H: ${Math.round(Weather.days[0].max)}°  L: ${Math.round(Weather.days[0].min)}°` : "H: 26°  L: 18°"
                                    font.family: Theme.ui
                                    font.pixelSize: 10
                                    color: Qt.rgba(255, 255, 255, 0.75)
                                }
                            }
                        }
                    }
                }

                // Row 2: Live System Stats Gauge (CPU / RAM / Disk)
                GlassCard {
                    width: parent.width
                    height: 96

                    Row {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 12

                        // CPU Gauge
                        Column {
                            width: (parent.width - 24) / 3
                            spacing: 5
                            anchors.verticalCenter: parent.verticalCenter

                            Text {
                                text: "CPU"
                                font.family: Theme.ui
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                color: Qt.rgba(255, 255, 255, 0.65)
                                anchors.horizontalCenter: parent.horizontalCenter
                            }
                            Text {
                                text: `${Math.round(SysStats.cpu * 100)}%`
                                font.family: Theme.title
                                font.pixelSize: 18
                                font.weight: Font.Bold
                                color: SysStats.cpu > 0.85 ? Theme.red : Theme.cyan
                                anchors.horizontalCenter: parent.horizontalCenter
                            }
                            Rectangle {
                                width: parent.width - 8
                                height: 4
                                radius: 2
                                color: Qt.rgba(255, 255, 255, 0.15)
                                anchors.horizontalCenter: parent.horizontalCenter
                                Rectangle {
                                    height: parent.height
                                    width: parent.width * Math.min(1, SysStats.cpu)
                                    radius: 2
                                    color: SysStats.cpu > 0.85 ? Theme.red : Theme.cyan
                                }
                            }
                        }

                        // RAM Memory Gauge
                        Column {
                            width: (parent.width - 24) / 3
                            spacing: 5
                            anchors.verticalCenter: parent.verticalCenter

                            Text {
                                text: "MEMORY"
                                font.family: Theme.ui
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                color: Qt.rgba(255, 255, 255, 0.65)
                                anchors.horizontalCenter: parent.horizontalCenter
                            }
                            Text {
                                text: `${Math.round(SysStats.mem * 100)}%`
                                font.family: Theme.title
                                font.pixelSize: 18
                                font.weight: Font.Bold
                                color: SysStats.mem > 0.90 ? Theme.red : Theme.lavender
                                anchors.horizontalCenter: parent.horizontalCenter
                            }
                            Rectangle {
                                width: parent.width - 8
                                height: 4
                                radius: 2
                                color: Qt.rgba(255, 255, 255, 0.15)
                                anchors.horizontalCenter: parent.horizontalCenter
                                Rectangle {
                                    height: parent.height
                                    width: parent.width * Math.min(1, SysStats.mem)
                                    radius: 2
                                    color: SysStats.mem > 0.90 ? Theme.red : Theme.lavender
                                }
                            }
                        }

                        // Storage Disk Gauge
                        Column {
                            width: (parent.width - 24) / 3
                            spacing: 5
                            anchors.verticalCenter: parent.verticalCenter

                            Text {
                                text: "STORAGE"
                                font.family: Theme.ui
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                color: Qt.rgba(255, 255, 255, 0.65)
                                anchors.horizontalCenter: parent.horizontalCenter
                            }
                            Text {
                                readonly property var rootDisk: SysStats.disks.find(d => d.mount === "/") ?? ({ used: 0.45 })
                                text: `${Math.round((rootDisk.used ?? 0.45) * 100)}%`
                                font.family: Theme.title
                                font.pixelSize: 18
                                font.weight: Font.Bold
                                color: Theme.accent
                                anchors.horizontalCenter: parent.horizontalCenter
                            }
                            Rectangle {
                                width: parent.width - 8
                                height: 4
                                radius: 2
                                color: Qt.rgba(255, 255, 255, 0.15)
                                anchors.horizontalCenter: parent.horizontalCenter
                                Rectangle {
                                    readonly property var rootDisk: SysStats.disks.find(d => d.mount === "/") ?? ({ used: 0.45 })
                                    height: parent.height
                                    width: parent.width * Math.min(1, rootDisk.used ?? 0.45)
                                    radius: 2
                                    color: Theme.accent
                                }
                            }
                        }
                    }
                }

                // Row 3: Now Playing Media Player Card
                GlassCard {
                    width: parent.width
                    height: 88

                    Row {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 12

                        // Music Album Art or Vinyl Badge
                        Rectangle {
                            width: 62
                            height: 62
                            radius: 14
                            color: Qt.rgba(30 / 255, 38 / 255, 54 / 255, 0.90)
                            border.width: 1
                            border.color: Qt.rgba(255, 255, 255, 0.22)
                            anchors.verticalCenter: parent.verticalCenter
                            clip: true

                            Image {
                                anchors.fill: parent
                                source: Media.player?.trackArtUrl ?? ""
                                fillMode: Image.PreserveAspectCrop
                                visible: !!Media.player?.trackArtUrl
                            }

                            Text {
                                anchors.centerIn: parent
                                text: "\u{F0025}"
                                font.family: Theme.nf
                                font.pixelSize: 26
                                color: Theme.cyan
                                visible: !Media.player?.trackArtUrl
                            }
                        }

                        // Track Info & Controls
                        Column {
                            width: parent.width - 86
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4

                            Text {
                                width: parent.width
                                text: Media.player?.trackTitle || "Not Playing"
                                font.family: Theme.ui
                                font.pixelSize: 13
                                font.weight: Font.Bold
                                color: "#FFFFFF"
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                text: Media.player?.trackArtist || "Apple Music / Spotify"
                                font.family: Theme.ui
                                font.pixelSize: 11
                                color: Qt.rgba(255, 255, 255, 0.70)
                                elide: Text.ElideRight
                            }

                            // Playback buttons
                            Row {
                                spacing: 18
                                anchors.right: parent.right

                                Text {
                                    text: "\u{F048}"
                                    font.family: Theme.nf
                                    font.pixelSize: 15
                                    color: Qt.rgba(255, 255, 255, 0.80)
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Media.player?.previous() }
                                }
                                Text {
                                    text: Media.playing ? "\u{F04C}" : "\u{F04B}"
                                    font.family: Theme.nf
                                    font.pixelSize: 16
                                    color: Theme.cyan
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Media.player?.playPause() }
                                }
                                Text {
                                    text: "\u{F051}"
                                    font.family: Theme.nf
                                    font.pixelSize: 15
                                    color: Qt.rgba(255, 255, 255, 0.80)
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Media.player?.next() }
                                }
                            }
                        }
                    }
                }

                // Row 4: Quick Toggles Control Strip
                Row {
                    width: parent.width
                    spacing: 10

                    QuickToggle {
                        width: (parent.width - 30) / 4
                        icon: "\u{F0599}"
                        label: "Night"
                        active: Sys.night
                        onClicked: Sys.toggleNight()
                    }
                    QuickToggle {
                        width: (parent.width - 30) / 4
                        icon: "\u{F0033}"
                        label: "DND"
                        active: Theme.state.dnd
                        onClicked: Theme.state.dnd = !Theme.state.dnd
                    }
                    QuickToggle {
                        width: (parent.width - 30) / 4
                        icon: "\u{F011B}"
                        label: "Game"
                        active: Rules.store.game
                        onClicked: Rules.store.game = !Rules.store.game
                    }
                    QuickToggle {
                        width: (parent.width - 30) / 4
                        icon: "\u{F03E}"
                        label: "Walls"
                        active: false
                        onClicked: { root.close(); root.wallRequested(); }
                    }
                }
            }

            // -----------------------------------------------------------------
            // RIGHT COLUMN: IPADOS NOTIFICATION CENTER
            // -----------------------------------------------------------------
            Column {
                width: (parent.width - 20) * 0.52
                spacing: 12

                // Header: Notification Center, Count Pill & Clear All
                Item {
                    width: parent.width
                    height: 28

                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Text {
                            text: "Notification Center"
                            font.family: Theme.ui
                            font.pixelSize: 14
                            font.weight: Font.Bold
                            color: "#FFFFFF"
                        }

                        Rectangle {
                            width: Math.max(22, notifCountText.implicitWidth + 12)
                            height: 20
                            radius: 10
                            color: Qt.rgba(112 / 255, 192 / 255, 208 / 255, 0.25)
                            border.width: 1
                            border.color: Theme.cyan
                            visible: Notes.list.length > 0
                            anchors.verticalCenter: parent.verticalCenter

                            Text {
                                id: notifCountText
                                anchors.centerIn: parent
                                text: String(Notes.list.length)
                                font.family: Theme.ui
                                font.pixelSize: 11
                                font.weight: Font.Bold
                                color: Theme.cyan
                            }
                        }
                    }

                    // Clear All Button Pill
                    Rectangle {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: 76
                        height: 26
                        radius: 13
                        color: hovClear.containsMouse ? Qt.rgba(255, 255, 255, 0.25) : Qt.rgba(255, 255, 255, 0.12)
                        border.width: 1
                        border.color: Qt.rgba(255, 255, 255, 0.25)
                        visible: Notes.list.length > 0

                        Text {
                            anchors.centerIn: parent
                            text: "Clear All"
                            font.family: Theme.ui
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: "#FFFFFF"
                        }
                        MouseArea {
                            id: hovClear
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Notes.clear()
                        }
                    }
                }

                // Stacked Notification Scroll Area
                Flickable {
                    width: parent.width
                    height: 402
                    contentHeight: notifStackCol.height + 20
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Column {
                        id: notifStackCol
                        width: parent.width
                        spacing: 10

                        // Empty State Card
                        GlassCard {
                            width: parent.width
                            height: 90
                            visible: Notes.list.length === 0

                            Row {
                                anchors.centerIn: parent
                                spacing: 12

                                Text {
                                    text: "\u{F0033}"
                                    font.family: Theme.nf
                                    font.pixelSize: 18
                                    color: Qt.rgba(255, 255, 255, 0.50)
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    text: "No Older Notifications"
                                    font.family: Theme.ui
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
                                    color: Qt.rgba(255, 255, 255, 0.65)
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                        }

                        // Notification Cards Stack
                        Repeater {
                            model: Notes.list

                            GlassCard {
                                id: notifCard
                                required property var modelData
                                width: notifStackCol.width
                                height: notifCol.height + 24

                                Column {
                                    id: notifCol
                                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
                                    spacing: 5

                                    Item {
                                        width: parent.width
                                        height: 20

                                        Row {
                                            anchors.left: parent.left
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 6

                                            Text {
                                                text: "\u{F0033}"
                                                font.family: Theme.nf
                                                font.pixelSize: 12
                                                color: Theme.cyan
                                                anchors.verticalCenter: parent.verticalCenter
                                            }

                                            Text {
                                                text: notifCard.modelData.appName || "Notification"
                                                font.family: Theme.ui
                                                font.pixelSize: 11
                                                font.weight: Font.Bold
                                                color: Theme.cyan
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                        }

                                        Text {
                                            anchors.right: closeNotif.left
                                            anchors.rightMargin: 10
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: Notes.ago(notifCard.modelData, sysClock.date.getTime())
                                            font.family: Theme.ui
                                            font.pixelSize: 10
                                            color: Qt.rgba(255, 255, 255, 0.55)
                                        }

                                        // Dismiss Notification Button
                                        Rectangle {
                                            id: closeNotif
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 20
                                            height: 20
                                            radius: 10
                                            color: hovCloseN.containsMouse ? Qt.rgba(255, 255, 255, 0.3) : Qt.rgba(255, 255, 255, 0.15)

                                            Text {
                                                anchors.centerIn: parent
                                                text: "\u{F00D}"
                                                font.family: Theme.nf
                                                font.pixelSize: 10
                                                color: "#FFFFFF"
                                            }
                                            MouseArea {
                                                id: hovCloseN
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: notifCard.modelData.dismiss()
                                            }
                                        }
                                    }

                                    Text {
                                        width: parent.width
                                        text: notifCard.modelData.summary || ""
                                        font.family: Theme.ui
                                        font.pixelSize: 13
                                        font.weight: Font.Bold
                                        color: "#FFFFFF"
                                        elide: Text.ElideRight
                                        visible: !!text
                                    }

                                    Text {
                                        width: parent.width
                                        text: notifCard.modelData.body || ""
                                        font.family: Theme.ui
                                        font.pixelSize: 11
                                        color: Qt.rgba(255, 255, 255, 0.85)
                                        wrapMode: Text.Wrap
                                        maximumLineCount: 3
                                        elide: Text.ElideRight
                                        visible: !!text
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // =====================================================================
        // 3. BOTTOM HOME INDICATOR (iPadOS signature grabber pill)
        // =====================================================================
        Rectangle {
            id: homeGrabber
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 14
            anchors.horizontalCenter: parent.horizontalCenter
            width: 140
            height: 5
            radius: 2.5
            color: hovGrab.containsMouse ? "#FFFFFF" : Qt.rgba(255, 255, 255, 0.6)

            Behavior on color { ColorAnimation { duration: 150 } }

            MouseArea {
                id: hovGrab
                anchors.fill: parent
                anchors.margins: -10
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.close()
            }
        }

        // Global Key Handler
        focus: true
        Keys.onEscapePressed: root.close()
    }

    // =========================================================================
    // COMPONENTS
    // =========================================================================

    // VisionOS / iPadOS Frosted Glass Card
    component GlassCard: Rectangle {
        id: gCard
        property bool specular: true
        radius: 20
        color: Qt.rgba(16 / 255, 22 / 255, 34 / 255, 0.72)
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(36 / 255, 46 / 255, 66 / 255, 0.82) }
            GradientStop { position: 0.25; color: Qt.rgba(22 / 255, 28 / 255, 42 / 255, 0.76) }
            GradientStop { position: 1.0; color: Qt.rgba(13 / 255, 17 / 255, 26 / 255, 0.70) }
        }
        border.width: 1
        border.color: Qt.rgba(255, 255, 255, 0.20)
        clip: true

        // Top specular refraction hairline (bright visionOS catch-light)
        Rectangle {
            anchors { left: parent.left; right: parent.right; top: parent.top }
            anchors.margins: 3
            height: 1.5
            radius: gCard.radius
            color: "#FFFFFF"
            opacity: 0.55
        }

        // Inner ambient highlight border
        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: gCard.radius - 1
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(255, 255, 255, 0.08)
        }

        // Specular cursor glow
        SpecularGlow {
            visible: gCard.specular
            glowRadius: 110
            maxOpacity: 0.40
        }
    }

    // Quick Action Toggle Button Component
    component QuickToggle: Rectangle {
        id: qToggle
        property string icon
        property string label
        property bool active: false
        signal clicked

        height: 48
        radius: 14
        color: active ? Theme.cyan : hovTog.containsMouse ? Qt.rgba(45 / 255, 56 / 255, 80 / 255, 0.90) : Qt.rgba(20 / 255, 26 / 255, 38 / 255, 0.75)
        border.width: 1
        border.color: active ? Theme.cyan : Qt.rgba(255, 255, 255, 0.20)

        // Top specular hairline
        Rectangle {
            anchors { left: parent.left; right: parent.right; top: parent.top }
            anchors.margins: 2
            height: 1
            radius: 14
            color: "#FFFFFF"
            opacity: qToggle.active ? 0.3 : 0.45
        }

        Behavior on color { ColorAnimation { duration: 180 } }

        Column {
            anchors.centerIn: parent
            spacing: 2

            Text {
                text: qToggle.icon
                font.family: Theme.nf
                font.pixelSize: 16
                color: qToggle.active ? Theme.bg : "#FFFFFF"
                anchors.horizontalCenter: parent.horizontalCenter
            }
            Text {
                text: qToggle.label
                font.family: Theme.ui
                font.pixelSize: 10
                font.weight: Font.DemiBold
                color: qToggle.active ? Theme.bg : Qt.rgba(255, 255, 255, 0.85)
                anchors.horizontalCenter: parent.horizontalCenter
            }
        }

        MouseArea {
            id: hovTog
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: qToggle.clicked()
        }
    }
}
