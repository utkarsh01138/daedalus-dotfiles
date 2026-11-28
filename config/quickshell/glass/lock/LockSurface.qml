import QtQuick
import QtQuick.Controls
import QtQuick.Shapes
import Quickshell
import Quickshell.Networking
import Quickshell.Services.Mpris
import Quickshell.Services.UPower
import Quickshell.Wayland
import qs
import qs.components
import qs.services
import qs.settings

// Profile 4: glass — iPadOS Lock Screen Continuity (Liquid Frosted Acrylic).
// Matches the Cover Sheet Notification Center with full visual continuity:
// 1. Wallpaper Curtain: Uses the user's wallpaper with cinematic 28% dark wash.
// 2. Lock Screen Typography: Massive 92px typographic clock, live date, and battery status capsule.
// 3. Two-Column Grid: Left modular widgets (Calendar, Weather, Gauges, Media) & Right notification stack.
// 4. VisionOS Password Authentication Pill: Luminous entry dots with fluid unlock slide-up exit.
WlSessionLockSurface {
    id: root

    required property var auth // { buffer, fail, busy, leaving, submit() } from lock.qml
    property string layout: "en"

    color: "#0D1017"

    SystemClock { id: sysClock; precision: SystemClock.Minutes }
    readonly property var bat: UPower.displayDevice
    property bool blink: true
    Timer { running: true; interval: 500; repeat: true; onTriggered: root.blink = !root.blink }

    // Fluid unlock exit animation: when auth succeeds (leaving), slides smoothly upward off-screen
    property real t: 1.0
    Behavior on t {
        NumberAnimation {
            duration: root.auth.leaving ? 420 : 700
            easing.type: Easing.BezierSpline
            easing.bezierCurve: [0.16, 1.0, 0.3, 1.0]
        }
    }
    Component.onCompleted: t = Qt.binding(() => root.auth.leaving ? 0.0 : 1.0)

    // Wave pulse during PAM verification
    property real wave: 0
    NumberAnimation on wave { running: root.auth.busy; from: 0; to: 1; duration: 700; loops: Animation.Infinite }

    Stage {
        id: stage
        anchors.fill: parent
        focus: true
        transform: Translate {
            y: -stage.height * (1.0 - root.t)
        }

        // Global Key Input Handler for PAM Authentication
        Keys.onPressed: e => {
            if (root.auth.leaving) return;
            if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) root.auth.submit();
            else if (e.key === Qt.Key_Escape) root.auth.buffer = "";
            else if (e.key === Qt.Key_Backspace) root.auth.buffer = root.auth.buffer.slice(0, -1);
            else if (e.text && e.text.charCodeAt(0) >= 32) { root.auth.buffer += e.text; root.auth.fail = false; }
            else return;
            e.accepted = true;
        }

        // 1. Wallpaper Backdrop (Continuity with Cover Sheet)
        Rectangle {
            anchors.fill: parent
            color: "#0D1017"
        }

        Wall {
            anchors.fill: parent
            path: Theme.wallSrc(Theme.scr(root.screen ? root.screen.name : "", "wall"))
            animate: false
        }

        Rectangle {
            anchors.fill: parent
            color: "#000000"
            opacity: 0.28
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
            anchors.topMargin: 18
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(1080, parent.width - 48)
            spacing: 20
            z: 1

            // -----------------------------------------------------------------
            // LEFT COLUMN: MODULAR IPAD WIDGETS
            // -----------------------------------------------------------------
            Column {
                width: (parent.width - 20) * 0.48
                spacing: 12

                // Row 1: Mini Calendar & Live Weather
                Row {
                    width: parent.width
                    spacing: 12

                    // Mini Calendar Widget
                    LockCard {
                        id: calWidget
                        width: (parent.width - 12) / 2
                        height: 156

                        readonly property var curDate: sysClock.date
                        readonly property int curYear: curDate.getFullYear()
                        readonly property int curMonth: curDate.getMonth()
                        readonly property int daysInMonth: new Date(curYear, curMonth + 1, 0).getDate()
                        readonly property int firstDayOfWeek: (new Date(curYear, curMonth, 1).getDay() + 6) % 7

                        Column {
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 4

                            Text {
                                text: Qt.formatDateTime(calWidget.curDate, "MMMM yyyy")
                                font.family: Theme.ui
                                font.pixelSize: 11
                                font.weight: Font.Bold
                                color: "#FFFFFF"
                            }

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
                                        font.pixelSize: 8
                                        font.weight: Font.Bold
                                        color: Qt.rgba(255, 255, 255, 0.50)
                                    }
                                }
                            }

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
                                        readonly property bool isToday: dayNum === sysClock.date.getDate()

                                        width: parent.width / 7
                                        height: 16

                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: 16; height: 16; radius: 8
                                            color: isToday ? Theme.cyan : "transparent"

                                            Text {
                                                anchors.centerIn: parent
                                                text: isCurrentMonth ? String(dayNum) : ""
                                                font.family: Theme.ui
                                                font.pixelSize: 9
                                                font.weight: isToday ? Font.Bold : Font.Normal
                                                color: isToday ? Theme.bg : isCurrentMonth ? "#FFFFFF" : "transparent"
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Live Weather Widget
                    LockCard {
                        width: (parent.width - 12) / 2
                        height: 156

                        Column {
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 6

                            Text {
                                text: "WEATHER"
                                font.family: Theme.ui
                                font.pixelSize: 9
                                font.weight: Font.Bold
                                color: Qt.rgba(255, 255, 255, 0.65)
                            }

                            Row {
                                spacing: 8
                                anchors.horizontalCenter: parent.horizontalCenter

                                Text {
                                    text: Weather.now ? Weather.glyph(Weather.now.code, Weather.now.day) : "\u{F0599}"
                                    font.family: Theme.nf
                                    font.pixelSize: 30
                                    color: Theme.cyan
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    text: `${Math.round(Weather.now?.temp ?? 22)}°`
                                    font.family: Theme.title
                                    font.pixelSize: 32
                                    font.weight: Font.Bold
                                    color: "#FFFFFF"
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            Column {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 1
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: Weather.now ? Weather.name(Weather.now.code).toUpperCase() : "CLEAR SKY"
                                    font.family: Theme.ui
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                    color: "#FFFFFF"
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: Weather.days.length > 0 ? `H: ${Math.round(Weather.days[0].max)}°  L: ${Math.round(Weather.days[0].min)}°` : "H: 26°  L: 18°"
                                    font.family: Theme.ui
                                    font.pixelSize: 9
                                    color: Qt.rgba(255, 255, 255, 0.75)
                                }
                            }
                        }
                    }
                }

                // Row 2: Live System Stats Gauge
                LockCard {
                    width: parent.width
                    height: 84

                    Row {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 12

                        // CPU
                        Column {
                            width: (parent.width - 24) / 3
                            spacing: 4
                            anchors.verticalCenter: parent.verticalCenter

                            Text {
                                text: "CPU"
                                font.family: Theme.ui
                                font.pixelSize: 9
                                font.weight: Font.Bold
                                color: Qt.rgba(255, 255, 255, 0.65)
                                anchors.horizontalCenter: parent.horizontalCenter
                            }
                            Text {
                                text: `${Math.round(SysStats.cpu * 100)}%`
                                font.family: Theme.title
                                font.pixelSize: 16
                                font.weight: Font.Bold
                                color: SysStats.cpu > 0.85 ? Theme.red : Theme.cyan
                                anchors.horizontalCenter: parent.horizontalCenter
                            }
                            Rectangle {
                                width: parent.width - 8
                                height: 3
                                radius: 1.5
                                color: Qt.rgba(255, 255, 255, 0.15)
                                anchors.horizontalCenter: parent.horizontalCenter
                                Rectangle {
                                    height: parent.height
                                    width: parent.width * Math.min(1, SysStats.cpu)
                                    radius: 1.5
                                    color: SysStats.cpu > 0.85 ? Theme.red : Theme.cyan
                                }
                            }
                        }

                        // Memory
                        Column {
                            width: (parent.width - 24) / 3
                            spacing: 4
                            anchors.verticalCenter: parent.verticalCenter

                            Text {
                                text: "MEMORY"
                                font.family: Theme.ui
                                font.pixelSize: 9
                                font.weight: Font.Bold
                                color: Qt.rgba(255, 255, 255, 0.65)
                                anchors.horizontalCenter: parent.horizontalCenter
                            }
                            Text {
                                text: `${Math.round(SysStats.mem * 100)}%`
                                font.family: Theme.title
                                font.pixelSize: 16
                                font.weight: Font.Bold
                                color: SysStats.mem > 0.90 ? Theme.red : Theme.lavender
                                anchors.horizontalCenter: parent.horizontalCenter
                            }
                            Rectangle {
                                width: parent.width - 8
                                height: 3
                                radius: 1.5
                                color: Qt.rgba(255, 255, 255, 0.15)
                                anchors.horizontalCenter: parent.horizontalCenter
                                Rectangle {
                                    height: parent.height
                                    width: parent.width * Math.min(1, SysStats.mem)
                                    radius: 1.5
                                    color: SysStats.mem > 0.90 ? Theme.red : Theme.lavender
                                }
                            }
                        }

                        // Storage
                        Column {
                            width: (parent.width - 24) / 3
                            spacing: 4
                            anchors.verticalCenter: parent.verticalCenter

                            Text {
                                text: "STORAGE"
                                font.family: Theme.ui
                                font.pixelSize: 9
                                font.weight: Font.Bold
                                color: Qt.rgba(255, 255, 255, 0.65)
                                anchors.horizontalCenter: parent.horizontalCenter
                            }
                            Text {
                                readonly property var rootDisk: SysStats.disks.find(d => d.mount === "/") ?? ({ used: 0.45 })
                                text: `${Math.round((rootDisk.used ?? 0.45) * 100)}%`
                                font.family: Theme.title
                                font.pixelSize: 16
                                font.weight: Font.Bold
                                color: Theme.accent
                                anchors.horizontalCenter: parent.horizontalCenter
                            }
                            Rectangle {
                                width: parent.width - 8
                                height: 3
                                radius: 1.5
                                color: Qt.rgba(255, 255, 255, 0.15)
                                anchors.horizontalCenter: parent.horizontalCenter
                                Rectangle {
                                    readonly property var rootDisk: SysStats.disks.find(d => d.mount === "/") ?? ({ used: 0.45 })
                                    height: parent.height
                                    width: parent.width * Math.min(1, rootDisk.used ?? 0.45)
                                    radius: 1.5
                                    color: Theme.accent
                                }
                            }
                        }
                    }
                }

                // Row 3: Now Playing Media Card
                LockCard {
                    width: parent.width
                    height: 76

                    Row {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 10

                        Rectangle {
                            width: 54; height: 54; radius: 12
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
                                visible: !Media.player?.trackArtUrl
                                text: "\u{F0025}"
                                font.family: Theme.nf
                                font.pixelSize: 22
                                color: Theme.cyan
                            }
                        }

                        Column {
                            width: parent.width - 64 - 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 3

                            Text {
                                width: parent.width
                                text: Media.player?.trackTitle || "Not Playing"
                                font.family: Theme.ui
                                font.pixelSize: 12
                                font.weight: Font.Bold
                                color: "#FFFFFF"
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                text: Media.player?.trackArtist || "Daedalus Session"
                                font.family: Theme.ui
                                font.pixelSize: 10
                                color: Qt.rgba(255, 255, 255, 0.70)
                                elide: Text.ElideRight
                            }

                            Row {
                                spacing: 4
                                Rectangle {
                                    width: 6; height: 6; radius: 3
                                    color: Media.playing ? Theme.cyan : Theme.mute
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    text: Media.playing ? "Playing" : "Quiet"
                                    font.family: Theme.ui
                                    font.pixelSize: 9
                                    color: Media.playing ? Theme.cyan : Theme.mute
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                        }
                    }
                }
            }

            // -----------------------------------------------------------------
            // RIGHT COLUMN: NOTIFICATION CENTER STACK
            // -----------------------------------------------------------------
            Column {
                width: (parent.width - 20) * 0.52
                spacing: 10

                // Header
                Row {
                    spacing: 8
                    Text {
                        text: "Notification Center"
                        font.family: Theme.ui
                        font.pixelSize: 13
                        font.weight: Font.Bold
                        color: "#FFFFFF"
                    }

                    Rectangle {
                        width: Math.max(20, notifCountText.implicitWidth + 10)
                        height: 18
                        radius: 9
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
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            color: Theme.cyan
                        }
                    }
                }

                // Scrollable Notifications Stack
                Flickable {
                    width: parent.width
                    height: 300
                    contentHeight: notifCol.height + 10
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Column {
                        id: notifCol
                        width: parent.width
                        spacing: 8

                        // Empty State
                        LockCard {
                            width: parent.width
                            height: 76
                            visible: Notes.list.length === 0

                            Row {
                                anchors.centerIn: parent
                                spacing: 10
                                Text { text: "\u{F0033}"; font.family: Theme.nf; font.pixelSize: 16; color: Qt.rgba(255, 255, 255, 0.5) }
                                Text { text: "No Older Notifications"; font.family: Theme.ui; font.pixelSize: 12; color: Qt.rgba(255, 255, 255, 0.6) }
                            }
                        }

                        // Notifications Stack
                        Repeater {
                            model: Notes.list

                            LockCard {
                                required property var modelData
                                width: notifCol.width
                                height: notifCardCol.height + 20

                                Column {
                                    id: notifCardCol
                                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
                                    spacing: 4

                                    Row {
                                        width: parent.width
                                        spacing: 6
                                        Text { text: "\u{F0033}"; font.family: Theme.nf; font.pixelSize: 11; color: Theme.cyan }
                                        Text { text: modelData.appName || "Notification"; font.family: Theme.ui; font.pixelSize: 11; font.weight: Font.Bold; color: Theme.cyan }
                                    }
                                    Text {
                                        width: parent.width
                                        text: modelData.summary || ""
                                        font.family: Theme.ui
                                        font.pixelSize: 12
                                        font.weight: Font.Bold
                                        color: "#FFFFFF"
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        width: parent.width
                                        text: modelData.body || ""
                                        font.family: Theme.ui
                                        font.pixelSize: 10
                                        color: Qt.rgba(255, 255, 255, 0.85)
                                        wrapMode: Text.Wrap
                                        maximumLineCount: 2
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // =====================================================================
        // 3. VISIONOS FROSTED GLASS PASSWORD AUTHENTICATION PILL (Bottom Anchor)
        // =====================================================================
        Column {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 26 }
            spacing: 8
            z: 3

            Rectangle {
                id: pwdPill
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.max(300, 70 + root.auth.buffer.length * 20)
                height: 48
                radius: 24
                color: Qt.rgba(20 / 255, 26 / 255, 38 / 255, 0.88)
                border.width: 1
                border.color: root.auth.fail ? Theme.red : root.auth.buffer.length > 0 ? Theme.cyan : Qt.rgba(255, 255, 255, 0.22)
                clip: true

                Behavior on border.color { ColorAnimation { duration: 180 } }
                Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                // Top specular hairline
                Rectangle {
                    anchors { left: parent.left; right: parent.right; top: parent.top }
                    anchors.margins: 2
                    height: 1.5
                    radius: parent.radius
                    color: "#FFFFFF"
                    opacity: 0.55
                }

                // Password Empty Placeholder
                Row {
                    visible: root.auth.buffer.length === 0
                    anchors.centerIn: parent
                    spacing: 8

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\u{F023}" // Lock glyph
                        font.family: Theme.nf
                        font.pixelSize: 13
                        color: Qt.rgba(255, 255, 255, 0.60)
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Enter Password to Unlock"
                        font.family: Theme.ui
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: Qt.rgba(255, 255, 255, 0.60)
                    }
                }

                // Password Active Typing Dots
                Row {
                    visible: root.auth.buffer.length > 0
                    anchors.centerIn: parent
                    spacing: 10

                    Repeater {
                        id: typedDots
                        model: Math.min(root.auth.buffer.length, 16)
                        Rectangle {
                            required property int index
                            anchors.verticalCenter: parent.verticalCenter
                            width: 10; height: 10; radius: 5
                            color: root.auth.fail ? Theme.red : "#FFFFFF"
                            opacity: root.auth.busy && Math.abs(root.wave * (typedDots.count + 2) - 1 - index) > 1.2 ? 0.35 : 1.0

                            NumberAnimation on scale { from: 0.3; to: 1.0; duration: 150; easing.type: Easing.OutBack }
                        }
                    }

                    // Pulsing Cyan Caret
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 2
                        height: 20
                        radius: 1
                        color: Theme.cyan
                        opacity: root.blink ? 1 : 0
                    }
                }

                // Shake Animation on Authentication Failure
                SequentialAnimation {
                    id: shakeAnim
                    loops: 2
                    NumberAnimation { target: pwdPill; property: "anchors.horizontalCenterOffset"; to: -10; duration: 45 }
                    NumberAnimation { target: pwdPill; property: "anchors.horizontalCenterOffset"; to: 10; duration: 75 }
                    NumberAnimation { target: pwdPill; property: "anchors.horizontalCenterOffset"; to: 0; duration: 45 }
                }

                Connections {
                    target: root.auth
                    function onFailChanged() { if (root.auth.fail) shakeAnim.restart(); }
                }
            }

            // Auth status hint
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.auth.busy ? "Verifying password…" : root.auth.fail ? "Incorrect password · Try again" : ""
                font.family: Theme.ui
                font.pixelSize: 11
                font.weight: Font.Medium
                color: root.auth.fail ? Theme.red : Theme.cyan
                visible: !!text
            }
        }
    }

    // VisionOS / iPadOS Glass Card for Lock Screen Widgets
    component LockCard: Rectangle {
        id: lCard
        radius: 18
        color: Qt.rgba(16 / 255, 22 / 255, 34 / 255, 0.75)
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(36 / 255, 46 / 255, 66 / 255, 0.82) }
            GradientStop { position: 0.25; color: Qt.rgba(22 / 255, 28 / 255, 42 / 255, 0.76) }
            GradientStop { position: 1.0; color: Qt.rgba(13 / 255, 17 / 255, 26 / 255, 0.70) }
        }
        border.width: 1
        border.color: Qt.rgba(255, 255, 255, 0.20)
        clip: true

        // Top specular hairline
        Rectangle {
            anchors { left: parent.left; right: parent.right; top: parent.top }
            anchors.margins: 3
            height: 1.5
            radius: lCard.radius
            color: "#FFFFFF"
            opacity: 0.55
        }
    }
}
