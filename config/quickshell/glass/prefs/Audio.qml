import QtQuick
import Quickshell.Services.Pipewire
import qs

// Sound page for macOS-style System Settings: Output & Input cards with volume slider, mute switch, live peak bar, and device selector.
Column {
    id: root

    property bool live: true
    readonly property var outs: devs(true)
    readonly property var ins: devs(false)
    readonly property string caption: `${outs.length} outputs · ${ins.length} inputs`

    function devs(out) {
        return Pipewire.nodes.values.filter(n => n.audio && !n.isStream && (out ? n.isSink : (n.type & PwNodeType.Source)))
            .map(n => Object.assign({ node: n }, split(n)))
            .sort((a, b) => a.card.localeCompare(b.card) || a.port.localeCompare(b.port));
    }

    function split(n) {
        const d = n.description || n.name;
        const nick = (n.nickname || "").replace(/ #\d+$/, "");
        if (nick && d.startsWith(nick + " ")) return { card: nick, port: d.slice(nick.length + 1) };
        const bus = d.match(/\(((?:HDMI|DP)[^)]*)\)/);
        if (nick && d.includes(`[${nick}]`)) return { card: bus ? bus[1] : "", port: nick };
        return { card: "", port: d };
    }

    spacing: 18

    Side { out: true; label: "Output"; glyph: "\u{F057E}"; node: Sys.sink; list: root.outs }
    Side { out: false; label: "Input"; glyph: "\u{F036C}"; node: Sys.mic; list: root.ins }

    component Side: PrefsCard {
        id: side
        required property bool out
        required property string label
        required property string glyph
        required property var node
        required property var list

        readonly property int cur: list.findIndex(d => d.node === node)
        readonly property bool hasAudio: !!(side.node && side.node.audio)
        readonly property real volPct: hasAudio ? Math.round(side.node.audio.volume * 100) : 0
        readonly property bool isMuted: hasAudio ? !!side.node.audio.muted : false

        function pick(i) {
            if (!list.length) return;
            const entry = list[(i + list.length) % list.length];
            const n = entry ? entry.node : null;
            if (!n) return;
            if (out) Pipewire.preferredDefaultAudioSink = n;
            else Pipewire.preferredDefaultAudioSource = n;
        }

        heading: side.label

        // Peak meter capture active only while Sound pane is visible
        PwNodePeakMonitor { id: peak; node: root.live ? side.node : null; onNodeChanged: side.lv = 0 }
        readonly property real at: Math.max(0, Math.min(1, 1 + Math.log10(peak.peak)))
        property real lv: 0
        onAtChanged: lv = Math.max(lv, at)
        Timer { interval: 33; repeat: true; running: root.live && side.lv > 0; onTriggered: side.lv = Math.max(side.at, side.lv - 0.03) }

        content: [
            // Row 1: Volume slider + Mute switch
            Item {
                width: parent.width
                height: 56

                Row {
                    anchors { left: parent.left; right: muteCtl.left; leftMargin: 14; rightMargin: 16; verticalCenter: parent.verticalCenter }
                    spacing: 12

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: side.isMuted ? (side.out ? "\u{F0581}" : "\u{F036D}") : side.glyph
                        font.family: Theme.nf
                        font.pixelSize: 16
                        color: side.isMuted ? Theme.red : Theme.cyan
                    }

                    Dial {
                        width: parent.width - 28
                        anchors.verticalCenter: parent.verticalCenter
                        enabled: side.hasAudio
                        live: true
                        unit: "%"
                        value: side.volPct
                        onMoved: v => {
                            if (!side.hasAudio) return;
                            if (side.out) side.node.audio.muted = false;
                            side.node.audio.volume = v / 100;
                        }
                    }
                }

                Row {
                    id: muteCtl
                    anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    spacing: 8

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Mute"
                        font.family: Theme.ui
                        font.pixelSize: 12
                        color: Theme.sub
                    }
                    Toggle {
                        enabled: side.hasAudio
                        on: side.isMuted
                        onFlip: { if (side.hasAudio) side.node.audio.muted = !side.node.audio.muted; }
                    }
                }

                Rectangle {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 14; rightMargin: 14 }
                    height: 1
                    color: Theme.light ? Qt.rgba(0, 0, 0, 0.06) : Qt.rgba(255, 255, 255, 0.07)
                }
            },

            // Row 2: Live signal peak bar
            Item {
                width: parent.width
                height: 40

                Text {
                    id: lvlLbl
                    anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                    text: side.isMuted ? "Signal (muted)" : (side.out ? "Output Level" : "Input Level")
                    font.family: Theme.ui
                    font.pixelSize: 12
                    color: Theme.sub
                }

                Row {
                    anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    spacing: 4

                    Repeater {
                        model: 16
                        Rectangle {
                            required property int index
                            readonly property bool lit: (index + 1) / 16 <= side.lv
                            width: 12
                            height: 6
                            radius: 3
                            color: lit
                                ? (index >= 13 ? Theme.red : Theme.cyan)
                                : (Theme.light ? Qt.rgba(0, 0, 0, 0.10) : Qt.rgba(255, 255, 255, 0.12))
                        }
                    }
                }

                Rectangle {
                    visible: side.list.length > 0
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 14; rightMargin: 14 }
                    height: 1
                    color: Theme.light ? Qt.rgba(0, 0, 0, 0.06) : Qt.rgba(255, 255, 255, 0.07)
                }
            },

            // Row 3: Selectable Hardware Device List
            Column {
                width: parent.width
                spacing: 2

                Text {
                    visible: !side.list.length
                    width: parent.width
                    height: 38
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: "No hardware devices detected"
                    font.family: Theme.ui
                    font.pixelSize: 12
                    color: Theme.mute
                }

                Repeater {
                    model: side.list

                    Item {
                        id: dv
                        required property var modelData
                        required property int index
                        readonly property bool active: index === side.cur

                        width: parent.width
                        height: 40

                        Rectangle {
                            anchors { fill: parent; leftMargin: 6; rightMargin: 6; topMargin: 2; bottomMargin: 2 }
                            radius: 9
                            color: dv.active
                                ? (Theme.light ? Qt.rgba(0, 122 / 255, 1, 0.12) : Qt.rgba(112 / 255, 192 / 255, 208 / 255, 0.14))
                                : (hovDev.containsMouse ? (Theme.light ? Qt.rgba(0, 0, 0, 0.04) : Qt.rgba(255, 255, 255, 0.05)) : "transparent")

                            // Selection radio ring
                            Rectangle {
                                id: rad
                                x: 12
                                anchors.verticalCenter: parent.verticalCenter
                                width: 14
                                height: 14
                                radius: 7
                                color: dv.active ? Theme.cyan : "transparent"
                                border.width: dv.active ? 0 : 1.5
                                border.color: Theme.mute

                                Rectangle {
                                    visible: dv.active
                                    anchors.centerIn: parent
                                    width: 5
                                    height: 5
                                    radius: 2.5
                                    color: "#FFFFFF"
                                }
                            }

                            Text {
                                anchors { left: rad.right; leftMargin: 10; right: cardTag.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                elide: Text.ElideMiddle
                                text: dv.modelData.port
                                textFormat: Text.PlainText
                                font.family: Theme.ui
                                font.pixelSize: 12
                                font.weight: dv.active ? Font.DemiBold : Font.Normal
                                color: dv.active ? Theme.fg : Theme.sub
                            }

                            Text {
                                id: cardTag
                                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                text: dv.modelData.card
                                font.family: Theme.ui
                                font.pixelSize: 11
                                color: Theme.mute
                            }

                            MouseArea {
                                id: hovDev
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: side.pick(dv.index)
                            }
                        }
                    }
                }
            }
        ]
    }
}
