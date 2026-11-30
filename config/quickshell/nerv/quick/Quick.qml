import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Services.Notifications
import Quickshell.Wayland
import qs
import qs.components
import qs.settings
import qs.services

// NERV Tactical Quick Settings (Super+A or tray click):
// 480px right-edge Mission Control Dossier with corner targeting brackets, tactical comm links,
// 3x3 subsystem switchboard, segmented linear calibration meters, MAGI engine governor, and dispatches.
PanelWindow {
    id: root

    signal powerRequested
    signal settingsRequested

    property bool open: false
    // peeked — opened via hover on the right edge (Hot): does not grab keyboard focus; auto-closes once the cursor leaves the panel
    property bool peeked: false
    function toggle() { peeked = false; open = !open; }
    function close() { open = false; }
    // Clicking inside pins the panel: subsequent closing works normally (Esc, click outside); hover state no longer governs dismissal
    function pin() { peeked = false; }
    function peek() {
        if (open) return;
        peeked = true;
        open = true;
    }
    // Open picker sub-menu: "wifi" | "bt" — under pills (Picker), "rec" — under tiles (Rec), "shader" — under tiles (ShaderMenu), "" — none
    property string pick: ""
    onOpenChanged: if (open) { Sys.earRun([]); Sys.queryShader(); } else pick = ""
    // Closes when the cursor stays outside the panel and Hot strip for 500ms.
    Timer { interval: 500; running: root.open && root.peeked && seen.hovered && !keep.hovered && !edge.hovered; onTriggered: root.close() }

    property real t: open ? 1 : 0
    Behavior on t { NumberAnimation { duration: Theme.t; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }

    visible: t > 0
    anchors { left: true; right: true; top: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open && !peeked ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "glyph-quick"

    readonly property var wifi: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var net: wifi?.networks.values.find(n => n.connected) ?? null
    readonly property var bt: Bluetooth.defaultAdapter
    readonly property var btDev: Bluetooth.devices.values.find(d => d.connected) ?? null
    SystemClock { id: clock; precision: SystemClock.Minutes }

    // 35% backdrop scrim
    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: 0.38 * root.t
        MouseArea { anchors.fill: parent; onClicked: root.close() }
    }

    Stage {
        id: stage
        HoverHandler { id: seen }

        Item {
            anchors { right: parent.right; bottom: parent.bottom }
            width: panel.width + panel.anchors.rightMargin
            height: panel.height + 14
            HoverHandler { id: keep }

            Rectangle {
                id: panel
                anchors { right: parent.right; rightMargin: 14 - 24 * (1 - root.t); bottom: parent.bottom; bottomMargin: 14 }
                width: 480
                height: col.height + 36
                opacity: root.t
                radius: 0
                color: Theme.bg
                border { width: 1; color: Theme.accent }
                focus: true
                Keys.onEscapePressed: root.close()
                MouseArea { anchors.fill: parent } // Clicking inside the panel does not dismiss it

                // Outer Tactical Corner Targeting Brackets
                Rectangle { x: -1; y: -1; width: 10; height: 2; color: Theme.hazard }
                Rectangle { x: -1; y: -1; width: 2; height: 10; color: Theme.hazard }
                Rectangle { anchors.right: parent.right; anchors.rightMargin: -1; y: -1; width: 10; height: 2; color: Theme.hazard }
                Rectangle { anchors.right: parent.right; anchors.rightMargin: -1; y: -1; width: 2; height: 10; color: Theme.hazard }
                Rectangle { x: -1; anchors.bottom: parent.bottom; anchors.bottomMargin: -1; width: 10; height: 2; color: Theme.hazard }
                Rectangle { x: -1; anchors.bottom: parent.bottom; anchors.bottomMargin: -1; width: 2; height: 10; color: Theme.hazard }
                Rectangle { anchors.right: parent.right; anchors.rightMargin: -1; anchors.bottom: parent.bottom; anchors.bottomMargin: -1; width: 10; height: 2; color: Theme.hazard }
                Rectangle { anchors.right: parent.right; anchors.rightMargin: -1; anchors.bottom: parent.bottom; anchors.bottomMargin: -1; width: 2; height: 10; color: Theme.hazard }

                Column {
                    id: col
                    x: 18
                    y: 18
                    width: parent.width - 36
                    spacing: 12

                    // ---- INCOMING PRIORITY DISPATCHES (Notifications) ----
                    Item {
                        id: notifHeader
                        width: parent.width
                        height: 18
                        visible: Notes.list.length > 0
                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6
                            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 4; height: 10; color: Theme.hazard }
                            Lb {
                                text: `DISPATCHES // COUNT: ${String(Notes.list.length).padStart(2, "0")}`
                                px: 10
                                color: Theme.hazard
                            }
                        }
                        Rectangle {
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            width: purgeTxt.width + 12
                            height: 18
                            radius: 0
                            color: Theme.s2
                            border { width: 1; color: Theme.accent }
                            Lb { id: purgeTxt; anchors.centerIn: parent; text: "PURGE ALL"; px: 9; color: Theme.chalk }
                            TapHandler { onTapped: { root.pin(); Notes.clear(); } }
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                        }
                    }

                    ListView {
                        id: notes
                        width: parent.width
                        visible: Notes.list.length > 0
                        height: visible ? Math.min(shown, Math.max(76, stage.height - 40 - controls.height - (notifHeader.visible ? 30 : 0))) : 0
                        property real shown: contentHeight
                        Behavior on shown { enabled: Rules.moving; NumberAnimation { duration: Theme.t; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }
                        clip: true
                        spacing: 8
                        model: Notes.list.slice().reverse()
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: Rectangle {
                            required property var modelData
                            readonly property var n: modelData
                            readonly property bool isCrit: n.urgency === NotificationUrgency.Critical
                            width: notes.width
                            height: body.height + 24
                            radius: 0
                            color: Theme.s1
                            border { width: 1; color: isCrit ? Theme.red : Theme.line }

                            // Left priority strip
                            Rectangle {
                                x: 0; y: 0
                                width: 3
                                height: parent.height
                                color: isCrit ? Theme.red : Theme.accent
                            }

                            Rectangle {
                                x: 14
                                y: 12
                                width: 38
                                height: 38
                                radius: 0
                                color: Theme.s2
                                border { width: 1; color: isCrit ? Theme.red : Theme.line }
                                Icon { anchors.centerIn: parent; text: "\u{F009A}"; visible: !nicon.visible; color: isCrit ? Theme.red : Theme.accent }
                                Image {
                                    id: nicon
                                    anchors.centerIn: parent
                                    width: 22
                                    height: 22
                                    visible: status === Image.Ready
                                    source: n.appIcon ? Quickshell.iconPath(n.appIcon, true) : ""
                                    sourceSize: Qt.size(22, 22)
                                    layer.enabled: true
                                    layer.effect: Dm { step: 2 }
                                }
                            }
                            Column {
                                id: body
                                x: 64
                                y: 12
                                width: parent.width - x - 14
                                spacing: 2
                                Lb {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: `[${isCrit ? "PRIORITY-1" : "DISPATCH"}] ${(n.appName || "SYS").toUpperCase()} · ${Notes.ago(n, clock.date.getTime())}`
                                    px: 9
                                    color: isCrit ? Theme.red : Theme.hazard
                                }
                                Text {
                                    textFormat: Text.PlainText
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: n.summary
                                    font { family: Theme.ui; pixelSize: 14; weight: Font.DemiBold }
                                    color: Theme.chalk
                                }
                                Text {
                                    width: parent.width
                                    visible: !!n.body
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                    text: n.body
                                    font { family: Theme.ui; pixelSize: 12 }
                                    color: Theme.grey
                                }
                            }
                            TapHandler {
                                onTapped: {
                                    root.pin();
                                    const it = n;
                                    it.actions.find(a => a.identifier === "default")?.invoke();
                                    if (it.tracked) it.dismiss();
                                }
                            }
                        }
                    }

                    // ---- MAIN MISSION CONTROL DOSSIER ----
                    Column {
                        id: controls
                        width: parent.width
                        spacing: 11

                        // 1. Classification Banner
                        Rectangle {
                            width: parent.width
                            height: 24
                            radius: 0
                            color: Theme.s1
                            border { width: 1; color: Theme.accent }
                            Rectangle { x: 0; y: 0; width: 4; height: parent.height; color: Theme.hazard }
                            Text {
                                x: 12
                                anchors.verticalCenter: parent.verticalCenter
                                text: "NERV // SECTOR-03 CONTROL BUS"
                                font { family: Theme.mono; pixelSize: 10; bold: true; letterSpacing: 1.2 }
                                color: Theme.hazard
                            }
                            Rectangle {
                                anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                                width: lvlTxt.width + 10
                                height: 16
                                radius: 0
                                color: Theme.accent
                                Text {
                                    id: lvlTxt
                                    anchors.centerIn: parent
                                    text: "LEVEL-A"
                                    font { family: Theme.mono; pixelSize: 9; bold: true; letterSpacing: 0.8 }
                                    color: "#000000"
                                }
                            }
                        }

                        // 2. Clock, Date & Action Triggers
                        Rectangle {
                            width: parent.width
                            height: 52
                            radius: 0
                            color: Theme.s1
                            border { width: 1; color: Theme.line }

                            Row {
                                x: 12
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 12
                                Num {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: `${Theme.hh(clock.date)}:${Qt.formatTime(clock.date, "mm")}`
                                    font.pixelSize: 34
                                    color: Theme.fg
                                }
                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 1
                                    Lb { text: Qt.locale("en_US").toString(clock.date, "yyyy.MM.dd // ddd").toUpperCase(); px: 10; color: Theme.chalk }
                                    Lb {
                                        text: Theme.state.dnd ? "STATUS: SILENT [DND]" : "STATUS: MAGI NOMINAL"
                                        px: 9
                                        color: Theme.state.dnd ? Theme.red : Theme.hazard
                                    }
                                }
                            }

                            Row {
                                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                spacing: 8
                                CmdBtn { icon: "\u{F0493}"; tag: "SYS"; onClicked: { root.close(); root.settingsRequested(); } }
                                CmdBtn { icon: "\u{F0425}"; tag: "PWR"; crit: true; onClicked: { root.close(); root.powerRequested(); } }
                            }
                        }

                        // 3. Tactical Comm Links (Wi-Fi & Bluetooth)
                        Row {
                            width: parent.width
                            spacing: 10
                            CommCard {
                                on: Networking.wifiEnabled
                                icon: on ? "\u{F05A9}" : "\u{F05AA}"
                                tag: "LINK // WLAN"
                                name: !on ? "OFFLINE" : (Networking.connectivity === NetworkConnectivity.Portal ? "PORTAL AUTH" : (root.net?.name ?? "NO CARRIER"))
                                sub: !on ? "RF DISABLED" : root.net ? `SIGNAL ${Math.round(root.net.signalStrength * 100)}%` : "SCANNING..."
                                sig: on && root.net ? root.net.signalStrength : 0
                                picked: root.pick === "wifi"
                                onClicked: Networking.wifiEnabled = !Networking.wifiEnabled
                                onMenu: root.pick = picked ? "" : "wifi"
                            }
                            CommCard {
                                on: root.bt?.enabled ?? false
                                icon: on ? "\u{F00AF}" : "\u{F00B2}"
                                tag: "LINK // BT-5.2"
                                name: !on ? "OFFLINE" : (root.btDev?.name ?? "STANDBY")
                                sub: !on ? "ADAPTER DOWN" : (root.btDev ? "DEVICE PAIRED" : "READY TO PAIR")
                                sig: on && root.btDev ? 1.0 : 0
                                picked: root.pick === "bt"
                                onClicked: if (root.bt) root.bt.enabled = !root.bt.enabled
                                onMenu: root.pick = picked ? "" : "bt"
                            }
                        }

                        Picker { width: parent.width; kind: root.pick; onTouched: root.pin() }

                        // 4. Earbuds Telemetry & ANC Bus (Sys.ear)
                        Column {
                            visible: !!Sys.ear
                            width: parent.width
                            spacing: 6
                            Item {
                                width: parent.width
                                height: 18
                                Lb { x: 2; text: `[AUDIO_BUS] ${(Sys.buds?.name ?? "EARBUDS").toUpperCase()}`; px: 9; color: Theme.hazard }
                                Lb {
                                    anchors.right: parent.right
                                    text: ["l", "r", "case"].filter(k => Sys.ear?.[k] !== undefined).map(k => `${k.toUpperCase()}:${Sys.ear[k]}`).join(" · ")
                                    px: 9
                                    color: Theme.chalk
                                }
                            }
                            Rectangle {
                                id: anc
                                width: parent.width
                                height: 38
                                radius: 0
                                color: Theme.s1
                                border { width: 1; color: Theme.line }
                                readonly property real cell: (width - 8) / Sys.ancModes.length
                                readonly property int at: Sys.ancModes.findIndex(m => m[0] === Sys.ear?.mode)
                                Rectangle {
                                    visible: anc.at >= 0
                                    x: 4 + anc.cell * anc.at
                                    y: 4
                                    width: anc.cell
                                    height: parent.height - 8
                                    radius: 0
                                    color: Theme.accent
                                    border { width: 1; color: Theme.hazard }
                                    Behavior on x { NumberAnimation { duration: Theme.t; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }
                                }
                                Repeater {
                                    model: Sys.ancModes
                                    Item {
                                        id: am
                                        required property var modelData
                                        required property int index
                                        x: 4 + anc.cell * index
                                        width: anc.cell
                                        height: anc.height
                                        Lb { anchors.centerIn: parent; text: am.modelData[1]; px: 10; color: anc.at === am.index ? "#000000" : Theme.chalk }
                                        TapHandler { onTapped: { root.pin(); Sys.setAnc(am.modelData[0]); } }
                                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                                    }
                                }
                            }
                        }

                        // 5. Tactical Switchboard (3x3 Symmetric Matrix)
                        SectionTag { text: "TACTICAL SWITCHBOARD // SUBSYSTEMS" }

                        Grid {
                            width: parent.width
                            columns: 3
                            columnSpacing: 8
                            rowSpacing: 8
                            SwitchCell { icon: "\u{F009B}"; code: "SILENT"; name: "DND"; on: Theme.state.dnd; onClicked: Theme.state.dnd = !Theme.state.dnd }
                            SwitchCell { icon: "\u{F0594}"; code: "LUM"; name: "NIGHT"; on: Sys.night; onClicked: Sys.toggleNight() }
                            SwitchCell { icon: "\u{F001D}"; code: "RF-OFF"; name: "AIRPLANE"; on: Sys.air; onClicked: Sys.toggleAir() }
                            SwitchCell { icon: "\u{F0176}"; code: "OVRD"; name: "CAFFEINE"; on: Sys.caffeine; onClicked: Sys.caffeine = !Sys.caffeine }
                            SwitchCell { icon: on ? "\u{F036C}" : "\u{F036D}"; code: "INPUT"; name: "MIC"; on: Sys.micOn; onClicked: Sys.toggleMic() }
                            SwitchCell { icon: "\u{F044A}"; code: "LOG"; name: "RECORD"; on: Sys.rec; picked: root.pick === "rec"; hasMenu: true; onClicked: { root.close(); Sys.toggleRec(); } onMenu: root.pick = picked ? "" : "rec" }
                            SwitchCell { icon: "\u{F03D8}"; code: "OPTICS"; name: Sys.shaderLabel(Sys.shader).toUpperCase(); on: Sys.shader !== ""; picked: root.pick === "shader"; hasMenu: true; onClicked: Sys.cycleShader(); onMenu: root.pick = picked ? "" : "shader" }
                            SwitchCell { icon: "\u{F050E}"; code: "THEME"; name: Theme.light ? "LAB-LT" : "BUNKER"; on: !Theme.light; onClicked: Theme.setLight(!Theme.light) }
                            SwitchCell { icon: "\u{F0506}"; code: "AT-FLD"; name: "LARP"; on: Theme.state.larp ?? false; onClicked: Theme.state.larp = !Theme.state.larp }
                        }

                        Rec { width: parent.width; visible: root.pick === "rec"; onTouched: root.pin(); onStart: { root.close(); Sys.toggleRec(); } }
                        ShaderMenu { width: parent.width; visible: root.pick === "shader"; onTouched: root.pin() }

                        // 6. Segmented Calibration Meters (Brightness & Volume)
                        SectionTag { text: "CALIBRATION // OPTICS & AUDIO BUS" }

                        CalibMeter { icon: "\u{F00E0}"; tag: "LUM"; visible: Sys.hasBri; value: Sys.bri; onMoved: v => Sys.setBri(v) }
                        CalibMeter { icon: Sys.muted ? "\u{F075F}" : "\u{F057E}"; tag: "VOL"; value: Sys.muted ? 0 : Sys.vol; onMoved: v => Sys.setVol(v) }

                        // 7. MAGI Engine Governor (Power Profiles + Sync Booster)
                        SectionTag { text: "MAGI GOVERNOR // ENGINE PROFILE" }

                        Row {
                            width: parent.width
                            spacing: 8
                            Rectangle {
                                id: modes
                                width: parent.width - game.width - 8
                                height: 42
                                radius: 0
                                color: Theme.s1
                                border { width: 1; color: Theme.line }
                                readonly property real cell: (width - 8) / Rules.modeCount
                                Rectangle {
                                    x: 4 + modes.cell * Rules.mode
                                    y: 4
                                    width: modes.cell
                                    height: parent.height - 8
                                    radius: 0
                                    color: Theme.accent
                                    border { width: 1; color: Theme.hazard }
                                    Behavior on x { NumberAnimation { duration: Theme.t; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }
                                }
                                Repeater {
                                    model: Rules.modeCount
                                    Item {
                                        id: mc
                                        required property int index
                                        readonly property bool on: Rules.mode === index
                                        x: 4 + modes.cell * index
                                        width: modes.cell
                                        height: modes.height
                                        Row {
                                            anchors.centerIn: parent
                                            spacing: 6
                                            Row {
                                                anchors.verticalCenter: parent.verticalCenter
                                                spacing: 2
                                                Repeater {
                                                    model: 4
                                                    Rectangle {
                                                        required property int index
                                                        anchors.bottom: parent.bottom
                                                        width: 3
                                                        height: 5 + index * 3
                                                        radius: 0
                                                        color: index <= mc.index ? (mc.on ? "#000000" : Theme.hazard) : Theme.s3
                                                    }
                                                }
                                            }
                                            Lb {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: Rules.modes[mc.index].short
                                                px: 10
                                                font.bold: true
                                                color: mc.on ? "#000000" : Theme.chalk
                                            }
                                        }
                                        TapHandler { onTapped: { root.pin(); Rules.setMode(mc.index); } }
                                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                                    }
                                }
                            }
                            Rectangle {
                                id: game
                                width: 82
                                height: 42
                                radius: 0
                                color: Rules.store.game ? Theme.accent : Theme.s1
                                border { width: 1; color: Rules.store.game ? Theme.hazard : Theme.line }
                                Behavior on color { ColorAnimation { duration: Theme.t } }
                                Row {
                                    anchors.centerIn: parent
                                    spacing: 5
                                    Icon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "\u{F0297}"
                                        font.pixelSize: 16
                                        color: Rules.store.game ? "#000000" : Theme.fg
                                    }
                                    Lb {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "SYNC"
                                        px: 9
                                        font.bold: true
                                        color: Rules.store.game ? "#000000" : Theme.chalk
                                    }
                                }
                                TapHandler { onTapped: { root.pin(); Rules.store.game = !Rules.store.game; } }
                                HoverHandler { cursorShape: Qt.PointingHandCursor }
                            }
                        }

                        // 8. Audio Signal Interceptor (Mini Media Player)
                        Rectangle {
                            visible: !!Media.player
                            width: parent.width
                            height: 82
                            radius: 0
                            color: Theme.s1
                            border { width: 1; color: Theme.accent }
                            Rectangle { x: 0; y: 0; width: 3; height: parent.height; color: Theme.hazard }
                            Art {
                                id: mart
                                x: 12
                                anchors.verticalCenter: parent.verticalCenter
                                width: 58
                                height: 58
                                step: 4
                                url: Media.player?.trackArtUrl ?? ""
                            }
                            Column {
                                anchors { left: mart.right; leftMargin: 12; right: mctl.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                spacing: 2
                                Lb { text: "[ SIGNAL INTERCEPT // MPRIS ]"; px: 8; color: Theme.hazard }
                                Text {
                                    textFormat: Text.PlainText
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: Media.player?.trackTitle || "NO SIGNAL"
                                    font { family: Theme.mono; pixelSize: 12; weight: Font.Bold }
                                    color: Theme.chalk
                                }
                                Text {
                                    textFormat: Text.PlainText
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: Media.player?.trackArtist ?? ""
                                    font { family: Theme.mono; pixelSize: 10 }
                                    color: Theme.grey
                                }
                            }
                            Controls { id: mctl; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } size: 18; play: 40 }
                        }

                        // 9. Footer Classification Strip
                        Item {
                            width: parent.width
                            height: 14
                            Rectangle { width: parent.width; height: 1; color: Theme.s3 }
                            Lb {
                                anchors { left: parent.left; bottom: parent.bottom }
                                text: "GEOFRONT TOKYO-3 // B22F CENTRAL DOGMA"
                                px: 8
                                color: Theme.mute
                            }
                            Lb {
                                anchors { right: parent.right; bottom: parent.bottom }
                                text: "[ ESC: DISMISS ]"
                                px: 8
                                color: Theme.hazard
                                TapHandler { onTapped: root.close() }
                            }
                        }
                    }
                }
            }
        }
    }

    // Hot trigger strip
    Item {
        anchors { right: parent.right; bottom: parent.bottom }
        width: 2
        height: Math.round(parent.height * 0.8)
        HoverHandler { id: edge }
    }

    // ---- COMPONENTS ----

    component SectionTag: Row {
        property string text: ""
        width: col.width
        spacing: 6
        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 4; height: 8; color: Theme.accent }
        Lb { anchors.verticalCenter: parent.verticalCenter; text: parent.text; px: 9; color: Theme.grey }
    }

    component CmdBtn: Rectangle {
        property string icon
        property string tag
        property bool crit: false
        signal clicked
        width: 68
        height: 32
        radius: 0
        color: btnHov.hovered ? (crit ? Theme.red : Theme.accent) : Theme.s2
        border { width: 1; color: crit ? Theme.red : Theme.accent }
        Behavior on color { ColorAnimation { duration: 120 } }
        Row {
            anchors.centerIn: parent
            spacing: 5
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                text: parent.parent.icon
                font.pixelSize: 14
                color: btnHov.hovered ? "#000000" : (parent.parent.crit ? Theme.red : Theme.hazard)
            }
            Lb {
                anchors.verticalCenter: parent.verticalCenter
                text: parent.parent.tag
                px: 9
                font.bold: true
                color: btnHov.hovered ? "#000000" : Theme.chalk
            }
        }
        TapHandler { onTapped: { root.pin(); parent.clicked(); } }
        HoverHandler { id: btnHov; cursorShape: Qt.PointingHandCursor }
    }

    component CommCard: Rectangle {
        id: card
        property bool on
        property bool picked
        property string tag
        property string icon
        property string name
        property string sub
        property real sig: 0
        signal clicked
        signal menu

        width: (col.width - 10) / 2
        height: 68
        radius: 0
        color: card.on ? Theme.s2 : Theme.s1
        border { width: 1; color: card.picked ? Theme.hazard : (card.on ? Theme.accent : Theme.line) }
        Behavior on color { ColorAnimation { duration: Theme.t } }

        // Left status accent strip
        Rectangle {
            x: 0; y: 0
            width: 4
            height: parent.height
            color: card.on ? Theme.hazard : Theme.s3
        }

        Column {
            anchors { left: parent.left; leftMargin: 12; right: cfgBtn.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
            spacing: 2
            Row {
                spacing: 6
                Icon { anchors.verticalCenter: parent.verticalCenter; text: card.icon; font.pixelSize: 13; color: card.on ? Theme.hazard : Theme.mute }
                Lb { anchors.verticalCenter: parent.verticalCenter; text: card.tag; px: 8; color: card.on ? Theme.hazard : Theme.mute }
            }
            Text {
                width: parent.width
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: card.name
                font { family: Theme.mono; pixelSize: 12; weight: Font.Bold }
                color: card.on ? Theme.chalk : Theme.grey
            }
            Row {
                spacing: 6
                Lb {
                    anchors.verticalCenter: parent.verticalCenter
                    text: card.sub
                    px: 8
                    color: card.on ? Theme.grey : Theme.mute
                }
                // 5-segment signal strength bars
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: card.on && card.sig > 0
                    spacing: 2
                    Repeater {
                        model: 5
                        Rectangle {
                            required property int index
                            width: 3
                            height: 6
                            color: (index / 5) < card.sig ? Theme.hazard : Theme.s3
                        }
                    }
                }
            }
        }

        // Right-click / Click Config Trigger
        Rectangle {
            id: cfgBtn
            anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
            width: 24
            height: 46
            radius: 0
            color: card.picked ? Theme.accent : Theme.s1
            border { width: 1; color: card.picked ? Theme.hazard : Theme.line }
            Icon {
                anchors.centerIn: parent
                text: "\u{F0140}"
                font.pixelSize: 14
                color: card.picked ? "#000000" : Theme.grey
                rotation: card.picked ? 180 : 0
                Behavior on rotation { NumberAnimation { duration: Theme.t; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }
            }
            TapHandler { onTapped: { root.pin(); card.menu(); } }
        }

        TapHandler { onTapped: { root.pin(); card.clicked(); } }
        TapHandler { acceptedButtons: Qt.RightButton; onTapped: { root.pin(); card.menu(); } }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
    }

    component SwitchCell: Rectangle {
        id: sw
        property bool on
        property bool picked: false
        property bool hasMenu: false
        property string icon
        property string code
        property string name
        signal clicked
        signal menu

        width: (col.width - 16) / 3
        height: 58
        radius: 0
        color: sw.on ? Theme.s2 : Theme.s1
        border { width: sw.on || sw.picked ? 1 : 1; color: sw.picked ? Theme.hazard : (sw.on ? Theme.accent : Theme.line) }
        Behavior on color { ColorAnimation { duration: 150 } }

        // Left active status strip
        Rectangle {
            x: 0; y: 0
            width: 3
            height: parent.height
            color: sw.on ? Theme.hazard : Theme.s3
        }

        // Corner brackets on active switch
        Rectangle { visible: sw.on; anchors.right: parent.right; anchors.rightMargin: 2; y: 2; width: 4; height: 1; color: Theme.hazard }
        Rectangle { visible: sw.on; anchors.right: parent.right; anchors.rightMargin: 2; y: 2; width: 1; height: 4; color: Theme.hazard }

        Column {
            anchors { left: parent.left; leftMargin: 10; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
            spacing: 4
            Item {
                width: parent.width
                height: 18
                Icon {
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    text: sw.icon
                    font.pixelSize: 16
                    color: sw.on ? Theme.hazard : Theme.grey
                }
                Rectangle {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: stTxt.width + 6
                    height: 14
                    radius: 0
                    color: sw.on ? Theme.accent : Theme.s2
                    Lb {
                        id: stTxt
                        anchors.centerIn: parent
                        text: sw.on ? "ACTV" : "STBY"
                        px: 7
                        font.bold: true
                        color: sw.on ? "#000000" : Theme.mute
                    }
                }
            }
            Row {
                width: parent.width
                spacing: 4
                Lb {
                    text: `${sw.code}//`
                    px: 8
                    color: sw.on ? Theme.hazard : Theme.mute
                }
                Lb {
                    width: parent.width - 44
                    elide: Text.ElideRight
                    text: sw.name + (sw.hasMenu ? " ▾" : "")
                    px: 8
                    font.bold: true
                    color: sw.on ? Theme.chalk : Theme.grey
                }
            }
        }

        TapHandler { onTapped: { root.pin(); sw.clicked(); } }
        TapHandler { acceptedButtons: Qt.RightButton; onTapped: { root.pin(); if (sw.hasMenu) sw.menu(); } }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
    }

    component CalibMeter: Rectangle {
        id: meter
        property real value
        property string icon
        property string tag
        signal moved(real v)
        readonly property real shown: area.pressed ? area.v : value
        readonly property int segCount: 22

        width: col.width
        height: 38
        radius: 0
        color: Theme.s1
        border { width: 1; color: Theme.line }

        // Channel Label Badge (left)
        Rectangle {
            id: chBadge
            x: 0; y: 0
            width: 66
            height: parent.height
            radius: 0
            color: Theme.s2
            border { width: 1; color: Theme.line }
            Row {
                anchors.centerIn: parent
                spacing: 5
                Icon { anchors.verticalCenter: parent.verticalCenter; text: meter.icon; font.pixelSize: 15; color: Theme.hazard }
                Lb { anchors.verticalCenter: parent.verticalCenter; text: meter.tag; px: 9; font.bold: true; color: Theme.chalk }
            }
        }

        // Segmented Linear Calibration Blocks
        Row {
            id: segRow
            anchors { left: chBadge.right; leftMargin: 10; right: pctBox.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
            spacing: 3
            Repeater {
                model: meter.segCount
                Rectangle {
                    required property int index
                    readonly property real threshold: (index + 0.5) / meter.segCount
                    readonly property bool active: meter.shown >= threshold
                    width: Math.max(4, (segRow.width - (meter.segCount - 1) * 3) / meter.segCount)
                    height: 18
                    radius: 0
                    color: active ? (index >= meter.segCount - 3 ? Theme.hazard : Theme.accent) : Theme.s2
                    border { width: 1; color: active ? Theme.hazard : Theme.s3 }
                }
            }
        }

        // Exact Percentage Box (right)
        Rectangle {
            id: pctBox
            anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
            width: 48
            height: 24
            radius: 0
            color: Theme.s2
            border { width: 1; color: Theme.accent }
            Lb {
                anchors.centerIn: parent
                text: String(Math.round(meter.shown * 100)).padStart(3, "0") + "%"
                px: 9
                font.bold: true
                color: Theme.chalk
            }
        }

        MouseArea {
            id: area
            property real v
            property real wacc: 0
            anchors { left: chBadge.right; right: pctBox.left; top: parent.top; bottom: parent.bottom }
            preventStealing: true
            function set(x) { v = Math.max(0, Math.min(1, x / width)); meter.moved(v); }
            onPressed: e => set(e.x)
            onPositionChanged: e => set(e.x)
            onReleased: root.pin()
            onWheel: e => {
                wacc += (e.inverted ? -1 : 1) * (e.angleDelta.y || -e.angleDelta.x) / 120 * 0.05 * (e.phase === Qt.NoScrollPhase ? 1 : 0.25);
                if (Math.abs(wacc) < 0.02) return;
                meter.moved(Math.max(0, Math.min(1, meter.shown + wacc)));
                wacc = 0;
            }
        }
    }
}
