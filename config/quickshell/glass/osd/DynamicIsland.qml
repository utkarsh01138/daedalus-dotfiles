import QtQuick
import QtQuick.Controls
import QtQuick.Shapes
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Services.Mpris
import Quickshell.Services.UPower
import qs
import qs.components
import qs.services
import qs.settings

// Profile 4: glass — Dynamic Island & Live Activities (macOS / visionOS liquid frosted acrylic).
// Centered at the top of the screen as the primary intelligent island on WlrLayer.Overlay.
// Fully unified: replaces static bar center pill with a single organic morphing island.
// Modes:
// 0. "idle":
//    - Compact 116px pill displaying 6 interactive workspace dots with active workspace indicator.
//    - Clicking a dot switches workspace; clicking pill empty area opens Mission Control; mouse wheel scrolls workspaces.
// 1. "compact-media":
//    - Fluidly expands to ~230px when music/media is playing.
//    - Displays album art thumbnail, scrolling track title, and 4-bar live dancing equalizer.
// 2. "expanded-media":
//    - Expands on hover or click into full visionOS acrylic media card (380 × 138px).
//    - Interactive progress seekbar, time codes, track info, and playback transport controls.
// 3. "vol" & "bri":
//    - Smooth 280px hardware HUD slider with icon and percent readout on volume or brightness changes.
// 4. "bat":
//    - Power and battery connection HUD showing charging status and percentage.
// 5. "bt":
//    - Bluetooth connection pill showing connected audio device and battery level.
// 6. "mute":
//    - Audio muted status pill.
// 7. "notif":
//    - VisionOS floating notification banner (400px) that blooms downward from the island on incoming alerts.
PanelWindow {
    id: root

    property string mode: "idle" // "idle" | "compact-media" | "expanded-media" | "vol" | "bri" | "bat" | "mute" | "notif" | "bt"
    property real val: 0
    property bool armed: false
    property var currentNotif: null
    property string btDevName: ""
    property int btDevBat: -1

    // Initial arming delay to prevent startup notification/OSD bursts
    Timer { running: true; interval: 1400; onTriggered: root.armed = true }

    // OSD auto-dismiss timer
    Timer {
        id: dismissT
        interval: 2200
        onTriggered: {
            if (root.mode === "vol" || root.mode === "bri" || root.mode === "bat" || root.mode === "mute" || root.mode === "bt") {
                root.settleState();
            }
        }
    }

    // Notification banner auto-dismiss timer (pauses while hovered)
    Timer {
        id: notifDismissT
        interval: 4500
        running: root.mode === "notif" && !hovArea.containsMouse
        onTriggered: root.settleState()
    }

    // Hover collapse delay for expanded media player
    Timer {
        id: collapseT
        interval: 350
        onTriggered: {
            if (root.mode === "expanded-media" && !hovArea.containsMouse) {
                root.settleState();
            }
        }
    }

    // Settle cleanly back to compact media if playing, or idle workspace dots
    function settleState() {
        if (Media.playing && Media.player && Media.player.trackTitle) {
            mode = "compact-media";
        } else {
            mode = "idle";
        }
    }

    function trigger(m, v) {
        if (!armed) return;
        mode = m;
        val = Math.max(0, Math.min(1, v));
        dismissT.interval = 2200;
        dismissT.restart();
    }

    function showNotification(n) {
        if (!armed || !n) return;
        currentNotif = n;
        mode = "notif";
        notifDismissT.restart();
    }

    Component.onCompleted: root.settleState()

    // Hardware Audio & Brightness listeners
    Connections {
        target: (Sys.sink && Sys.sink.audio) ? Sys.sink.audio : null
        function onVolumeChanged() { root.trigger("vol", Sys.muted ? 0 : Sys.vol); }
        function onMutedChanged() { root.trigger(Sys.muted ? "mute" : "vol", Sys.vol); }
    }
    Connections {
        target: Sys
        function onBriChanged() { root.trigger("bri", Sys.bri); }
    }

    // Battery / Power connection
    readonly property var bat: UPower.displayDevice
    Connections {
        target: root.bat ?? null
        function onStateChanged() {
            if (!root.armed) return;
            root.trigger("bat", (root.bat && root.bat.percentage !== undefined) ? root.bat.percentage : 1);
        }
    }

    // Media / Song playback connection
    Connections {
        target: Media
        function onPlayingChanged() {
            if (!root.armed) return;
            if (Media.playing) {
                if (root.mode === "idle" || root.mode === "") {
                    root.mode = "compact-media";
                }
            } else if (root.mode === "compact-media") {
                dismissT.interval = 2500;
                dismissT.restart();
            }
        }
        function onTrackChanged() {
            if (!root.armed || !Media.player || !Media.player.trackTitle) return;
            if (root.mode !== "expanded-media" && root.mode !== "notif") {
                root.mode = "compact-media";
            }
        }
    }

    // Incoming Notification listener from Notes service
    Connections {
        target: Notes
        function onArrived(n) {
            root.showNotification(n);
        }
    }

    // Bluetooth connection listener
    property int prevBtCount: 0
    Timer {
        interval: 1500
        running: true
        repeat: true
        onTriggered: {
            if (!root.armed) return;
            const connectedDevs = Bluetooth.devices.values.filter(d => d.connected);
            if (connectedDevs.length > root.prevBtCount && root.prevBtCount >= 0) {
                const newDev = connectedDevs[connectedDevs.length - 1];
                root.btDevName = newDev.name || "Bluetooth Audio";
                root.btDevBat = newDev.batteryAvailable ? Math.round(newDev.batteryPercentage * 100) : -1;
                root.mode = "bt";
                dismissT.interval = 3500;
                dismissT.restart();
            }
            root.prevBtCount = connectedDevs.length;
        }
    }

    // Window layout & geometry
    visible: island.opacity > 0
    anchors { top: true; left: true; right: true }
    implicitHeight: 220
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "glass-island"

    // Only the exact pill boundaries intercept mouse clicks / hovers
    mask: Region {
        item: (island.opacity > 0 && !Sys.widgetsOpen) ? island : null
    }

    // =========================================================================
    // DYNAMIC ISLAND CONTAINER
    // =========================================================================
    Rectangle {
        id: island
        anchors.horizontalCenter: parent.horizontalCenter
        y: (root.mode === "expanded-media" || root.mode === "notif") ? 6 : Math.round((44 - height) / 2)
        opacity: Sys.widgetsOpen ? 0.0 : 1.0

        width: {
            if (root.mode === "expanded-media") return 380;
            if (root.mode === "notif") return 400;
            if (root.mode === "compact-media") return Math.min(270, Math.max(190, mediaChipRow.implicitWidth + 28));
            if (root.mode === "bat") return 260;
            if (root.mode === "bt") return 280;
            if (root.mode === "mute") return 210;
            if (root.mode === "vol" || root.mode === "bri") return 280;
            return 116; // idle workspace dots
        }

        height: {
            if (root.mode === "expanded-media") return 138;
            if (root.mode === "notif") return Math.min(108, Math.max(68, notifCol.implicitHeight + 20));
            if (root.mode === "compact-media") return 32;
            if (root.mode === "idle") return 32;
            return 34; // vol, bri, bat, bt, mute
        }

        radius: {
            if (root.mode === "expanded-media" || root.mode === "notif") return 22;
            return height / 2;
        }

        color: (root.mode === "idle") ? (hovArea.containsMouse ? Theme.s1 : Theme.s1) : Qt.rgba(13 / 255, 16 / 255, 23 / 255, 0.88)
        border.width: 1
        border.color: hovArea.containsMouse ? Theme.cyan : (root.mode === "idle" ? Theme.s3 : Qt.rgba(255, 255, 255, 0.20))
        clip: true

        // Apple Bezier fluid physics across all dimensions
        Behavior on y { NumberAnimation { duration: 320; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.16, 1.0, 0.3, 1.0] } }
        Behavior on opacity { NumberAnimation { duration: 200 } }
        Behavior on width { NumberAnimation { duration: 320; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.16, 1.0, 0.3, 1.0] } }
        Behavior on height { NumberAnimation { duration: 320; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.16, 1.0, 0.3, 1.0] } }
        Behavior on radius { NumberAnimation { duration: 300 } }
        Behavior on color { ColorAnimation { duration: 200 } }
        Behavior on border.color { ColorAnimation { duration: 180 } }



        // Specular cursor glow
        SpecularGlow {
            glowRadius: 100
            maxOpacity: 0.35
        }

        // Main Mouse Interaction Area
        MouseArea {
            id: hovArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: (root.mode === "compact-media" || root.mode === "notif" || root.mode === "idle") ? Qt.PointingHandCursor : Qt.ArrowCursor

            onEntered: {
                if (root.mode === "compact-media") {
                    collapseT.stop();
                    root.mode = "expanded-media";
                }
            }
            onExited: {
                if (root.mode === "expanded-media") {
                    collapseT.restart();
                }
            }
            onClicked: {
                if (root.mode === "idle") {
                    Hyprland.dispatch('hl.dsp.global("shell:mission")');
                } else if (root.mode === "compact-media") {
                    root.mode = "expanded-media";
                } else if (root.mode === "notif") {
                    if (root.currentNotif) root.currentNotif.dismiss();
                    root.settleState();
                }
            }
            onWheel: wheel => {
                if (wheel.angleDelta.y > 0) {
                    Hyprland.dispatch('hl.dsp.focus({ workspace = "m-1" })');
                } else if (wheel.angleDelta.y < 0) {
                    Hyprland.dispatch('hl.dsp.focus({ workspace = "m+1" })');
                }
            }
        }

        // =====================================================================
        // 0. IDLE STATE: WORKSPACE INDICATOR DOTS
        // =====================================================================
        Row {
            id: wsDotsRow
            opacity: root.mode === "idle" ? 1.0 : 0.0
            visible: opacity > 0
            anchors.centerIn: parent
            spacing: 6

            Behavior on opacity { NumberAnimation { duration: 180 } }

            Repeater {
                model: 6
                Rectangle {
                    id: dotItem
                    required property int index
                    readonly property int wsId: index + 1
                    readonly property bool isCurrent: {
                        if (Hyprland.focusedMonitor && Hyprland.focusedMonitor.activeWorkspace) {
                            return Hyprland.focusedMonitor.activeWorkspace.id === wsId;
                        }
                        return wsId === 1;
                    }

                    width: isCurrent ? 14 : 6
                    height: 6
                    radius: 3
                    color: isCurrent ? Theme.cyan : Qt.rgba(255, 255, 255, 0.28)

                    Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutQuad } }
                    Behavior on color { ColorAnimation { duration: 180 } }

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -5
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Hyprland.dispatch(`hl.dsp.focus({ workspace = "${dotItem.wsId}" })`)
                    }
                }
            }
        }

        // =====================================================================
        // 1. LIVE ACTIVITY: COMPACT MEDIA PILL (Active Playback Notch)
        // =====================================================================
        Row {
            id: mediaChipRow
            opacity: root.mode === "compact-media" ? 1.0 : 0.0
            visible: opacity > 0
            anchors.centerIn: parent
            spacing: 8

            Behavior on opacity { NumberAnimation { duration: 180 } }

            // Mini Album Thumbnail / Vinyl Icon
            Rectangle {
                width: 20
                height: 20
                radius: 5
                color: Qt.rgba(255, 255, 255, 0.12)
                anchors.verticalCenter: parent.verticalCenter
                clip: true

                Image {
                    anchors.fill: parent
                    source: (Media.player && Media.player.trackArtUrl) ? Media.player.trackArtUrl : ""
                    fillMode: Image.PreserveAspectCrop
                    visible: !!(Media.player && Media.player.trackArtUrl)
                }
                Text {
                    anchors.centerIn: parent
                    visible: !(Media.player && Media.player.trackArtUrl)
                    text: "\u{F0025}"
                    font.family: Theme.nf
                    font.pixelSize: 11
                    color: Theme.lavender
                }
            }

            // Track title
            Text {
                width: Math.min(140, implicitWidth)
                text: (Media.player && Media.player.trackTitle) ? Media.player.trackTitle : "Not Playing"
                font.family: Theme.ui
                font.pixelSize: 11
                font.weight: Font.DemiBold
                color: "#FFFFFF"
                elide: Text.ElideRight
                anchors.verticalCenter: parent.verticalCenter
            }

            // Live Dancing Audio Waveform Bars
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2.5

                Repeater {
                    model: 4
                    Rectangle {
                        required property int index
                        width: 2.5
                        height: 5 + (index === 1 ? 8 : index === 2 ? 11 : index === 3 ? 7 : 4)
                        radius: 1.25
                        color: index % 2 === 0 ? Theme.cyan : Theme.lavender
                        anchors.verticalCenter: parent.verticalCenter

                        SequentialAnimation on height {
                            running: Media.playing && root.mode === "compact-media"
                            loops: Animation.Infinite
                            NumberAnimation { from: 4; to: 14 - index * 2; duration: 240 + index * 55; easing.type: Easing.InOutQuad }
                            NumberAnimation { from: 14 - index * 2; to: 4; duration: 240 + index * 55; easing.type: Easing.InOutQuad }
                        }
                    }
                }
            }
        }

        // =====================================================================
        // 2. LIVE ACTIVITY: EXPANDED MEDIA PLAYER CARD
        // =====================================================================
        Column {
            id: expandedMediaCol
            opacity: root.mode === "expanded-media" ? 1.0 : 0.0
            visible: opacity > 0
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8

            Behavior on opacity { NumberAnimation { duration: 180 } }

            // Top Row: Album art, Title, Artist, and status badge
            Row {
                width: parent.width
                spacing: 12

                Rectangle {
                    width: 46
                    height: 46
                    radius: 10
                    color: Qt.rgba(255, 255, 255, 0.12)
                    border.width: 1
                    border.color: Qt.rgba(255, 255, 255, 0.22)
                    clip: true
                    anchors.verticalCenter: parent.verticalCenter

                    Image {
                        anchors.fill: parent
                        source: (Media.player && Media.player.trackArtUrl) ? Media.player.trackArtUrl : ""
                        fillMode: Image.PreserveAspectCrop
                        visible: !!(Media.player && Media.player.trackArtUrl)
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: !(Media.player && Media.player.trackArtUrl)
                        text: "\u{F0025}"
                        font.family: Theme.nf
                        font.pixelSize: 20
                        color: Theme.cyan
                    }
                }

                Column {
                    width: parent.width - 46 - 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Text {
                        width: parent.width
                        text: (Media.player && Media.player.trackTitle) ? Media.player.trackTitle : "Unknown Track"
                        font.family: Theme.ui
                        font.pixelSize: 13
                        font.weight: Font.Bold
                        color: "#FFFFFF"
                        elide: Text.ElideRight
                    }

                    Text {
                        width: parent.width
                        text: (Media.player && Media.player.trackArtist) ? Media.player.trackArtist : "Quiet Session"
                        font.family: Theme.ui
                        font.pixelSize: 11
                        color: Qt.rgba(255, 255, 255, 0.70)
                        elide: Text.ElideRight
                    }

                    Row {
                        spacing: 6
                        Rectangle {
                            width: 6; height: 6; radius: 3
                            color: Media.playing ? Theme.cyan : Theme.mute
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: Media.playing ? "Playing" : "Paused"
                            font.family: Theme.ui
                            font.pixelSize: 9
                            font.weight: Font.DemiBold
                            color: Media.playing ? Theme.cyan : Theme.mute
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }
            }

            // Middle Row: Interactive Progress Seekbar
            Column {
                width: parent.width
                spacing: 3

                Rectangle {
                    id: seekTrack
                    width: parent.width
                    height: 4
                    radius: 2
                    color: Qt.rgba(255, 255, 255, 0.18)

                    Rectangle {
                        readonly property real prog: (Media.player && Media.player.lengthSupported && Media.player.length > 0) ? (Media.position / Media.player.length) : 0
                        width: parent.width * Math.max(0, Math.min(1, prog))
                        height: parent.height
                        radius: 2
                        color: Theme.cyan
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            if ((Media.player && Media.player.lengthSupported && Media.player.length > 0)) {
                                const frac = Math.max(0, Math.min(1, mouse.x / seekTrack.width));
                                Media.player.position = frac * Media.player.length;
                            }
                        }
                    }
                }

                Item {
                    width: parent.width
                    height: posTimeLabel.implicitHeight

                    Text {
                        id: posTimeLabel
                        anchors.left: parent.left
                        text: Media.time(Media.position)
                        font.family: Theme.mono
                        font.pixelSize: 9
                        color: Theme.sub
                    }
                    Text {
                        anchors.right: parent.right
                        text: (Media.player && Media.player.lengthSupported) ? Media.time(Media.player.length) : "--:--"
                        font.family: Theme.mono
                        font.pixelSize: 9
                        color: Theme.sub
                    }
                }
            }

            // Bottom Row: Transport Controls
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 24

                Text {
                    text: "\u{F048}"
                    font.family: Theme.nf
                    font.pixelSize: 15
                    color: Qt.rgba(255, 255, 255, 0.85)
                    anchors.verticalCenter: parent.verticalCenter
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { if (Media.player) Media.player.previous(); } }
                }

                Rectangle {
                    width: 32
                    height: 32
                    radius: 16
                    color: Theme.cyan
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        anchors.centerIn: parent
                        text: Media.playing ? "\u{F04C}" : "\u{F04B}"
                        font.family: Theme.nf
                        font.pixelSize: 14
                        color: Theme.bg
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { if (Media.player) Media.player.playPause(); } }
                }

                Text {
                    text: "\u{F051}"
                    font.family: Theme.nf
                    font.pixelSize: 15
                    color: Qt.rgba(255, 255, 255, 0.85)
                    anchors.verticalCenter: parent.verticalCenter
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { if (Media.player) Media.player.next(); } }
                }
            }
        }

        // =====================================================================
        // 3. FLOATING NOTIFICATION BANNER
        // =====================================================================
        Column {
            id: notifCol
            opacity: root.mode === "notif" ? 1.0 : 0.0
            visible: opacity > 0
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
            spacing: 4

            Behavior on opacity { NumberAnimation { duration: 160 } }

            // Header line: App icon, App name, Time, Close button
            Item {
                width: parent.width
                height: 18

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
                        text: (root.currentNotif && root.currentNotif.appName) ? root.currentNotif.appName : "Notification"
                        font.family: Theme.ui
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: Theme.cyan
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: "· now"
                        font.family: Theme.ui
                        font.pixelSize: 10
                        color: Qt.rgba(255, 255, 255, 0.50)
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                // Close / dismiss button
                Rectangle {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18
                    height: 18
                    radius: 9
                    color: hovCloseNotif.containsMouse ? Qt.rgba(255, 255, 255, 0.3) : Qt.rgba(255, 255, 255, 0.12)

                    Text {
                        anchors.centerIn: parent
                        text: "\u{F00D}"
                        font.family: Theme.nf
                        font.pixelSize: 10
                        color: "#FFFFFF"
                    }
                    MouseArea {
                        id: hovCloseNotif
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.currentNotif) root.currentNotif.dismiss();
                            root.settleState();
                        }
                    }
                }
            }

            // Summary / Title
            Text {
                width: parent.width
                text: (root.currentNotif && root.currentNotif.summary) ? root.currentNotif.summary : ""
                font.family: Theme.ui
                font.pixelSize: 13
                font.weight: Font.Bold
                color: "#FFFFFF"
                elide: Text.ElideRight
                visible: !!text
            }

            // Message Body
            Text {
                width: parent.width
                text: (root.currentNotif && root.currentNotif.body) ? root.currentNotif.body : ""
                font.family: Theme.ui
                font.pixelSize: 11
                color: Qt.rgba(255, 255, 255, 0.85)
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                visible: !!text
            }
        }

        // =====================================================================
        // 4. HARDWARE VOLUME & BRIGHTNESS HUD
        // =====================================================================
        Row {
            id: osdVolBriRow
            opacity: (root.mode === "vol" || root.mode === "bri") ? 1.0 : 0.0
            visible: opacity > 0
            anchors.centerIn: parent
            spacing: 12
            width: parent.width - 32

            Behavior on opacity { NumberAnimation { duration: 160 } }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.mode === "bri" ? "\u{F00E0}" : (Sys.muted || root.val === 0 ? "\u{F075F}" : root.val < 0.4 ? "\u{F057F}" : "\u{F057E}")
                font.family: Theme.nf
                font.pixelSize: 15
                color: root.mode === "bri" ? Theme.yellow : Theme.cyan
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 24 - 46
                height: 8
                radius: 4
                color: Qt.rgba(255, 255, 255, 0.16)
                clip: true

                Rectangle {
                    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                    width: Math.max(6, parent.width * root.val)
                    radius: 4
                    color: root.mode === "bri" ? Theme.yellow : Theme.cyan

                    Behavior on width { NumberAnimation { duration: 90; easing.type: Easing.OutQuad } }
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: `${Math.round(root.val * 100)}%`
                font.family: Theme.mono
                font.pixelSize: 11
                font.weight: Font.Bold
                color: Theme.fg
            }
        }

        // =====================================================================
        // 5. BATTERY / POWER HUD
        // =====================================================================
        Row {
            id: batRow
            opacity: root.mode === "bat" ? 1.0 : 0.0
            visible: opacity > 0
            anchors.centerIn: parent
            spacing: 10

            Behavior on opacity { NumberAnimation { duration: 160 } }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: (root.bat && root.bat.state === UPowerDeviceState.Charging) ? "\u{F0E7}" : "\u{F0079}"
                font.family: Theme.nf
                font.pixelSize: 15
                color: (root.bat && root.bat.state === UPowerDeviceState.Charging) ? Theme.cyan : (((root.bat && root.bat.percentage !== undefined) ? root.bat.percentage : 1) <= 0.20 ? Theme.red : Theme.green)
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1

                Text {
                    text: (root.bat && root.bat.state === UPowerDeviceState.Charging) ? "Charging" : "On Battery"
                    font.family: Theme.ui
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    color: Theme.fg
                }
                Text {
                    text: `${Math.round(((root.bat && root.bat.percentage !== undefined) ? root.bat.percentage : 1) * 100)}% Available`
                    font.family: Theme.ui
                    font.pixelSize: 10
                    color: Theme.sub
                }
            }
        }

        // =====================================================================
        // 6. BLUETOOTH CONNECTION PILL
        // =====================================================================
        Row {
            id: btRow
            opacity: root.mode === "bt" ? 1.0 : 0.0
            visible: opacity > 0
            anchors.centerIn: parent
            spacing: 10

            Behavior on opacity { NumberAnimation { duration: 160 } }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "\u{F0078}" // Headphone / BT icon
                font.family: Theme.nf
                font.pixelSize: 16
                color: Theme.cyan
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1

                Text {
                    text: root.btDevName || "Headphones Connected"
                    font.family: Theme.ui
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    color: Theme.fg
                }
                Text {
                    text: root.btDevBat >= 0 ? `Battery: ${root.btDevBat}%` : "Connected & Ready"
                    font.family: Theme.ui
                    font.pixelSize: 10
                    color: Theme.sub
                }
            }
        }

        // =====================================================================
        // 7. MUTE HUD
        // =====================================================================
        Row {
            id: muteRow
            opacity: root.mode === "mute" ? 1.0 : 0.0
            visible: opacity > 0
            anchors.centerIn: parent
            spacing: 8

            Behavior on opacity { NumberAnimation { duration: 160 } }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "\u{F075F}"
                font.family: Theme.nf
                font.pixelSize: 15
                color: Theme.red
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Audio Muted"
                font.family: Theme.ui
                font.pixelSize: 12
                font.weight: Font.Bold
                color: Theme.fg
            }
        }
    }
}
