pragma Singleton

import Quickshell
import Quickshell.Services.Mpris
import QtQuick

// активный плеер (играющий или первый)
Singleton {
    id: root

    readonly property var players: Mpris.players.values
    readonly property MprisPlayer player: players.find(p => p.isPlaying) ?? players[0] ?? null
    readonly property bool playing: player?.isPlaying ?? false
    property real position: 0

    function time(s) {
        s = Math.max(0, Math.floor(s || 0));
        const h = Math.floor(s / 3600);
        const m = Math.floor((s % 3600) / 60);
        const sec = s % 60;
        if (h > 0) return `${h}:${String(m).padStart(2, "0")}:${String(sec).padStart(2, "0")}`;
        return `${m}:${String(sec).padStart(2, "0")}`;
    }

    // позицию mpris надо опрашивать
    Timer {
        running: root.playing
        interval: 500
        repeat: true
        onTriggered: root.position = root.player?.position ?? 0
    }

    // новый трек — позицию сразу, не ждать опроса
    readonly property string track: player ? `${player.trackArtist}\n${player.trackTitle}` : ""
    onTrackChanged: position = player?.position ?? 0
}
