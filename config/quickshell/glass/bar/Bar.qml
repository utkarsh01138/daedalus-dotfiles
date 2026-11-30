import QtQuick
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

// Profile 4: glass — Tri-Island Split Floating Menu Bar (macOS / visionOS liquid frosted acrylic).
// Split architecture:
// 1. Left Island: Apple menu logo, File/Edit/View/Window/Help stubs, and active window title.
// 2. Center Island: Smart Dynamic Island capsule with interactive desktop dots & live media chip.
// 3. Right Island: Battery status with charging indicator, Wi-Fi, Bluetooth, Spotlight, Control Center, and Clock/Date.
PanelWindow {
    id: root

    signal markClicked
    signal trayClicked
    signal powerClicked
    signal clockClicked
    signal wifiClicked
    signal bluetoothClicked
    signal batteryClicked
    signal deckClicked
    signal clipClicked
    signal charmsClicked
    signal bindsClicked
    signal wallsClicked

    anchors { left: true; right: true; top: true }
    implicitHeight: 44
    exclusionMode: ExclusionMode.Normal
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "glass-bar"
    WlrLayershell.exclusiveZone: 36
    color: "transparent"

    property bool quickOpen: false
    property bool deckOpen: false
    property bool calOpen: false
    property string activeMenu: "" // "" | "apple" | "file" | "edit" | "view" | "window" | "help"

    readonly property var top: ToplevelManager.activeToplevel
    readonly property var bat: UPower.displayDevice
    readonly property var wifi: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var net: (wifi && wifi.networks) ? wifi.networks.values.find(n => n.connected) : null
    readonly property var bt: Bluetooth.defaultAdapter
    readonly property var btDev: Bluetooth.devices.values.find(d => d.connected) ?? null

    SystemClock { id: clock; precision: SystemClock.Minutes }

    Item {
        id: barContainer
        anchors.fill: parent

        // =========================================================================
        // 1. LEFT ISLAND (Apple Menu + macOS App Menus + Window Title)
        // =========================================================================
        Rectangle {
            id: leftPill
            anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
            height: 32
            width: leftSection.implicitWidth + 20
            radius: 16
            color: Theme.s1
            border.width: 1
            border.color: Theme.s3
            clip: true

            Row {
                id: leftSection
                anchors.centerIn: parent
                spacing: 3

                // Apple Menu Button
                Rectangle {
                    id: appleBtn
                    width: 28
                    height: 24
                    radius: 6
                    color: root.activeMenu === "apple" ? Qt.rgba(1, 1, 1, 0.18) : hovApple.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: "\u{F0025}" // Apple glyph
                        font.family: Theme.nf
                        font.pixelSize: 14
                        color: Theme.fg
                    }

                    MouseArea {
                        id: hovApple
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.activeMenu = (root.activeMenu === "apple" ? "" : "apple")
                    }
                }

                // macOS Menu Buttons: File, Edit, View, Window, Help
                Repeater {
                    model: [
                        { id: "file", label: "File" },
                        { id: "edit", label: "Edit" },
                        { id: "view", label: "View" },
                        { id: "window", label: "Window" },
                        { id: "help", label: "Help" }
                    ]

                    Rectangle {
                        id: menuBtn
                        required property var modelData
                        height: 24
                        width: menuLbl.implicitWidth + 12
                        radius: 6
                        color: root.activeMenu === modelData.id ? Qt.rgba(1, 1, 1, 0.18) : btnArea.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent"

                        Text {
                            id: menuLbl
                            anchors.centerIn: parent
                            text: menuBtn.modelData.label
                            font.family: Theme.ui
                            font.pixelSize: 12
                            font.weight: root.activeMenu === menuBtn.modelData.id ? Font.Bold : Font.Normal
                            color: btnArea.containsMouse || root.activeMenu === menuBtn.modelData.id ? Theme.fg : Theme.sub
                        }

                        MouseArea {
                            id: btnArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.activeMenu = (root.activeMenu === menuBtn.modelData.id ? "" : menuBtn.modelData.id)
                        }
                    }
                }

                // Divider between menu buttons and active window name
                Item {
                    width: 14
                    height: 24
                    Rectangle {
                        anchors.centerIn: parent
                        width: 1
                        height: 14
                        color: Qt.rgba(1, 1, 1, 0.18)
                    }
                }

                // Active Application Name & Window Title
                Rectangle {
                    height: 24
                    width: Math.max(50, Math.min(appTxt.implicitWidth + 14, 220))
                    radius: 6
                    color: hovTitle.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent"
                    clip: true

                    Text {
                        id: appTxt
                        anchors { left: parent.left; leftMargin: 6; right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                        text: {
                            if (!root.top || !root.top.title) return "Finder";
                            return root.top.title.trim();
                        }
                        font.family: Theme.ui
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Theme.fg
                        elide: Text.ElideRight
                    }

                    MouseArea {
                        id: hovTitle
                        anchors.fill: parent
                        hoverEnabled: true
                    }
                }
            }
        }

        // =========================================================================
        // 2. CENTER ISLAND
        // =========================================================================
        // Fully unified into DynamicIsland.qml (WlrLayer.Overlay) to act as the single
        // morphing island for workspace dots, media activity, OSD HUDs, and notifications.

        // =========================================================================
        // 3. RIGHT ISLAND (Battery · Wi-Fi · Bluetooth · Spotlight · Control · Clock)
        // =========================================================================
        Rectangle {
            id: rightPill
            anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
            height: 32
            width: rightSection.implicitWidth + 20
            radius: 16
            color: Theme.s1
            border.width: 1
            border.color: Theme.s3
            clip: true

            // Top specular refraction catch — removed to prevent flat horizontal line artifacts across rounded corners
            Row {
                id: rightSection
                anchors.centerIn: parent
                spacing: 4

                // Battery Pill & Charging Indicator
                Row {
                    id: batSection
                    spacing: 4
                    anchors.verticalCenter: parent.verticalCenter

                    // Charging Bolt indicator beside the battery bar (bigger, glowing cyan)
                    Text {
                        id: chgBolt
                        visible: root.bat ? (root.bat.state === UPowerDeviceState.Charging) : false
                        text: "\u{F0E7}"
                        font.family: Theme.nf
                        font.pixelSize: 14
                        color: Theme.cyan
                        anchors.verticalCenter: parent.verticalCenter

                        SequentialAnimation on opacity {
                            running: chgBolt.visible
                            loops: Animation.Infinite
                            NumberAnimation { from: 0.6; to: 1.0; duration: 900; easing.type: Easing.InOutQuad }
                            NumberAnimation { from: 1.0; to: 0.6; duration: 900; easing.type: Easing.InOutQuad }
                        }
                    }

                    Rectangle {
                        id: batPill
                        height: 22
                        width: batRow.implicitWidth + 14
                        radius: 11
                        color: hovBat.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08)
                        border.width: 1
                        border.color: Theme.s3

                        Row {
                            id: batRow
                            anchors.centerIn: parent
                            spacing: 6

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 20
                                height: 10
                                radius: 3
                                color: Qt.rgba(255, 255, 255, 0.10)
                                border.width: 1
                                border.color: Qt.rgba(255, 255, 255, 0.25)
                                clip: true

                                Rectangle {
                                    anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: 1 }
                                    width: Math.max(2, (parent.width - 2) * Math.min(1, ((root.bat && root.bat.percentage !== undefined) ? root.bat.percentage : 1)))
                                    radius: 2
                                    color: ((root.bat && root.bat.percentage !== undefined ? root.bat.percentage : 1) <= 0.15) ? Theme.red : ((root.bat && root.bat.state === UPowerDeviceState.Charging) ? Theme.cyan : Theme.fg)

                                    Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutQuad } }
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: `${Math.round(((root.bat && root.bat.percentage !== undefined) ? root.bat.percentage : 1) * 100)}%`
                                font.family: Theme.ui
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                color: Theme.fg
                            }
                        }

                        MouseArea {
                            id: hovBat
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.batteryClicked()
                        }
                    }
                }

                // Wi-Fi Icon Button
                Rectangle {
                    width: 26
                    height: 22
                    radius: 6
                    color: hovWifi.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: Networking.wifiEnabled ? (root.net ? "\u{F05A9}" : "\u{F05AA}") : "\u{F05AA}"
                        font.family: Theme.nf
                        font.pixelSize: 12
                        color: Networking.wifiEnabled && root.net ? Theme.fg : Theme.mute
                    }
                    MouseArea {
                        id: hovWifi
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.wifiClicked()
                    }
                }

                // Bluetooth Icon Button
                Rectangle {
                    width: 26
                    height: 22
                    radius: 6
                    color: hovBt.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: (root.bt && root.bt.enabled) ? "\u{F00AF}" : "\u{F00B2}"
                        font.family: Theme.nf
                        font.pixelSize: 12
                        color: (root.bt && root.bt.enabled) ? Theme.fg : Theme.mute
                    }
                    MouseArea {
                        id: hovBt
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.bluetoothClicked()
                    }
                }

                // Spotlight Trigger Button
                Rectangle {
                    width: 26
                    height: 22
                    radius: 6
                    color: hovSpot.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: "\u{F002}" // Magnifying glass
                        font.family: Theme.nf
                        font.pixelSize: 11
                        color: Theme.fg
                    }
                    MouseArea {
                        id: hovSpot
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.markClicked()
                    }
                }

                // Control Center Toggle Button (authentic macOS dual-switches icon)
                Rectangle {
                    width: 28
                    height: 22
                    radius: 11
                    color: root.quickOpen ? Theme.cyan : (hovQuick.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent")

                    Column {
                        anchors.centerIn: parent
                        spacing: 2

                        // Top mini switch (knob on left)
                        Rectangle {
                            width: 12
                            height: 5.5
                            radius: 2.75
                            color: "transparent"
                            border.width: 1.1
                            border.color: root.quickOpen ? Theme.ink : Theme.fg

                            Rectangle {
                                x: 1.5
                                anchors.verticalCenter: parent.verticalCenter
                                width: 3
                                height: 3
                                radius: 1.5
                                color: root.quickOpen ? Theme.ink : Theme.fg
                            }
                        }

                        // Bottom mini switch (knob on right)
                        Rectangle {
                            width: 12
                            height: 5.5
                            radius: 2.75
                            color: root.quickOpen ? Theme.ink : Theme.fg

                            Rectangle {
                                anchors { right: parent.right; rightMargin: 1.5; verticalCenter: parent.verticalCenter }
                                width: 3
                                height: 3
                                radius: 1.5
                                color: root.quickOpen ? Theme.cyan : Theme.ink
                            }
                        }
                    }

                    MouseArea {
                        id: hovQuick
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.trayClicked()
                    }
                }

                // Clock / Date Button (ddd d MMM h:mm AP) -> Opens Widget & Notification Center!
                Rectangle {
                    height: 22
                    width: clkTxt.implicitWidth + 10
                    radius: 6
                    color: hovClk.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent"

                    Text {
                        id: clkTxt
                        anchors.centerIn: parent
                        text: Qt.formatDateTime(clock.date, "ddd d MMM  h:mm AP")
                        font.family: Theme.ui
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        color: Theme.fg
                    }

                    MouseArea {
                        id: hovClk
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.clockClicked()
                    }
                }
            }
        }
    }

    // Unified macOS Dropdown Menu Popover
    PopupWindow {
        id: menuPop
        visible: root.activeMenu !== ""
        anchor.item: leftPill
        anchor.rect: {
            if (root.activeMenu === "apple") return Qt.rect(8, leftPill.height + 4, 1, 1);
            if (root.activeMenu === "file") return Qt.rect(42, leftPill.height + 4, 1, 1);
            if (root.activeMenu === "edit") return Qt.rect(82, leftPill.height + 4, 1, 1);
            if (root.activeMenu === "view") return Qt.rect(124, leftPill.height + 4, 1, 1);
            if (root.activeMenu === "window") return Qt.rect(172, leftPill.height + 4, 1, 1);
            if (root.activeMenu === "help") return Qt.rect(234, leftPill.height + 4, 1, 1);
            return Qt.rect(8, leftPill.height + 4, 1, 1);
        }
        anchor.edges: Edges.Top | Edges.Left
        anchor.gravity: Edges.Bottom | Edges.Left
        implicitWidth: 220
        implicitHeight: menuCard.height
        color: "transparent"

        Rectangle {
            id: menuCard
            width: 220
            height: menuCol.height + 16
            radius: 14
            color: Theme.s1
            border.width: 1
            border.color: Theme.s3
            clip: true

            Column {
                id: menuCol
                x: 8
                y: 8
                width: parent.width - 16
                spacing: 2

                Repeater {
                    model: {
                        if (root.activeMenu === "apple") {
                            return [
                                { label: "About Daedalus", icon: "\u{F0025}", action: () => Quickshell.execDetached(["kitty", "-e", "fastfetch"]) },
                                { isDiv: true },
                                { label: "System Preferences…", icon: "\u{F0493}", action: () => root.powerClicked() },
                                { isDiv: true },
                                { label: "Sleep", icon: "\u{F0060}", action: () => Quickshell.execDetached(["systemctl", "suspend"]) },
                                { label: "Restart…", icon: "\u{F0450}", action: () => Quickshell.execDetached(["systemctl", "reboot"]) },
                                { label: "Shut Down…", icon: "\u{F0425}", action: () => Quickshell.execDetached(["systemctl", "poweroff"]) },
                                { isDiv: true },
                                { label: "Lock Screen", icon: "\u{F033E}", badge: "⌃⌘Q", action: () => Quickshell.execDetached(["rice", "lock"]) }
                            ];
                        }
                        if (root.activeMenu === "file") {
                            return [
                                { label: "New Terminal Window", icon: "\u{F012C}", badge: "⌘T", action: () => Quickshell.execDetached(["kitty"]) },
                                { label: "New File Manager", icon: "\u{F024B}", badge: "⌘N", action: () => Quickshell.execDetached(["thunar"]) },
                                { label: "Spotlight Search…", icon: "\u{F002}", badge: "⌘Space", action: () => root.markClicked() },
                                { isDiv: true },
                                { label: "Take Screenshot", icon: "\u{F0100}", badge: "Print", action: () => Hyprland.dispatch('hl.dsp.global("shell:shot")') },
                                { isDiv: true },
                                { label: "Close Active Window", icon: "\u{F0156}", badge: "⌘W", action: () => Hyprland.dispatch('hl.dsp.window.close()') }
                            ];
                        }
                        if (root.activeMenu === "edit") {
                            return [
                                { label: "Clipboard History", icon: "\u{F00EA}", badge: "⌘V", action: () => root.clipClicked() },
                                { label: "Emojis & Symbols", icon: "\u{F0118}", badge: "⌃⌘Space", action: () => root.charmsClicked() },
                                { isDiv: true },
                                { label: "Quick Note", icon: "\u{F02D}", badge: "⌥⌘N", action: () => Hyprland.dispatch('hl.dsp.global("shell:quickNote")') }
                            ];
                        }
                        if (root.activeMenu === "view") {
                            return [
                                { label: "Mission Control", icon: "\u{F009A}", badge: "⌃↑", action: () => Hyprland.dispatch('hl.dsp.global("shell:mission")') },
                                { label: "Control Center", icon: "\u{F013}", badge: "⌘A", action: () => root.trayClicked() },
                                { label: "Dashboard Widgets", icon: "\u{F00A0}", badge: "⌘D", action: () => root.clockClicked() },
                                { isDiv: true },
                                { label: "Wallpaper Selector…", icon: "\u{F03E0}", action: () => root.wallsClicked() }
                            ];
                        }
                        if (root.activeMenu === "window") {
                            return [
                                { label: "Minimize", icon: "\u{F0068}", badge: "⌘M", action: () => Hyprland.dispatch('hl.dsp.window.move({ workspace = "special", silent = true })') },
                                { label: "Zoom / Fullscreen", icon: "\u{F0067}", badge: "⌘F", action: () => Hyprland.dispatch('hl.dsp.window.fullscreen({ mode = "maximized" })') },
                                { isDiv: true },
                                { label: "Tile Left", icon: "\u{F0137}", action: () => Hyprland.dispatch('hl.dsp.window.move({ direction = "l" })') },
                                { label: "Tile Right", icon: "\u{F0138}", action: () => Hyprland.dispatch('hl.dsp.window.move({ direction = "r" })') }
                            ];
                        }
                        if (root.activeMenu === "help") {
                            return [
                                { label: "Keyboard Shortcuts", icon: "\u{F011C}", badge: "⌘/", action: () => root.bindsClicked() },
                                { label: "Project Daedalus Notes", icon: "\u{F02D}", action: () => Quickshell.execDetached(["obsidian"]) }
                            ];
                        }
                        return [];
                    }

                    Item {
                        required property var modelData
                        width: parent.width
                        height: modelData.isDiv ? 9 : 28

                        Rectangle {
                            visible: !!modelData.isDiv
                            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                            anchors.margins: 6
                            height: 1
                            color: Qt.rgba(255, 255, 255, 0.12)
                        }

                        Rectangle {
                            id: itemBtn
                            visible: !modelData.isDiv
                            anchors.fill: parent
                            radius: 6
                            color: hovItem.containsMouse ? Theme.cyan : "transparent"

                            Item {
                                anchors { fill: parent; leftMargin: 8; rightMargin: 8 }

                                Row {
                                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                                    spacing: 8

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.icon || ""
                                        font.family: Theme.nf
                                        font.pixelSize: 13
                                        color: hovItem.containsMouse ? "#0D1017" : Theme.fg
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.label || ""
                                        font.family: Theme.ui
                                        font.pixelSize: 12
                                        color: hovItem.containsMouse ? "#0D1017" : Theme.fg
                                    }
                                }

                                Text {
                                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                    visible: !!modelData.badge
                                    text: modelData.badge || ""
                                    font.family: Theme.ui
                                    font.pixelSize: 11
                                    color: hovItem.containsMouse ? Qt.rgba(0, 0, 0, 0.6) : Theme.mute
                                }
                            }

                            MouseArea {
                                id: hovItem
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const act = modelData.action;
                                    root.activeMenu = "";
                                    if (act) act();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
