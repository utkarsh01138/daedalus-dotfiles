import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.components
import qs.settings

// Profile 4: glass — Spotlight Search (macOS / visionOS liquid frosted acrylic).
// Supports Applications, Commands (> cmd), Window Switcher, and Math/Conversions (qalc).
PanelWindow {
    id: root

    property bool open: false
    property string query: input.text
    property int sel: 0
    property string calcResult: ""
    property int mode: 0 // 0: Apps, 1: Commands, 2: Windows, 3: Calculator
    property bool showTabs: false

    readonly property bool hasContent: (query.trim().length > 0) || showTabs || (mode !== 0)

    readonly property var modeLabels: [
        { id: 0, label: "Apps", icon: "\u{F000E}" },
        { id: 1, label: "Commands", icon: "\u{F012C}" },
        { id: 2, label: "Windows", icon: "\u{F031E}" },
        { id: 3, label: "Calculator", icon: "\u{F01EC}" }
    ]

    function toggle() {
        if (open) close();
        else show();
    }

    function show() {
        open = true;
        sel = 0;
        input.text = "";
        calcResult = "";
        mode = 0;
        showTabs = false;
        input.forceActiveFocus();
    }

    function close() {
        open = false;
        input.text = "";
        mode = 0;
        showTabs = false;
    }

    visible: t > 0
    anchors { left: true; right: true; top: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "glass-launcher"

    // Entrance animation curve (macosSpring, 0.16, 1, 0.3, 1)
    property real t: open ? 1 : 0
    Behavior on t { NumberAnimation { duration: Theme.t; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }

    function icon(name) {
        return Quickshell.iconPath(name || "application-x-executable", "application-x-executable");
    }

    // Collect system applications from DesktopEntries
    property var apps: []
    Timer {
        id: appsT
        interval: 300
        running: true
        onTriggered: {
            root.apps = DesktopEntries.applications.values.filter(e => !e.noDisplay).map(e => ({
                id: e.id,
                name: e.name,
                generic: e.genericName || "",
                desc: e.comment || "",
                src: root.icon(e.icon),
                extra: `${e.id} ${e.genericName} ${(e.keywords ?? []).join(" ")}`.toLowerCase(),
                kind: "app",
                run: () => e.execute()
            })).sort((a, b) => a.name.localeCompare(b.name));
        }
    }
    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() { appsT.restart(); }
    }

    // Active Hyprland Toplevels
    readonly property var winItems: Hyprland.toplevels.values.map(w => ({
        id: "win-" + (w.address ?? ""),
        name: w.title || (w.lastIpcObject?.class ?? "Window"),
        generic: w.lastIpcObject?.class ?? "",
        desc: `Workspace ${w.workspace?.name ?? ""}`,
        src: root.icon(w.lastIpcObject?.class?.toLowerCase()),
        extra: `${w.title} ${w.lastIpcObject?.class}`.toLowerCase(),
        kind: "win",
        run: () => Hyprland.dispatch(`hl.dsp.focus({ window = "address:0x${w.address}" })`)
    }))

    // Subsequence and keyword matching
    function filter(src, q) {
        if (!q) return src.slice(0, 30);
        const l = q.toLowerCase();
        const matches = [];
        for (const it of src) {
            const nameL = it.name.toLowerCase();
            if (nameL.startsWith(l)) {
                matches.push({ it: it, score: 100 - nameL.indexOf(l) });
            } else if (nameL.includes(l)) {
                matches.push({ it: it, score: 50 });
            } else if (it.extra.includes(l)) {
                matches.push({ it: it, score: 10 });
            }
        }
        return matches.sort((a, b) => b.score - a.score).map(m => m.it);
    }

    // Filtered results based on active query & mode
    readonly property var results: {
        const raw = root.query.trim();
        const q = raw.toLowerCase();

        // At startup: pure typing space with zero suggestions until user types or presses Tab
        if (!raw && root.mode === 0 && !root.showTabs) return [];

        // Direct prefix for command execution
        if (raw.startsWith(">") || root.mode === 1) {
            const cmd = raw.startsWith(">") ? raw.slice(1).trim() : raw;
            if (!cmd) return [];
            return [{
                id: "cmd-" + cmd,
                name: cmd,
                generic: "Shell Command",
                desc: "Press Enter to run in background, Shift+Enter to run in Kitty",
                src: root.icon("utilities-terminal"),
                kind: "cmd",
                run: (inKitty) => {
                    if (inKitty) Quickshell.execDetached(["kitty", "-e", "sh", "-c", cmd + "; exec fish"]);
                    else Quickshell.execDetached(["sh", "-c", cmd]);
                }
            }];
        }

        // Calculator items if math or unit conversion is detected
        const items = [];
        if (root.calcResult) {
            items.push({
                id: "calc-res",
                name: `= ${root.calcResult}`,
                generic: "Calculation Result",
                desc: `${raw} = ${root.calcResult} · Press Enter to copy to clipboard`,
                src: root.icon("accessories-calculator"),
                kind: "calc",
                run: () => {
                    Quickshell.execDetached(["wl-copy", root.calcResult]);
                    root.close();
                }
            });
            if (root.mode === 3) return items;
        }

        // Windows Mode
        if (root.mode === 2) {
            return filter(winItems, q);
        }

        // Calculator Mode (if explicit)
        if (root.mode === 3) {
            if (items.length > 0) return items;
            return [{
                id: "calc-hint",
                name: "Calculator & Unit Converter",
                generic: "Math / Currency / Units",
                desc: "Type: 24 * 60, 15% of 250, 50 km to mi, 100 eur to usd",
                src: root.icon("accessories-calculator"),
                kind: "calc",
                run: () => {}
            }];
        }

        // Standard Apps Mode (combine with calculation result if present)
        const appRes = filter(apps, q);
        if (items.length > 0) return items.concat(appRes);
        if (appRes.length > 0) return appRes;

        // Fallback Web Search if no apps match
        if (raw.length > 0) {
            return [{
                id: "web-search",
                name: `Search "${raw}" on Google`,
                generic: "Web Search",
                desc: "Open query in default browser",
                src: root.icon("web-browser"),
                kind: "web",
                run: () => Quickshell.execDetached(["xdg-open", `https://www.google.com/search?q=${encodeURIComponent(raw)}`])
            }];
        }
        return [];
    }

    // Quick calculation via qalc & instant JavaScript arithmetic engine
    Process {
        id: calcProc
        command: ["qalc", "-t", root.query.trim()]
        stdout: StdioCollector {
            onStreamFinished: {
                const res = text.trim();
                if (res && !res.toLowerCase().includes("error") && res !== root.query.trim()) {
                    root.calcResult = res;
                }
            }
        }
    }

    onQueryChanged: {
        sel = 0;
        const q = query.trim();
        let fastFound = false;

        // Instant 0ms arithmetic evaluator
        if (/^[0-9+\-*\/^%().\s]+$/.test(q) && /[+\-*\/^%]/.test(q)) {
            try {
                const clean = q.replace(/\^/g, "**");
                const r = Function('"use strict"; return (' + clean + ')')();
                if (typeof r === "number" && !isNaN(r) && isFinite(r)) {
                    root.calcResult = Number.isInteger(r) ? r.toString() : r.toFixed(4).replace(/\.?0+$/, "");
                    fastFound = true;
                }
            } catch (e) {}
        }

        // Asynchronous qalc for units, currencies, and complex conversions
        if (q.length >= 2 && (/[0-9+\-*\/^%().=]/.test(q) || /^(sin|cos|tan|sqrt|pi|abs|log|ln)\b/i.test(q) || /\b(to|in)\b/i.test(q))) {
            calcProc.command = ["qalc", "-t", q.replace(/^[=>\s]+/, "")];
            calcProc.running = true;
        } else if (!fastFound) {
            root.calcResult = "";
        }
    }

    function activateSelected(inKitty) {
        if (results.length > 0 && sel >= 0 && sel < results.length) {
            results[sel].run(inKitty);
            close();
        }
    }

    // Dark scrim dimming the desktop (35% opacity)
    Rectangle {
        id: scrim
        anchors.fill: parent
        color: "#000000"
        opacity: 0.35 * root.t
        visible: root.t > 0
        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }
    }

    // =========================================================================
    // Apple Intelligence Prismatic Liquid Border Glow
    // Continuous multi-color rotating chromatic iridescent refraction spectrum
    // =========================================================================
    Item {
        id: appleIntelligenceGlow
        anchors.centerIn: panel
        width: panel.width + 4
        height: panel.height + 4
        opacity: root.t
        visible: root.t > 0
        z: panel.z - 1

        property real rotAngle: 0
        NumberAnimation on rotAngle {
            running: root.t > 0
            loops: Animation.Infinite
            from: 0
            to: 360
            duration: 4500
        }

        // 1. Ambient Breathing Iridescent Aura Halo
        Shape {
            id: ambientHalo
            anchors.centerIn: parent
            width: parent.width + 24
            height: parent.height + 24
            opacity: 0.55

            SequentialAnimation on opacity {
                running: root.t > 0
                loops: Animation.Infinite
                NumberAnimation { from: 0.40; to: 0.70; duration: 2200; easing.type: Easing.InOutSine }
                NumberAnimation { from: 0.70; to: 0.40; duration: 2200; easing.type: Easing.InOutSine }
            }

            ShapePath {
                strokeWidth: 6
                strokeColor: "transparent"
                strokeGradient: ConicalGradient {
                    centerX: ambientHalo.width / 2
                    centerY: ambientHalo.height / 2
                    angle: appleIntelligenceGlow.rotAngle
                    GradientStop { position: 0.00; color: "#00F5D4" }
                    GradientStop { position: 0.16; color: "#7209B7" }
                    GradientStop { position: 0.33; color: "#F72585" }
                    GradientStop { position: 0.50; color: "#FF9E00" }
                    GradientStop { position: 0.67; color: "#06D6A0" }
                    GradientStop { position: 0.83; color: "#4CC9F0" }
                    GradientStop { position: 1.00; color: "#00F5D4" }
                }
                PathRectangle {
                    x: 3; y: 3; width: ambientHalo.width - 6; height: ambientHalo.height - 6; radius: 28
                }
            }
        }

        // 2. Razor-Sharp 2.5px Iridescent Refraction Hairline (hugging squircle edge)
        Shape {
            id: prismHairline
            anchors.fill: parent

            ShapePath {
                strokeWidth: 2.5
                strokeColor: "transparent"
                strokeGradient: ConicalGradient {
                    centerX: prismHairline.width / 2
                    centerY: prismHairline.height / 2
                    angle: appleIntelligenceGlow.rotAngle
                    GradientStop { position: 0.00; color: "#70C0D0" }
                    GradientStop { position: 0.14; color: "#B48EAD" }
                    GradientStop { position: 0.28; color: "#F72585" }
                    GradientStop { position: 0.42; color: "#D08770" }
                    GradientStop { position: 0.57; color: "#EBCB8B" }
                    GradientStop { position: 0.71; color: "#A3BE8C" }
                    GradientStop { position: 0.85; color: "#88C0D0" }
                    GradientStop { position: 1.00; color: "#70C0D0" }
                }
                PathRectangle {
                    x: 1; y: 1; width: prismHairline.width - 2; height: prismHairline.height - 2; radius: 22
                }
            }
        }
    }

    // Spotlight floating frosted acrylic panel (Minimalist macOS Sequoia architecture)
    Rectangle {
        id: panel
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(parent.height * 0.16 + 16 * (1 - root.t))
        width: 680
        height: {
            if (!root.hasContent) return 68;
            const tabH = root.showTabs ? 42 : 0;
            const listH = root.results.length === 0 ? 76 : Math.min(6, root.results.length) * 52;
            const footerH = root.results.length > 0 ? 36 : 0;
            return 68 + tabH + listH + footerH + (root.results.length > 0 ? 8 : 0);
        }
        radius: 20
        color: Theme.s1
        border.width: 1
        border.color: Theme.s3
        opacity: root.t
        clip: true

        Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutQuad } }

        // Top specular hairline
        Rectangle {
            anchors { left: parent.left; right: parent.right; top: parent.top }
            anchors.margins: 6
            height: 1
            color: Theme.specular
            opacity: 0.8
            radius: 20
        }

        Column {
            anchors.fill: parent

            // 1. Search Bar Header (68px)
            Item {
                width: parent.width
                height: 68

                Row {
                    anchors { left: parent.left; leftMargin: 20; right: escHint.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
                    spacing: 12

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\u{F002}" // Magnifying glass
                        font.family: Theme.nf
                        font.pixelSize: 20
                        color: Theme.cyan
                    }

                    // Mode Badge Pill (appears only if filtered via Tab, e.g. Windows / Commands)
                    Rectangle {
                        visible: root.mode !== 0
                        anchors.verticalCenter: parent.verticalCenter
                        height: 24
                        width: modeRow.implicitWidth + 14
                        radius: 6
                        color: Qt.rgba(112 / 255, 192 / 255, 208 / 255, 0.18)
                        border.width: 1
                        border.color: Theme.cyan

                        Row {
                            id: modeRow
                            anchors.centerIn: parent
                            spacing: 5
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.modeLabels[root.mode]?.icon || ""
                                font.family: Theme.nf
                                font.pixelSize: 11
                                color: Theme.cyan
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.modeLabels[root.mode]?.label || ""
                                font.family: Theme.ui
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                color: Theme.cyan
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { root.mode = 0; input.forceActiveFocus(); }
                        }
                    }

                    TextInput {
                        id: input
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - (root.mode !== 0 ? modeRow.implicitWidth + 48 : 36)
                        font.family: Theme.ui
                        font.pixelSize: 19
                        font.weight: Font.Normal
                        color: Theme.fg
                        clip: true
                        activeFocusOnTab: true
                        cursorDelegate: Item {}

                        // Fluid animated caret
                        Rectangle {
                            id: caret
                            visible: input.activeFocus
                            x: input.cursorRectangle.x
                            y: input.cursorRectangle.y
                            width: 2.5
                            height: input.cursorRectangle.height
                            radius: 1.25
                            color: Theme.cyan

                            Behavior on x { NumberAnimation { duration: 75; easing.type: Easing.OutQuad } }

                            SequentialAnimation on opacity {
                                running: input.activeFocus
                                loops: Animation.Infinite
                                NumberAnimation { from: 1; to: 1; duration: 500 }
                                NumberAnimation { from: 0.2; to: 0.2; duration: 400 }
                            }
                        }

                        Text {
                            anchors.fill: parent
                            text: root.mode === 1 ? "Type a shell command..." : root.mode === 2 ? "Search open windows..." : root.mode === 3 ? "Enter math expression..." : "Spotlight Search, commands (>), or calc..."
                            font: parent.font
                            color: Theme.mute
                            visible: !input.text
                        }

                        Keys.onEscapePressed: {
                            if (root.showTabs || root.mode !== 0 || input.text) {
                                root.showTabs = false;
                                root.mode = 0;
                                input.text = "";
                            } else {
                                root.close();
                            }
                        }
                        Keys.onReturnPressed: e => root.activateSelected(e.modifiers & Qt.ShiftModifier)
                        Keys.onDownPressed: {
                            if (root.sel < root.results.length - 1) root.sel++;
                        }
                        Keys.onUpPressed: {
                            if (root.sel > 0) root.sel--;
                        }
                        Keys.onTabPressed: {
                            root.showTabs = true;
                            root.mode = (root.mode + 1) % 4;
                            root.sel = 0;
                        }
                        Keys.onBacktabPressed: {
                            root.showTabs = true;
                            root.mode = (root.mode + 3) % 4;
                            root.sel = 0;
                        }
                    }
                }

                // Right Badges & Close Hint
                Row {
                    id: escHint
                    anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                    spacing: 8

                    // Quick Calculation Answer Chip
                    Rectangle {
                        visible: !!root.calcResult
                        anchors.verticalCenter: parent.verticalCenter
                        height: 26
                        width: calcRow.implicitWidth + 16
                        radius: 13
                        color: Qt.rgba(112 / 255, 192 / 255, 208 / 255, 0.20)
                        border.width: 1
                        border.color: Theme.cyan

                        Row {
                            id: calcRow
                            anchors.centerIn: parent
                            spacing: 4
                            Text {
                                text: "= " + root.calcResult
                                font.family: Theme.mono
                                font.pixelSize: 12
                                font.weight: Font.Bold
                                color: Theme.cyan
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Quickshell.execDetached(["wl-copy", root.calcResult]);
                                root.close();
                            }
                        }
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        height: 22
                        width: escTxt.implicitWidth + 10
                        radius: 5
                        color: Qt.rgba(1, 1, 1, 0.08)
                        Text {
                            id: escTxt
                            anchors.centerIn: parent
                            text: "esc"
                            font.family: Theme.mono
                            font.pixelSize: 11
                            color: Theme.mute
                        }
                    }
                }
            }

            // 2. Tabs Bar (revealed when user clicks or presses Tab)
            Rectangle {
                id: tabsBar
                visible: root.showTabs
                width: parent.width
                height: root.showTabs ? 42 : 0
                color: "transparent"
                clip: true

                Behavior on height { NumberAnimation { duration: 160; easing.type: Easing.OutQuad } }

                Row {
                    anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
                    spacing: 8

                    Repeater {
                        model: root.modeLabels

                        Rectangle {
                            id: tabChip
                            required property var modelData
                            height: 26
                            width: chipRow.implicitWidth + 18
                            radius: 8
                            color: root.mode === modelData.id ? Qt.rgba(112 / 255, 192 / 255, 208 / 255, 0.22) : chipHov.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.05)
                            border.width: 1
                            border.color: root.mode === modelData.id ? Theme.cyan : Qt.rgba(1, 1, 1, 0.12)

                            Row {
                                id: chipRow
                                anchors.centerIn: parent
                                spacing: 6
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: tabChip.modelData.icon
                                    font.family: Theme.nf
                                    font.pixelSize: 11
                                    color: root.mode === tabChip.modelData.id ? Theme.cyan : Theme.sub
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: tabChip.modelData.label
                                    font.family: Theme.ui
                                    font.pixelSize: 11
                                    font.weight: root.mode === tabChip.modelData.id ? Font.Bold : Font.Normal
                                    color: root.mode === tabChip.modelData.id ? Theme.fg : Theme.sub
                                }
                            }

                            MouseArea {
                                id: chipHov
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.mode = tabChip.modelData.id;
                                    root.sel = 0;
                                    input.forceActiveFocus();
                                }
                            }
                        }
                    }
                }
            }

            // Divider Hairline
            Rectangle {
                width: parent.width
                height: 1
                color: Qt.rgba(1, 1, 1, 0.08)
                visible: root.hasContent && (root.results.length > 0 || root.showTabs)
            }

            // 3. Results List (Single Column)
            Item {
                width: parent.width
                height: parent.height - 68 - (root.showTabs ? 42 : 0) - (root.results.length > 0 ? 37 : 0)
                visible: root.hasContent
                clip: true

                ListView {
                    id: resList
                    anchors { fill: parent; margins: 8; leftMargin: 12; rightMargin: 12 }
                    spacing: 3
                    clip: true
                    model: root.results
                    boundsBehavior: Flickable.StopAtBounds
                    currentIndex: root.sel
                    onCurrentIndexChanged: root.sel = currentIndex

                    delegate: Rectangle {
                        id: itemCard
                        required property var modelData
                        required property int index

                        width: resList.width
                        height: itemCard.modelData.kind === "calc" ? 58 : 50
                        radius: 12
                        color: root.sel === index ? Qt.rgba(1, 1, 1, 0.12) : itemHover.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
                        border.width: root.sel === index ? 1 : 0
                        border.color: Theme.s3
                        clip: true

                        // Top specular catch on selected item
                        Rectangle {
                            visible: root.sel === itemCard.index
                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }
                            height: 1
                            color: Theme.specular
                            opacity: 0.6
                        }

                        Item {
                            anchors { fill: parent; leftMargin: 12; rightMargin: 14 }

                            Row {
                                anchors { left: parent.left; right: badgeItem.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                spacing: 12

                                // Icon
                                Rectangle {
                                    width: 32
                                    height: 32
                                    radius: 8
                                    color: Qt.rgba(1, 1, 1, 0.05)
                                    anchors.verticalCenter: parent.verticalCenter

                                    Image {
                                        anchors.centerIn: parent
                                        width: 26
                                        height: 26
                                        source: itemCard.modelData.src || ""
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                        visible: itemCard.modelData.kind !== "calc"
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        visible: itemCard.modelData.kind === "calc"
                                        text: "\u{F01EC}"
                                        font.family: Theme.nf
                                        font.pixelSize: 18
                                        color: Theme.cyan
                                    }
                                }

                                // Title and Subtitle
                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - 44
                                    spacing: 1

                                    Text {
                                        width: parent.width
                                        elide: Text.ElideRight
                                        text: itemCard.modelData.name
                                        font.family: itemCard.modelData.kind === "calc" ? Theme.mono : Theme.ui
                                        font.pixelSize: itemCard.modelData.kind === "calc" ? 15 : 13
                                        font.weight: Font.DemiBold
                                        color: itemCard.modelData.kind === "calc" ? Theme.cyan : Theme.fg
                                    }

                                    Text {
                                        width: parent.width
                                        elide: Text.ElideRight
                                        text: itemCard.modelData.generic || itemCard.modelData.desc || ""
                                        font.family: Theme.ui
                                        font.pixelSize: 10
                                        color: Theme.sub
                                    }
                                }
                            }

                            // Right Action / Category Badge
                            Row {
                                id: badgeItem
                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                spacing: 8

                                // Action Hint when Selected
                                Rectangle {
                                    visible: root.sel === itemCard.index
                                    height: 22
                                    width: actTxt.implicitWidth + 12
                                    radius: 6
                                    color: Qt.rgba(112 / 255, 192 / 255, 208 / 255, 0.18)
                                    border.width: 1
                                    border.color: Theme.cyan

                                    Text {
                                        id: actTxt
                                        anchors.centerIn: parent
                                        text: itemCard.modelData.kind === "calc" ? "↵ Copy" : itemCard.modelData.kind === "cmd" ? "↵ Run" : itemCard.modelData.kind === "win" ? "↵ Switch" : "↵ Open"
                                        font.family: Theme.ui
                                        font.pixelSize: 10
                                        font.weight: Font.Bold
                                        color: Theme.cyan
                                    }
                                }

                                // Category Label when not selected
                                Text {
                                    visible: root.sel !== itemCard.index
                                    text: itemCard.modelData.kind === "calc" ? "Math" : itemCard.modelData.kind === "cmd" ? "Command" : itemCard.modelData.kind === "win" ? "Window" : "Application"
                                    font.family: Theme.ui
                                    font.pixelSize: 11
                                    color: Theme.mute
                                }
                            }
                        }

                        MouseArea {
                            id: itemHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.sel = itemCard.index;
                                root.activateSelected(false);
                            }
                        }
                    }
                }

                // Empty State Placeholder
                Item {
                    anchors.centerIn: parent
                    visible: root.results.length === 0 && root.hasContent

                    Column {
                        anchors.centerIn: parent
                        spacing: 8
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "\u{F002}"
                            font.family: Theme.nf
                            font.pixelSize: 24
                            color: Theme.mute
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "No results found"
                            font.family: Theme.ui
                            font.pixelSize: 12
                            color: Theme.mute
                        }
                    }
                }
            }

            // 4. Minimal Bottom Footer (36px)
            Item {
                width: parent.width
                height: 36
                visible: root.results.length > 0 && root.hasContent

                Rectangle {
                    anchors { left: parent.left; right: parent.right; top: parent.top }
                    height: 1
                    color: Qt.rgba(1, 1, 1, 0.06)
                }

                Item {
                    anchors { fill: parent; leftMargin: 16; rightMargin: 16 }

                    Text {
                        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                        text: `${root.results.length} result${root.results.length === 1 ? "" : "s"}`
                        font.family: Theme.ui
                        font.pixelSize: 10
                        color: Theme.mute
                    }

                    Row {
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        spacing: 12

                        Text {
                            text: "↵ Open"
                            font.family: Theme.ui
                            font.pixelSize: 10
                            color: Theme.sub
                        }
                        Text {
                            text: "↑↓ Navigate"
                            font.family: Theme.ui
                            font.pixelSize: 10
                            color: Theme.mute
                        }
                        Text {
                            text: "⇥ Mode"
                            font.family: Theme.ui
                            font.pixelSize: 10
                            color: Theme.mute
                        }
                        Text {
                            text: "esc Close"
                            font.family: Theme.ui
                            font.pixelSize: 10
                            color: Theme.mute
                        }
                    }
                }
            }
        }
    }
}
