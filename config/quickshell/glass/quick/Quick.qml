import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Networking
import Quickshell.Services.Notifications
import Quickshell.Services.Pipewire
import Quickshell.Wayland
import qs
import qs.components
import qs.settings
import qs.services

// Profile 4: glass — macOS Sequoia / Tahoe Control Center (Smoked Charcoal / Milk Frosted Glass).
// Uses separate unblurred fullscreen scrim + tightly bounded native Hyprland blurred panel.
Scope {
    id: root

    signal powerRequested
    signal settingsRequested

    property bool open: false
    property bool peeked: false
    property bool editing: false
    property string pick: "" // "wifi" | "bt" | "anemoi" | ""
    readonly property bool visible: t > 0

    function toggle() { peeked = false; if (open) close(); else open = true; }
    function close() { open = false; pick = ""; editing = false; }
    function pin() { peeked = false; }
    function peek() {
        if (open) return;
        peeked = true;
        open = true;
    }
    function openWith(k) {
        editing = false;
        if (open && pick === k) {
            close();
            return;
        }
        pick = k;
        open = true;
    }

    property real t: open ? 1 : 0
    Behavior on t { NumberAnimation { duration: 240; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.16, 1.0, 0.3, 1.0] } }

    readonly property var wifi: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var net: (wifi && wifi.networks) ? wifi.networks.values.find(n => n.connected) : null
    readonly property var bt: Bluetooth.defaultAdapter
    readonly property var btDev: Bluetooth.devices.values.find(d => d.connected) ?? null

    // Shared translucent glass surface tokens
    readonly property real panelAlpha: Math.max(0.48, Math.min(0.95, Theme.state.quickOpacity !== undefined ? Theme.state.quickOpacity : 0.64))
    readonly property color panelBg: Theme.light
        ? Qt.rgba(244 / 255, 246 / 255, 252 / 255, Math.min(0.90, panelAlpha + 0.08))
        : Qt.rgba(20 / 255, 22 / 255, 28 / 255, panelAlpha)
    readonly property color cardBg: Theme.light ? Qt.rgba(0, 0, 0, 0.05) : Qt.rgba(255, 255, 255, 0.08)
    readonly property color cardActiveBg: Theme.light ? Qt.rgba(0, 0, 0, 0.10) : Qt.rgba(255, 255, 255, 0.14)
    readonly property color cardBorder: Theme.light ? Qt.rgba(0, 0, 0, 0.12) : Qt.rgba(255, 255, 255, 0.16)
    readonly property color subText: Theme.light ? Qt.rgba(17 / 255, 24 / 255, 39 / 255, 0.62) : Qt.rgba(255, 255, 255, 0.65)
    readonly property color iconCircleOff: Theme.light ? Qt.rgba(0, 0, 0, 0.09) : Qt.rgba(255, 255, 255, 0.13)

    readonly property var squircleOpts: [
        { id: "night",   label: "Night Light",     icon: "\u{F0599}" },
        { id: "mission", label: "Mission Control", icon: "\u{F0379}" },
        { id: "shot",    label: "Screenshot",      icon: "\u{F0100}" },
        { id: "note",    label: "Quick Note",      icon: "\u{F02D}"  },
        { id: "anemoi",  label: "Atmosphere",      icon: "\u{F0598}" },
        { id: "lock",    label: "Lock Screen",     icon: "\u{F033E}" },
        { id: "wall",    label: "Wallpapers",      icon: "\u{F03E0}" }
    ]

    function squircleActive(id) {
        if (id === "night") return Sys.night;
        if (id === "anemoi") return !!Theme.state.anemoi;
        return false;
    }

    function squircleIcon(id) {
        const hit = squircleOpts.find(o => o.id === id);
        return hit ? hit.icon : "\u{F0599}";
    }

    function squircleLabel(id) {
        const hit = squircleOpts.find(o => o.id === id);
        return hit ? hit.label : id;
    }

    function squircleColor(id) {
        if (id === "night" && Sys.night) return "#FF9F0A";
        if (id === "anemoi" && Theme.state.anemoi) return Theme.cyan;
        return Theme.fg;
    }

    function runSquircle(id) {
        if (id === "night") {
            Sys.toggleNight();
        } else if (id === "anemoi") {
            Theme.state.anemoi = !Theme.state.anemoi;
        } else if (id === "mission") {
            root.close();
            Hyprland.dispatch('hl.dsp.global("shell:mission")');
        } else if (id === "shot") {
            root.close();
            Hyprland.dispatch('hl.dsp.global("shell:shot")');
        } else if (id === "note") {
            root.close();
            Hyprland.dispatch('hl.dsp.global("shell:quickNote")');
        } else if (id === "lock") {
            root.close();
            Quickshell.execDetached(["rice", "lock"]);
        } else if (id === "wall") {
            root.close();
            Hyprland.dispatch('hl.dsp.global("shell:wall")');
        }
    }

    function cycleSquircle(slot) {
        const cur = slot === 1 ? (Theme.state.ccSquircle1 || "night") : (Theme.state.ccSquircle2 || "mission");
        const idx = squircleOpts.findIndex(o => o.id === cur);
        const next = squircleOpts[(idx + 1) % squircleOpts.length].id;
        if (slot === 1) Theme.state.ccSquircle1 = next;
        else Theme.state.ccSquircle2 = next;
    }

    // Crisp Apple SF-Symbol-inspired custom vector glyph component for Control Center
    component CcGlyph: Item {
        id: g
        property string kind: "dark" // "dark" | "moon" | "night" | "mission" | "airplay"
        property color col: "#FFFFFF"
        width: 18
        height: 18
        onColChanged: cvs.requestPaint()
        onKindChanged: cvs.requestPaint()

        Canvas {
            id: cvs
            anchors.fill: parent
            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                ctx.strokeStyle = g.col;
                ctx.fillStyle = g.col;
                ctx.lineCap = "round";
                ctx.lineJoin = "round";

                const w = width, h = height, cx = w / 2, cy = h / 2;

                if (g.kind === "dark") {
                    // Half-filled contrast circle (Apple Dark Mode symbol)
                    const r = 6.8;
                    ctx.lineWidth = 1.6;
                    ctx.beginPath();
                    ctx.arc(cx, cy, r, 0, Math.PI * 2);
                    ctx.stroke();

                    ctx.beginPath();
                    ctx.arc(cx, cy, r, Math.PI * 0.5, Math.PI * 1.5);
                    ctx.closePath();
                    ctx.fill();
                } else if (g.kind === "moon") {
                    // Apple Focus crescent moon
                    ctx.beginPath();
                    ctx.arc(cx, cy, 6.5, 0, Math.PI * 2);
                    ctx.fill();
                    ctx.globalCompositeOperation = "destination-out";
                    ctx.beginPath();
                    ctx.arc(cx + 3.4, cy - 2.6, 5.2, 0, Math.PI * 2);
                    ctx.fill();
                    ctx.globalCompositeOperation = "source-over";
                } else if (g.kind === "night") {
                    // Apple Night Shift sun-crescent / warm sun rays
                    ctx.lineWidth = 1.5;
                    ctx.beginPath();
                    ctx.arc(cx, cy, 3.6, 0, Math.PI * 2);
                    ctx.fill();
                    for (let i = 0; i < 8; i++) {
                        const a = i * Math.PI / 4;
                        ctx.beginPath();
                        ctx.moveTo(cx + Math.cos(a) * 5.6, cy + Math.sin(a) * 5.6);
                        ctx.lineTo(cx + Math.cos(a) * 7.6, cy + Math.sin(a) * 7.6);
                        ctx.stroke();
                    }
                } else if (g.kind === "mission") {
                    // Overlapping screens (Mission Control / Display arrangement)
                    ctx.lineWidth = 1.5;
                    ctx.beginPath();
                    ctx.roundedRect(2, 2.5, 10, 8.5, 2, 2);
                    ctx.stroke();
                    ctx.beginPath();
                    ctx.roundedRect(6, 7, 10, 8.5, 2, 2);
                    ctx.stroke();
                } else if (g.kind === "airplay") {
                    // AirPlay audio waves + triangle
                    ctx.lineWidth = 1.5;
                    ctx.beginPath();
                    ctx.arc(cx, cy + 1, 6.4, Math.PI * 0.82, Math.PI * 2.18);
                    ctx.stroke();
                    ctx.beginPath();
                    ctx.arc(cx, cy + 1, 3.5, Math.PI * 0.85, Math.PI * 2.15);
                    ctx.stroke();
                    ctx.beginPath();
                    ctx.moveTo(cx, cy + 2);
                    ctx.lineTo(cx - 3.6, cy + 6.8);
                    ctx.lineTo(cx + 3.6, cy + 6.8);
                    ctx.closePath();
                    ctx.fill();
                }
            }
        }
    }

    // 1. Unblurred Backdrop Scrim on Top Layer (leaves top 44px bar interactive, strictly below Overlay win)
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
            color: "#000000"
            opacity: 0.30 * root.t
            MouseArea {
                anchors.fill: parent
                onClicked: root.close()
            }
        }
    }

    // 2. Tightly Bounded Control Center Window on Overlay Layer (always strictly above scrimWin!)
    PanelWindow {
        id: win
        visible: root.t > 0
        anchors { top: true; right: true }
        margins {
            top: 46
            right: 12
        }
        implicitWidth: 356
        implicitHeight: Math.max(460, (win.screen ? win.screen.height : 1080) - 52)
        mask: Region { item: panel }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.open && !root.peeked ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "glass-quick"

        // Floating Control Center Card
        Rectangle {
            id: panel
            y: Math.round((1.0 - root.t) * (-10))
            width: 356
            height: Math.min((win.screen ? win.screen.height : 1080) - 64, (root.editing ? editCol.height : col.height) + 28)
            radius: 26
            color: root.panelBg
            border.width: 1
            border.color: root.cardBorder
            opacity: root.t
            clip: true

            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.16, 1.0, 0.3, 1.0] } }
            Behavior on color { ColorAnimation { duration: 180 } }

            // Subtle dynamic specular cursor glow
            SpecularGlow {
                glowRadius: 130
                maxOpacity: Theme.light ? 0.16 : 0.24
            }

            // =================================================================
            // VIEW 1: STANDARD CONTROL CENTER GRID
            // =================================================================
            Flickable {
                id: flick
                visible: !root.editing
                anchors { fill: parent; margins: 14 }
                contentHeight: col.height
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: col
                    width: parent.width // 328px
                    spacing: 10

                    // =========================================================
                    // SECTION 1: TOP 2-COLUMN GRID
                    // =========================================================
                    Row {
                        width: parent.width
                        spacing: 10

                        // LEFT COLUMN (Wi-Fi, Bluetooth, Caffeine)
                        Column {
                            width: 159
                            spacing: 8

                            // 1. Wi-Fi Capsule
                            Rectangle {
                                width: parent.width
                                height: 48
                                radius: 24
                                color: Networking.wifiEnabled ? root.cardActiveBg : root.cardBg
                                border.width: 1
                                border.color: root.cardBorder
                                clip: true

                                Row {
                                    anchors { fill: parent; margins: 6; leftMargin: 7 }
                                    spacing: 9

                                    Rectangle {
                                        width: 34
                                        height: 34
                                        radius: 17
                                        color: Networking.wifiEnabled ? "#FFFFFF" : root.iconCircleOff
                                        anchors.verticalCenter: parent.verticalCenter

                                        Text {
                                            anchors.centerIn: parent
                                            text: Networking.wifiEnabled ? "\u{F05A9}" : "\u{F05AA}"
                                            font.family: Theme.nf
                                            font.pixelSize: 15
                                            color: Networking.wifiEnabled ? "#007AFF" : Theme.fg
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: Networking.wifiEnabled = !Networking.wifiEnabled
                                        }
                                    }

                                    Column {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - 34 - 9
                                        spacing: 1

                                        Text {
                                            text: "Wi-Fi"
                                            font.family: Theme.ui
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                            color: Theme.fg
                                        }
                                        Text {
                                            width: parent.width
                                            text: !Networking.wifiEnabled ? "Off" : (root.net ? root.net.name : "On")
                                            font.family: Theme.ui
                                            font.pixelSize: 10
                                            color: root.subText
                                            elide: Text.ElideRight
                                        }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    anchors.leftMargin: 45
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.pin();
                                        root.pick = (root.pick === "wifi" ? "" : "wifi");
                                    }
                                }
                            }

                            // 2. Bluetooth Capsule
                            Rectangle {
                                width: parent.width
                                height: 48
                                radius: 24
                                color: (root.bt && root.bt.enabled) ? root.cardActiveBg : root.cardBg
                                border.width: 1
                                border.color: root.cardBorder
                                clip: true

                                Row {
                                    anchors { fill: parent; margins: 6; leftMargin: 7 }
                                    spacing: 9

                                    Rectangle {
                                        width: 34
                                        height: 34
                                        radius: 17
                                        color: (root.bt && root.bt.enabled) ? "#FFFFFF" : root.iconCircleOff
                                        anchors.verticalCenter: parent.verticalCenter

                                        Text {
                                            anchors.centerIn: parent
                                            text: (root.bt && root.bt.enabled) ? "\u{F00AF}" : "\u{F00B2}"
                                            font.family: Theme.nf
                                            font.pixelSize: 15
                                            color: (root.bt && root.bt.enabled) ? "#007AFF" : Theme.fg
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: if (root.bt) root.bt.enabled = !root.bt.enabled
                                        }
                                    }

                                    Column {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - 34 - 9
                                        spacing: 1

                                        Text {
                                            text: "Bluetooth"
                                            font.family: Theme.ui
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                            color: Theme.fg
                                        }
                                        Text {
                                            width: parent.width
                                            text: !(root.bt && root.bt.enabled) ? "Off" : (root.btDev ? root.btDev.name : "On")
                                            font.family: Theme.ui
                                            font.pixelSize: 10
                                            color: root.subText
                                            elide: Text.ElideRight
                                        }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    anchors.leftMargin: 45
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.pin();
                                        root.pick = (root.pick === "bt" ? "" : "bt");
                                    }
                                }
                            }

                            // 3. Caffeine Capsule
                            Rectangle {
                                visible: Theme.state.ccShowCaffeine !== false
                                width: parent.width
                                height: 48
                                radius: 24
                                color: Sys.caffeine ? root.cardActiveBg : root.cardBg
                                border.width: 1
                                border.color: root.cardBorder
                                clip: true

                                Row {
                                    anchors { fill: parent; margins: 6; leftMargin: 7 }
                                    spacing: 9

                                    Rectangle {
                                        width: 34
                                        height: 34
                                        radius: 17
                                        color: Sys.caffeine ? "#FFFFFF" : root.iconCircleOff
                                        anchors.verticalCenter: parent.verticalCenter

                                        Text {
                                            anchors.centerIn: parent
                                            text: "\u{F0F4}"
                                            font.family: Theme.nf
                                            font.pixelSize: 15
                                            color: Sys.caffeine ? "#FF9500" : Theme.fg
                                        }
                                    }

                                    Column {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - 34 - 9
                                        spacing: 1

                                        Text {
                                            text: "Caffeine"
                                            font.family: Theme.ui
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                            color: Theme.fg
                                        }
                                        Text {
                                            text: Sys.caffeine ? "Active" : "Off"
                                            font.family: Theme.ui
                                            font.pixelSize: 10
                                            color: root.subText
                                        }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Sys.toggleCaffeine()
                                }
                            }
                        }

                        // RIGHT COLUMN (Now Playing Card + 2 Customizable Squircles)
                        Column {
                            width: 159
                            spacing: 8

                            // Now Playing Card (clean borderless macOS transport glyphs)
                            Rectangle {
                                visible: Theme.state.ccShowMedia !== false
                                width: parent.width
                                height: 104
                                radius: 20
                                color: root.cardBg
                                border.width: 1
                                border.color: root.cardBorder
                                clip: true

                                Column {
                                    anchors { fill: parent; margins: 11 }
                                    spacing: 8

                                    Row {
                                        width: parent.width
                                        spacing: 8

                                        Rectangle {
                                            width: 38
                                            height: 38
                                            radius: 8
                                            color: root.iconCircleOff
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
                                                text: "\u{F0022}"
                                                font.family: Theme.nf
                                                font.pixelSize: 16
                                                color: Theme.mute
                                            }
                                        }

                                        Column {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: parent.width - 38 - 8
                                            spacing: 1

                                            Text {
                                                width: parent.width
                                                text: (Media.player && Media.player.trackTitle) ? Media.player.trackTitle : "Not Playing"
                                                font.family: Theme.ui
                                                font.pixelSize: 11
                                                font.weight: Font.DemiBold
                                                color: Theme.fg
                                                elide: Text.ElideRight
                                            }
                                            Text {
                                                width: parent.width
                                                text: (Media.player && Media.player.trackArtist) ? Media.player.trackArtist : "Quiet Session"
                                                font.family: Theme.ui
                                                font.pixelSize: 10
                                                color: root.subText
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }

                                    // Clean macOS borderless transport glyphs
                                    Row {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        spacing: 22

                                        Text {
                                            text: "\u{F048}"
                                            font.family: Theme.nf
                                            font.pixelSize: 14
                                            color: Theme.fg
                                            opacity: hovMPrev.containsMouse ? 1.0 : 0.78
                                            anchors.verticalCenter: parent.verticalCenter
                                            MouseArea {
                                                id: hovMPrev
                                                anchors.fill: parent
                                                anchors.margins: -6
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: { if (Media.player) Media.player.previous(); }
                                            }
                                        }

                                        Text {
                                            text: Media.playing ? "\u{F04C}" : "\u{F04B}"
                                            font.family: Theme.nf
                                            font.pixelSize: 16
                                            color: Theme.fg
                                            opacity: hovMPlay.containsMouse ? 1.0 : 0.95
                                            anchors.verticalCenter: parent.verticalCenter
                                            MouseArea {
                                                id: hovMPlay
                                                anchors.fill: parent
                                                anchors.margins: -6
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: { if (Media.player) Media.player.playPause(); }
                                            }
                                        }

                                        Text {
                                            text: "\u{F051}"
                                            font.family: Theme.nf
                                            font.pixelSize: 14
                                            color: Theme.fg
                                            opacity: hovMNext.containsMouse ? 1.0 : 0.78
                                            anchors.verticalCenter: parent.verticalCenter
                                            MouseArea {
                                                id: hovMNext
                                                anchors.fill: parent
                                                anchors.margins: -6
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: { if (Media.player) Media.player.next(); }
                                            }
                                        }
                                    }
                                }
                            }

                            // 2 Customizable Squircle Buttons (default: Night Light & Mission Control)
                            Row {
                                width: parent.width
                                spacing: 8

                                // Squircle 1
                                Rectangle {
                                    readonly property string actId: Theme.state.ccSquircle1 || "night"
                                    readonly property bool actOn: root.squircleActive(actId)
                                    width: (parent.width - 8) / 2
                                    height: 48
                                    radius: 16
                                    color: actOn ? root.cardActiveBg : (hovSq1.containsMouse ? root.cardActiveBg : root.cardBg)
                                    border.width: 1
                                    border.color: actOn ? root.squircleColor(actId) : root.cardBorder

                                    CcGlyph {
                                        visible: parent.actId === "night" || parent.actId === "mission"
                                        anchors.centerIn: parent
                                        kind: parent.actId
                                        col: root.squircleColor(parent.actId)
                                    }
                                    Text {
                                        visible: parent.actId !== "night" && parent.actId !== "mission"
                                        anchors.centerIn: parent
                                        text: root.squircleIcon(parent.actId)
                                        font.family: Theme.nf
                                        font.pixelSize: 17
                                        color: root.squircleColor(parent.actId)
                                    }

                                    MouseArea {
                                        id: hovSq1
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.runSquircle(parent.actId)
                                    }
                                }

                                // Squircle 2
                                Rectangle {
                                    readonly property string actId: Theme.state.ccSquircle2 || "mission"
                                    readonly property bool actOn: root.squircleActive(actId)
                                    width: (parent.width - 8) / 2
                                    height: 48
                                    radius: 16
                                    color: actOn ? root.cardActiveBg : (hovSq2.containsMouse ? root.cardActiveBg : root.cardBg)
                                    border.width: 1
                                    border.color: actOn ? root.squircleColor(actId) : root.cardBorder

                                    CcGlyph {
                                        visible: parent.actId === "night" || parent.actId === "mission"
                                        anchors.centerIn: parent
                                        kind: parent.actId
                                        col: root.squircleColor(parent.actId)
                                    }
                                    Text {
                                        visible: parent.actId !== "night" && parent.actId !== "mission"
                                        anchors.centerIn: parent
                                        text: root.squircleIcon(parent.actId)
                                        font.family: Theme.nf
                                        font.pixelSize: 17
                                        color: root.squircleColor(parent.actId)
                                    }

                                    MouseArea {
                                        id: hovSq2
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.runSquircle(parent.actId)
                                    }
                                }
                            }
                        }
                    }

                    // Expandable Inline Sub-Menu Picker (Wi-Fi / Bluetooth)
                    Picker {
                        width: parent.width
                        kind: root.pick
                        onTouched: root.pin()
                    }

                    // Optional Atmosphere / Anemoi Capsule (enabled in Edit Controls)
                    Rectangle {
                        visible: Theme.state.ccShowAnemoi === true
                        width: parent.width
                        height: 48
                        radius: 24
                        color: Theme.state.anemoi ? root.cardActiveBg : root.cardBg
                        border.width: 1
                        border.color: root.cardBorder
                        clip: true

                        Row {
                            anchors { fill: parent; margins: 6; leftMargin: 7 }
                            spacing: 9

                            Rectangle {
                                width: 34
                                height: 34
                                radius: 17
                                color: Theme.state.anemoi ? "#FFFFFF" : root.iconCircleOff
                                anchors.verticalCenter: parent.verticalCenter

                                Text {
                                    anchors.centerIn: parent
                                    text: "\u{F0598}"
                                    font.family: Theme.nf
                                    font.pixelSize: 15
                                    color: Theme.state.anemoi ? Theme.cyan : Theme.fg
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Theme.state.anemoi = !Theme.state.anemoi
                                }
                            }

                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 34 - 40
                                spacing: 1

                                Text {
                                    text: "Atmosphere"
                                    font.family: Theme.ui
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    color: Theme.fg
                                }
                                Text {
                                    text: Theme.state.anemoi ? (Theme.state.anemoiMode || "auto") : "Off"
                                    font.family: Theme.ui
                                    font.pixelSize: 10
                                    color: root.subText
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            anchors.leftMargin: 45
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.pin();
                                root.pick = (root.pick === "anemoi" ? "" : "anemoi");
                            }
                        }
                    }

                    AnemoiPicker {
                        width: parent.width
                        visible: root.pick === "anemoi"
                        onTouched: root.pin()
                    }

                    // =========================================================
                    // SECTION 2: SYSTEM STATES (DARK MODE + FOCUS)
                    // =========================================================
                    Row {
                        width: parent.width
                        spacing: 10

                        // Dark Mode Capsule (half-filled circle vector symbol)
                        Rectangle {
                            id: darkTile
                            readonly property bool isDark: !Theme.light
                            width: (Theme.state.ccShowFocus !== false) ? (parent.width - 10) / 2 : parent.width
                            height: 48
                            radius: 24
                            color: isDark ? Qt.rgba(242 / 255, 242 / 255, 247 / 255, 0.94) : root.cardBg
                            border.width: 1
                            border.color: isDark ? "#FFFFFF" : root.cardBorder
                            clip: true

                            Behavior on color { ColorAnimation { duration: 180 } }

                            Row {
                                anchors { fill: parent; margins: 6; leftMargin: 7 }
                                spacing: 9

                                Rectangle {
                                    width: 34
                                    height: 34
                                    radius: 17
                                    color: darkTile.isDark ? "#0D1017" : root.iconCircleOff
                                    anchors.verticalCenter: parent.verticalCenter

                                    CcGlyph {
                                        anchors.centerIn: parent
                                        kind: "dark"
                                        col: darkTile.isDark ? "#FFFFFF" : Theme.fg
                                    }
                                }

                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - 34 - 9
                                    spacing: 1

                                    Text {
                                        text: "Dark Mode"
                                        font.family: Theme.ui
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        color: darkTile.isDark ? "#0D1017" : Theme.fg
                                    }
                                    Text {
                                        text: darkTile.isDark ? "On" : "Off"
                                        font.family: Theme.ui
                                        font.pixelSize: 10
                                        color: darkTile.isDark ? "#48484A" : root.subText
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Theme.setLight(!Theme.light)
                            }
                        }

                        // Focus / DND Capsule (crescent moon vector symbol)
                        Rectangle {
                            visible: Theme.state.ccShowFocus !== false
                            width: (parent.width - 10) / 2
                            height: 48
                            radius: 24
                            color: Theme.state.dnd ? root.cardActiveBg : root.cardBg
                            border.width: 1
                            border.color: root.cardBorder
                            clip: true

                            Row {
                                anchors { fill: parent; margins: 6; leftMargin: 7 }
                                spacing: 9

                                Rectangle {
                                    width: 34
                                    height: 34
                                    radius: 17
                                    color: Theme.state.dnd ? "#AF52DE" : root.iconCircleOff
                                    anchors.verticalCenter: parent.verticalCenter

                                    CcGlyph {
                                        anchors.centerIn: parent
                                        kind: "moon"
                                        col: Theme.state.dnd ? "#FFFFFF" : Theme.fg
                                    }
                                }

                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - 34 - 9
                                    spacing: 1

                                    Text {
                                        text: "Focus"
                                        font.family: Theme.ui
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        color: Theme.fg
                                    }
                                    Text {
                                        text: Theme.state.dnd ? "On" : "Off"
                                        font.family: Theme.ui
                                        font.pixelSize: 10
                                        color: root.subText
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Theme.state.dnd = !Theme.state.dnd
                            }
                        }
                    }

                    // =========================================================
                    // SECTION 3: SLIM MACOS TAHOE HARDWARE SLIDERS
                    // =========================================================
                    // Display Brightness Card
                    Rectangle {
                        width: parent.width
                        height: 60
                        radius: 18
                        color: root.cardBg
                        border.width: 1
                        border.color: root.cardBorder
                        clip: true

                        Column {
                            anchors { fill: parent; leftMargin: 12; rightMargin: 12; topMargin: 9; bottomMargin: 9 }
                            spacing: 7

                            Text {
                                text: "Display"
                                font.family: Theme.ui
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                color: Theme.fg
                            }

                            Row {
                                width: parent.width
                                spacing: 10

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "\u{F00E0}"
                                    font.family: Theme.nf
                                    font.pixelSize: 12
                                    color: root.subText
                                }

                                Item {
                                    id: briTrack
                                    width: parent.width - 44
                                    height: 18
                                    anchors.verticalCenter: parent.verticalCenter

                                    // Slim 6px macOS slider track
                                    Rectangle {
                                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                                        height: 6
                                        radius: 3
                                        color: Theme.light ? Qt.rgba(0, 0, 0, 0.14) : Qt.rgba(255, 255, 255, 0.20)

                                        Rectangle {
                                            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                                            width: Math.max(6, parent.width * Sys.bri)
                                            radius: 3
                                            color: Theme.light ? "#007AFF" : "#FFFFFF"
                                        }
                                    }

                                    // Crisp circular thumb knob
                                    Rectangle {
                                        id: briThumb
                                        width: 16
                                        height: 16
                                        radius: 8
                                        x: Math.max(0, Math.min(briTrack.width - width, briTrack.width * Sys.bri - width / 2))
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: "#FFFFFF"
                                        border.width: 0.5
                                        border.color: Qt.rgba(0, 0, 0, 0.25)
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        cursorShape: Qt.PointingHandCursor
                                        property bool dragging: false
                                        function setBri(e) {
                                            root.pin();
                                            const v = Math.max(0.05, Math.min(1.0, e.x / briTrack.width));
                                            Sys.setBri(v);
                                        }
                                        onPressed: e => { dragging = true; setBri(e); }
                                        onPositionChanged: e => { if (dragging) setBri(e); }
                                        onReleased: dragging = false
                                    }
                                }

                                CcGlyph {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 15
                                    height: 15
                                    kind: "night"
                                    col: Theme.fg
                                }
                            }
                        }
                    }

                    // Sound Volume Card
                    Rectangle {
                        width: parent.width
                        height: 60
                        radius: 18
                        color: root.cardBg
                        border.width: 1
                        border.color: root.cardBorder
                        clip: true

                        Column {
                            anchors { fill: parent; leftMargin: 12; rightMargin: 12; topMargin: 9; bottomMargin: 9 }
                            spacing: 7

                            Text {
                                text: "Sound"
                                font.family: Theme.ui
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                color: Theme.fg
                            }

                            Row {
                                width: parent.width
                                spacing: 10

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Sys.muted ? "\u{F075F}" : "\u{F057F}"
                                    font.family: Theme.nf
                                    font.pixelSize: 13
                                    color: Sys.muted ? Theme.mute : root.subText
                                    MouseArea {
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Sys.toggleMute()
                                    }
                                }

                                Item {
                                    id: volTrack
                                    width: parent.width - 74
                                    height: 18
                                    anchors.verticalCenter: parent.verticalCenter

                                    readonly property real level: Sys.muted ? 0 : Sys.vol

                                    // Slim 6px macOS slider track
                                    Rectangle {
                                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                                        height: 6
                                        radius: 3
                                        color: Theme.light ? Qt.rgba(0, 0, 0, 0.14) : Qt.rgba(255, 255, 255, 0.20)

                                        Rectangle {
                                            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                                            width: Math.max(6, parent.width * volTrack.level)
                                            radius: 3
                                            color: Theme.light ? "#007AFF" : "#FFFFFF"
                                        }
                                    }

                                    // Crisp circular thumb knob
                                    Rectangle {
                                        width: 16
                                        height: 16
                                        radius: 8
                                        x: Math.max(0, Math.min(volTrack.width - width, volTrack.width * volTrack.level - width / 2))
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: "#FFFFFF"
                                        border.width: 0.5
                                        border.color: Qt.rgba(0, 0, 0, 0.25)
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        cursorShape: Qt.PointingHandCursor
                                        property bool dragging: false
                                        function setVol(e) {
                                            root.pin();
                                            const v = Math.max(0.0, Math.min(1.0, e.x / volTrack.width));
                                            Sys.setVol(v);
                                        }
                                        onPressed: e => { dragging = true; setVol(e); }
                                        onPositionChanged: e => { if (dragging) setVol(e); }
                                        onReleased: dragging = false
                                    }
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "\u{F057E}"
                                    font.family: Theme.nf
                                    font.pixelSize: 13
                                    color: Theme.fg
                                }

                                // AirPlay / Audio Mute subtle monochrome circle
                                Rectangle {
                                    width: 22
                                    height: 22
                                    radius: 11
                                    color: hovSink.containsMouse ? root.cardActiveBg : root.iconCircleOff
                                    anchors.verticalCenter: parent.verticalCenter

                                    CcGlyph {
                                        anchors.centerIn: parent
                                        width: 14
                                        height: 14
                                        kind: "airplay"
                                        col: Sys.muted ? Theme.mute : Theme.fg
                                    }

                                    MouseArea {
                                        id: hovSink
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Sys.toggleMute()
                                    }
                                }
                            }
                        }
                    }

                    // =========================================================
                    // SECTION 4: FOOTER ("EDIT CONTROLS" PILL)
                    // =========================================================
                    Item {
                        width: parent.width
                        height: 30

                        Rectangle {
                            anchors.centerIn: parent
                            height: 26
                            width: editTxt.implicitWidth + 24
                            radius: 13
                            color: hovEdit.containsMouse ? root.cardActiveBg : root.cardBg
                            border.width: 1
                            border.color: root.cardBorder

                            Text {
                                id: editTxt
                                anchors.centerIn: parent
                                text: "Edit Controls"
                                font.family: Theme.ui
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                color: Theme.fg
                            }

                            MouseArea {
                                id: hovEdit
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.pin();
                                    root.pick = "";
                                    root.editing = true;
                                }
                            }
                        }
                    }
                }
            }

            // =================================================================
            // VIEW 2: INLINE "EDIT CONTROLS" CUSTOMIZER MENU
            // =================================================================
            Column {
                id: editCol
                visible: root.editing
                anchors { top: parent.top; left: parent.left; right: parent.right; margins: 14 }
                spacing: 10

                // Header
                Item {
                    width: parent.width
                    height: 28

                    Text {
                        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                        text: "Edit Controls"
                        font.family: Theme.ui
                        font.pixelSize: 14
                        font.weight: Font.Bold
                        color: Theme.fg
                    }

                    Rectangle {
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        height: 26
                        width: doneTxt.implicitWidth + 20
                        radius: 13
                        color: Theme.cyan

                        Text {
                            id: doneTxt
                            anchors.centerIn: parent
                            text: "Done"
                            font.family: Theme.ui
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            color: Theme.ink
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.editing = false
                        }
                    }
                }

                // Glass Opacity Slider Card
                Rectangle {
                    width: parent.width
                    height: 60
                    radius: 16
                    color: root.cardBg
                    border.width: 1
                    border.color: root.cardBorder

                    Column {
                        anchors { fill: parent; margins: 10 }
                        spacing: 6

                        Item {
                            width: parent.width
                            height: 14
                            Text {
                                anchors.left: parent.left
                                text: "Panel Opacity"
                                font.family: Theme.ui
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                color: Theme.fg
                            }
                            Text {
                                anchors.right: parent.right
                                text: `${Math.round(root.panelAlpha * 100)}%`
                                font.family: Theme.mono
                                font.pixelSize: 10
                                color: root.subText
                            }
                        }

                        Rectangle {
                            id: opTrack
                            width: parent.width
                            height: 8
                            radius: 4
                            color: root.iconCircleOff
                            clip: true

                            Rectangle {
                                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                                width: Math.max(8, opTrack.width * ((root.panelAlpha - 0.48) / 0.47))
                                radius: 4
                                color: Theme.cyan
                            }

                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -6
                                cursorShape: Qt.PointingHandCursor
                                property bool dragging: false
                                function setOp(e) {
                                    const frac = Math.max(0, Math.min(1, e.x / opTrack.width));
                                    Theme.state.quickOpacity = Math.round((0.48 + frac * 0.47) * 100) / 100;
                                }
                                onPressed: e => { dragging = true; setOp(e); }
                                onPositionChanged: e => { if (dragging) setOp(e); }
                                onReleased: dragging = false
                            }
                        }
                    }
                }

                // Squircle Shortcuts Selector
                Rectangle {
                    width: parent.width
                    height: 92
                    radius: 16
                    color: root.cardBg
                    border.width: 1
                    border.color: root.cardBorder

                    Column {
                        anchors { fill: parent; margins: 10 }
                        spacing: 8

                        // Row 1: Squircle 1
                        Item {
                            width: parent.width
                            height: 32

                            Text {
                                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                                text: "Button 1"
                                font.family: Theme.ui
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: Theme.fg
                            }

                            Rectangle {
                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                height: 28
                                width: sq1Row.implicitWidth + 18
                                radius: 14
                                color: hovCycle1.containsMouse ? root.cardActiveBg : root.iconCircleOff

                                Row {
                                    id: sq1Row
                                    anchors.centerIn: parent
                                    spacing: 6
                                    Text {
                                        text: root.squircleLabel(Theme.state.ccSquircle1 || "night")
                                        font.family: Theme.ui
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        color: Theme.fg
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                MouseArea {
                                    id: hovCycle1
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.cycleSquircle(1)
                                }
                            }
                        }

                        // Row 2: Squircle 2
                        Item {
                            width: parent.width
                            height: 32

                            Text {
                                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                                text: "Button 2"
                                font.family: Theme.ui
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: Theme.fg
                            }

                            Rectangle {
                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                height: 28
                                width: sq2Row.implicitWidth + 18
                                radius: 14
                                color: hovCycle2.containsMouse ? root.cardActiveBg : root.iconCircleOff

                                Row {
                                    id: sq2Row
                                    anchors.centerIn: parent
                                    spacing: 6
                                    Text {
                                        text: root.squircleLabel(Theme.state.ccSquircle2 || "mission")
                                        font.family: Theme.ui
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        color: Theme.fg
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                MouseArea {
                                    id: hovCycle2
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.cycleSquircle(2)
                                }
                            }
                        }
                    }
                }

                // Visible Modules Toggles
                Rectangle {
                    width: parent.width
                    height: modCol.implicitHeight + 20
                    radius: 16
                    color: root.cardBg
                    border.width: 1
                    border.color: root.cardBorder

                    Column {
                        id: modCol
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
                        spacing: 6

                        Repeater {
                            model: [
                                { key: "ccShowCaffeine", label: "Show Caffeine" },
                                { key: "ccShowMedia",    label: "Show Now Playing" },
                                { key: "ccShowFocus",    label: "Show Focus Tile" },
                                { key: "ccShowAnemoi",   label: "Show Atmosphere" }
                            ]
                            Item {
                                id: modRow
                                required property var modelData
                                readonly property bool isOn: Theme.state[modelData.key] === true
                                width: parent.width
                                height: 28

                                Text {
                                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                                    text: modRow.modelData.label
                                    font.family: Theme.ui
                                    font.pixelSize: 12
                                    color: Theme.fg
                                }

                                Rectangle {
                                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                    width: 40
                                    height: 22
                                    radius: 11
                                    color: modRow.isOn ? Theme.cyan : root.iconCircleOff

                                    Rectangle {
                                        y: 2
                                        x: modRow.isOn ? 20 : 2
                                        width: 18
                                        height: 18
                                        radius: 9
                                        color: "#FFFFFF"
                                        Behavior on x { NumberAnimation { duration: 150 } }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Theme.state[modRow.modelData.key] = !modRow.isOn
                                }
                            }
                        }
                    }
                }

                // Open Full System Preferences button
                Rectangle {
                    width: parent.width
                    height: 36
                    radius: 18
                    color: hovFullPrefs.containsMouse ? root.cardActiveBg : root.cardBg
                    border.width: 1
                    border.color: root.cardBorder

                    Text {
                        anchors.centerIn: parent
                        text: "System Settings & Rice Preferences…"
                        font.family: Theme.ui
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: Theme.fg
                    }

                    MouseArea {
                        id: hovFullPrefs
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.close();
                            root.settingsRequested();
                        }
                    }
                }
            }
        }
    }
}
