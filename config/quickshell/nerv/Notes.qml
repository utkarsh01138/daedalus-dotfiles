pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Notifications

// Notifications service: new alerts trigger the top island and Glyph flash; history is stored in Quick Settings
Singleton {
    id: root

    readonly property var list: server.trackedNotifications.values
    property var times: ({}) // id -> timestamp arrived: Quickshell Notification objects don't carry their own arrival time
    property var recentKeys: ({}) // key -> timestamp to deduplicate repeat events
    signal arrived(var n)

    // Long-running task progress — hint value (notify-send -h int:value:64 ...): rendered on bottom Glyph bar
    readonly property var task: list.slice().reverse().find(n => (n.hints && n.hints.value !== undefined)) ?? null

    NotificationServer {
        id: server
        actionsSupported: true
        imageSupported: true
        keepOnReload: false
        onNotification: n => {
            const now = Date.now();
            const key = `${n.appName || ""}:${n.summary || ""}:${n.body || ""}`;
            if (root.recentKeys && root.recentKeys[key] && (now - root.recentKeys[key] < 3500)) return;
            n.tracked = true;
            root.recentKeys = Object.assign({}, root.recentKeys, { [key]: now });
            root.times = Object.assign({}, root.times, { [n.id]: now });
            if (!Theme.state.dnd || n.urgency === NotificationUrgency.Critical) root.arrived(n);
        }
    }

    function clear() { for (const n of list.slice()) n.dismiss(); }
    function ago(n, now) {
        const m = Math.floor((now - (times[n.id] ?? now)) / 60000);
        return m < 1 ? "now" : m < 60 ? `${m} min` : `${Math.floor(m / 60)} h`;
    }

    // Sync unread notification count to state (for lockscreen display, e.g. "3 notifications")
    onListChanged: if (Theme.state.unread !== list.length) Theme.state.unread = list.length
}
