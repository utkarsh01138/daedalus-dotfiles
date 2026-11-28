import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.components

// Profile 4: glass — macOS "Shake to Find Cursor" Pointer Beacon.
// Detects rapid mouse jiggles and projects a floating frosted acrylic lens & specular refraction ring
// directly around the pointer with spring physics, allowing instant cursor localization on high-res displays.
// Uses an empty Wayland layer mask (mask: Region {}) so clicks pass through 100% without hindrance.
PanelWindow {
    id: root

    visible: active || beaconOpacity > 0
    anchors { left: true; right: true; top: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "glass-shake-cursor"

    // Zero-impact pass-through mask: guarantee never intercepting mouse clicks
    mask: Region {}

    property real curX: 0
    property real curY: 0
    property bool active: false
    property real beaconScale: 0.5
    property real beaconOpacity: 0.0

    // Runs the ultra-low-overhead socket monitor daemon (~0.1% CPU)
    Process {
        id: detector
        running: true
        command: ["python3", Quickshell.shellPath("cursor/shake_detector.py")]
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: line => {
                const parts = line.trim().split(" ");
                if (parts[0] === "SHAKE") {
                    root.curX = parseFloat(parts[1]) || root.curX;
                    root.curY = parseFloat(parts[2]) || root.curY;
                    root.triggerShake();
                } else if (parts[0] === "MOVE") {
                    root.curX = parseFloat(parts[1]) || root.curX;
                    root.curY = parseFloat(parts[2]) || root.curY;
                    decayTimer.restart();
                } else if (parts[0] === "STOP") {
                    decayTimer.restart();
                }
            }
        }
    }

    function triggerShake() {
        active = true;
        beaconOpacity = 1.0;
        beaconScale = 1.35;
        decayTimer.restart();
    }

    Timer {
        id: decayTimer
        interval: 650
        onTriggered: {
            root.active = false;
            root.beaconOpacity = 0.0;
            root.beaconScale = 0.4;
        }
    }

    // Floating Magnified Cursor Beacon Lens
    Item {
        id: beacon
        x: root.curX - width / 2
        y: root.curY - height / 2
        width: 100
        height: 100
        visible: root.beaconOpacity > 0.01
        opacity: root.beaconOpacity
        scale: root.beaconScale

        Behavior on x { NumberAnimation { duration: 40; easing.type: Easing.OutQuad } }
        Behavior on y { NumberAnimation { duration: 40; easing.type: Easing.OutQuad } }
        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
        Behavior on opacity { NumberAnimation { duration: 350; easing.type: Easing.OutQuad } }

        // Outer chromatic refraction ring
        Rectangle {
            anchors.centerIn: parent
            width: parent.width + 24
            height: parent.height + 24
            radius: width / 2
            color: "transparent"
            border.width: 2
            border.color: Theme.cyan
            opacity: 0.6

            SequentialAnimation on scale {
                running: root.active
                loops: Animation.Infinite
                NumberAnimation { from: 0.95; to: 1.15; duration: 450; easing.type: Easing.InOutQuad }
                NumberAnimation { from: 1.15; to: 0.95; duration: 450; easing.type: Easing.InOutQuad }
            }
        }

        // Secondary pulsing wave ring
        Rectangle {
            anchors.centerIn: parent
            width: parent.width + 48
            height: parent.height + 48
            radius: width / 2
            color: "transparent"
            border.width: 1.5
            border.color: Qt.rgba(180/255, 142/255, 173/255, 0.7) // Soft Lavender prismatic wave
            opacity: 0.4

            SequentialAnimation on scale {
                running: root.active
                loops: Animation.Infinite
                NumberAnimation { from: 1.1; to: 1.3; duration: 600; easing.type: Easing.OutQuad }
                NumberAnimation { from: 1.3; to: 1.1; duration: 600; easing.type: Easing.InQuad }
            }
        }

        // Frosted acrylic core magnifying lens
        Rectangle {
            anchors.centerIn: parent
            width: parent.width
            height: parent.height
            radius: width / 2
            color: Qt.rgba(Theme.s1.r, Theme.s1.g, Theme.s1.b, 0.55)
            border.width: 2
            border.color: Theme.specular

            // Top specular catch
            Rectangle {
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
                height: 2
                radius: 1
                color: Theme.specular
                opacity: 0.9
            }

            // Crosshair / Pointer Target Reticle
            Rectangle {
                anchors.centerIn: parent
                width: 12
                height: 12
                radius: 6
                color: Theme.cyan
                border.width: 2
                border.color: "#FFFFFF"
            }
        }
    }
}
