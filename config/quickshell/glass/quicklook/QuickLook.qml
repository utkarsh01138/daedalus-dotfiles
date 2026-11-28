import QtQuick
import QtQuick.Controls
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.components
import qs.settings

// Profile 4: glass — macOS Quick Look Instant File Preview.
// Centered floating frosted acrylic preview card triggered on Space or Super+Shift+Space.
// Seamlessly inspects high-resolution images, source code/markdown with line numbering,
// audio files, and clipboard buffers with 0ms launch overhead.
PanelWindow {
    id: root

    property bool open: false
    property string targetPath: ""
    property string clipText: ""
    property string fileType: "text" // "image" | "code" | "audio" | "file" | "text"
    property string fileSizeStr: ""

    function toggle() {
        if (open) close();
        else inspectClipboard();
    }

    function show() {
        inspectClipboard();
    }

    function preview(path) {
        if (!path) return;
        targetPath = path.startsWith("file://") ? path.slice(7) : path;
        determineType(targetPath);
        open = true;
    }

    function close() {
        open = false;
        targetPath = "";
        clipText = "";
    }

    // Inspect current Wayland clipboard via wl-paste
    Process {
        id: clipProc
        command: ["wl-paste"]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim();
                root.clipText = raw;
                if (raw.startsWith("/") || raw.startsWith("file://")) {
                    root.preview(raw);
                } else if (raw.length > 0) {
                    root.targetPath = "";
                    root.fileType = "text";
                    root.open = true;
                } else {
                    // Fallback to recent wallpaper or screenshot
                    root.preview(Theme.wallSrc(Theme.wall));
                }
            }
        }
    }

    function inspectClipboard() {
        clipProc.running = true;
    }

    function determineType(p) {
        const ext = p.split(".").pop().toLowerCase();
        if (["png", "jpg", "jpeg", "webp", "svg", "gif", "bmp"].includes(ext)) {
            fileType = "image";
        } else if (["txt", "md", "py", "rs", "js", "ts", "json", "qml", "sh", "conf", "toml", "yaml", "yml", "c", "cpp", "h", "css", "html"].includes(ext)) {
            fileType = "code";
            codeReader.path = p;
            codeReader.reload();
        } else if (["mp3", "wav", "flac", "ogg", "m4a", "opus"].includes(ext)) {
            fileType = "audio";
        } else {
            fileType = "file";
        }

        // Query file size via stat
        statProc.command = ["stat", "-c", "%s", p];
        statProc.running = true;
    }

    FileView {
        id: codeReader
        path: ""
        blockAllReads: true
        printErrors: false
    }

    Process {
        id: statProc
        command: ["stat"]
        stdout: StdioCollector {
            onStreamFinished: {
                const bytes = parseInt(text.trim()) || 0;
                if (bytes > 1048576) root.fileSizeStr = (bytes / 1048576).toFixed(1) + " MB";
                else if (bytes > 1024) root.fileSizeStr = (bytes / 1024).toFixed(1) + " KB";
                else root.fileSizeStr = bytes + " B";
            }
        }
    }

    property real t: open ? 1 : 0
    Behavior on t { NumberAnimation { duration: Theme.t; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }

    visible: t > 0
    anchors { left: true; right: true; top: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "glass-quicklook"

    // Dimmed background scrim
    Rectangle {
        id: scrim
        anchors.fill: parent
        color: "#000000"
        opacity: 0.45 * root.t
        visible: root.t > 0
        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }
    }

    // Centered Quick Look Floating Acrylic Card
    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(840, parent.width - 48)
        height: Math.min(620, parent.height - 64)
        radius: 22
        color: Theme.s1
        border.width: 1
        border.color: Theme.s3
        clip: true
        opacity: root.t
        scale: 0.95 + 0.05 * root.t

        Behavior on scale { NumberAnimation { duration: Theme.t; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }

        // Top specular hairline
        Rectangle {
            anchors { left: parent.left; right: parent.right; top: parent.top }
            anchors.margins: 6
            height: 1
            color: Theme.specular
            opacity: 0.8
            radius: card.radius
        }

        // Top Header Toolbar
        Rectangle {
            id: toolbar
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: 52
            color: Qt.rgba(0, 0, 0, 0.15)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.06)

            Row {
                anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
                spacing: 10

                // Quick Look Icon
                Text {
                    text: "\u{F06E}" // Eye glyph
                    font.family: Theme.nf
                    font.pixelSize: 15
                    color: Theme.cyan
                    anchors.verticalCenter: parent.verticalCenter
                }

                // File Name / Title
                Text {
                    text: root.targetPath ? root.targetPath.split("/").pop() : "Clipboard Preview"
                    font.family: Theme.ui
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: Theme.fg
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideMiddle
                    width: Math.min(420, implicitWidth)
                }

                // File Size Pill
                Rectangle {
                    visible: !!root.fileSizeStr
                    height: 20
                    width: sizeTxt.implicitWidth + 12
                    radius: 10
                    color: Qt.rgba(1, 1, 1, 0.08)
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        id: sizeTxt
                        anchors.centerIn: parent
                        text: root.fileSizeStr
                        font.family: Theme.ui
                        font.pixelSize: 10
                        color: Theme.sub
                    }
                }
            }

            // Right Action Controls: Open with default app & Close
            Row {
                anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                spacing: 10

                // Open with App
                Rectangle {
                    visible: !!root.targetPath
                    height: 28
                    width: openLbl.implicitWidth + 18
                    radius: 8
                    color: hovOpen.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.08)
                    border.width: 1
                    border.color: Theme.s3

                    Row {
                        anchors.centerIn: parent
                        spacing: 6
                        Text { text: "\u{F08E}"; font.family: Theme.nf; font.pixelSize: 11; color: Theme.fg }
                        Text { id: openLbl; text: "Open"; font.family: Theme.ui; font.pixelSize: 11; font.weight: Font.Medium; color: Theme.fg }
                    }

                    MouseArea {
                        id: hovOpen
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Quickshell.execDetached(["xdg-open", root.targetPath]);
                            root.close();
                        }
                    }
                }

                // Close Button
                Rectangle {
                    width: 28
                    height: 28
                    radius: 14
                    color: hovClose.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.08)

                    Text {
                        anchors.centerIn: parent
                        text: "\u{F00D}"
                        font.family: Theme.nf
                        font.pixelSize: 11
                        color: Theme.sub
                    }

                    MouseArea {
                        id: hovClose
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.close()
                    }
                }
            }
        }

        // =====================================================================
        // PREVIEW CONTENT VIEWERS
        // =====================================================================
        Item {
            anchors { left: parent.left; right: parent.right; top: toolbar.bottom; bottom: parent.bottom; margins: 16 }

            // 1. Image Viewer (High-res with scale-to-fit)
            Image {
                visible: root.fileType === "image" && !!root.targetPath
                anchors.fill: parent
                fillMode: Image.PreserveAspectFit
                source: root.targetPath ? "file://" + root.targetPath : ""
                asynchronous: true
                smooth: true
            }

            // 2. Code & Text Viewer (Scrollable monospace with line numbers)
            Flickable {
                visible: root.fileType === "code" || root.fileType === "text"
                anchors.fill: parent
                contentWidth: width
                contentHeight: textDisplay.height + 24
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Row {
                    width: parent.width
                    spacing: 12

                    // Line Numbers Column
                    Column {
                        width: 38
                        spacing: 0
                        Repeater {
                            readonly property string rawText: root.fileType === "code" ? codeReader.text() : root.clipText
                            model: Math.min(250, (rawText.split("\n").length || 1))
                            Text {
                                required property int index
                                width: 38
                                text: String(index + 1)
                                font.family: Theme.mono
                                font.pixelSize: 11
                                color: Theme.mute
                                horizontalAlignment: Text.AlignRight
                            }
                        }
                    }

                    // Code / Text Display
                    Text {
                        id: textDisplay
                        width: parent.width - 50
                        text: root.fileType === "code" ? codeReader.text() : root.clipText
                        font.family: Theme.mono
                        font.pixelSize: 11
                        color: Theme.fg
                        wrapMode: Text.WrapAnywhere
                    }
                }
            }

            // 3. Audio Preview Card
            Column {
                visible: root.fileType === "audio"
                anchors.centerIn: parent
                spacing: 18

                Rectangle {
                    width: 90
                    height: 90
                    radius: 45
                    color: Qt.rgba(112/255, 192/255, 208/255, 0.15)
                    border.width: 2
                    border.color: Theme.cyan
                    anchors.horizontalCenter: parent.horizontalCenter

                    Text {
                        anchors.centerIn: parent
                        text: "\u{F0025}" // Musical Note
                        font.family: Theme.nf
                        font.pixelSize: 36
                        color: Theme.cyan
                    }
                }

                Text {
                    text: root.targetPath.split("/").pop()
                    font.family: Theme.ui
                    font.pixelSize: 14
                    font.weight: Font.Bold
                    color: Theme.fg
                    anchors.horizontalCenter: parent.horizontalCenter
                }

                // Audio Playback with mpv
                Rectangle {
                    width: 140
                    height: 36
                    radius: 18
                    color: Theme.cyan
                    anchors.horizontalCenter: parent.horizontalCenter

                    Row {
                        anchors.centerIn: parent
                        spacing: 8
                        Text { text: "\u{F04B}"; font.family: Theme.nf; font.pixelSize: 13; color: Theme.bg }
                        Text { text: "Play Audio"; font.family: Theme.ui; font.pixelSize: 12; font.weight: Font.Bold; color: Theme.bg }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Quickshell.execDetached(["mpv", "--no-video", root.targetPath])
                    }
                }
            }

            // 4. Default Generic File Card
            Column {
                visible: root.fileType === "file"
                anchors.centerIn: parent
                spacing: 16

                Text {
                    text: "\u{F016}" // Document File glyph
                    font.family: Theme.nf
                    font.pixelSize: 64
                    color: Theme.sub
                    anchors.horizontalCenter: parent.horizontalCenter
                }

                Text {
                    text: root.targetPath.split("/").pop()
                    font.family: Theme.ui
                    font.pixelSize: 15
                    font.weight: Font.Bold
                    color: Theme.fg
                    anchors.horizontalCenter: parent.horizontalCenter
                }

                Text {
                    text: root.targetPath
                    font.family: Theme.ui
                    font.pixelSize: 11
                    color: Theme.mute
                    anchors.horizontalCenter: parent.horizontalCenter
                }
            }
        }

        // Global Key Handlers: Space / Esc dismiss Quick Look
        focus: true
        Keys.onEscapePressed: root.close()
        Keys.onSpacePressed: root.close()
    }
}
