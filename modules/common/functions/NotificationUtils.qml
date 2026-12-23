import Quickshell
pragma Singleton

Singleton {
    id: root

    /**
     * @param { string } summary
     * @returns { string }
     */
    function findSuitableMaterialSymbol(summary = "") {
        const defaultType = 'chat';
        if (summary.length === 0)
            return defaultType;

        const keywordsToTypes = {
            "reboot": 'restart_alt',
            "record": 'screen_record',
            "low battery": 'battery_alert',
            "battery": 'power',
            "power": 'power',
            "screenshot": 'screenshot_monitor',
            "welcome": 'waving_hand',
            "time": 'scheduleb',
            "installed": 'download',
            "configuration reloaded": 'reset_wrench',
            "unable": 'question_mark',
            "couldn't": 'question_mark',
            "config": 'reset_wrench',
            "update": 'update',
            "ai response": 'neurology',
            "control": 'settings',
            "upsca": 'compare',
            "music": 'queue_music',
            "install": 'deployed_code_update',
            "input": 'keyboard_alt',
            "preedit": 'keyboard_alt',
            "startswith:file": 'folder_copy'
        };
        const lowerSummary = summary.toLowerCase();
        for (const [keyword, type] of Object.entries(keywordsToTypes)) {
            if (keyword.startsWith('startswith:')) {
                const startsWithKeyword = keyword.replace('startswith:', '');
                if (lowerSummary.startsWith(startsWithKeyword))
                    return type;

            } else if (lowerSummary.includes(keyword)) {
                return type;
            }
        }
        return defaultType;
    }

    /**
     * @param { number | string | Date } timestamp
     * @returns { string }
     */
    function getFriendlyNotifTimeString(timestamp) {
        if (!timestamp)
            return '';

        const messageTime = new Date(timestamp);
        const now = new Date();
        const diffMs = now.getTime() - messageTime.getTime();
        // Less than 1 minute
        if (diffMs < 60000)
            return 'Now';

        // Same day - show relative time
        if (messageTime.toDateString() === now.toDateString()) {
            const diffMinutes = Math.floor(diffMs / 60000);
            const diffHours = Math.floor(diffMs / 3.6e+06);
            if (diffHours > 0)
                return `${diffHours}h`;
            else
                return `${diffMinutes}m`;
        }
        // Yesterday
        if (messageTime.toDateString() === new Date(now.getTime() - 8.64e+07).toDateString())
            return 'Yesterday';

        // Older dates
        return Qt.formatDateTime(messageTime, "MMMM dd");
    }

    /**
     * The day a notification is listed under: "Today", "Yesterday" or "21 December".
     */
    function dayLabel(timestamp, now) {
        const date = new Date(timestamp);
        if (date.toDateString() === now.toDateString())
            return "Today";
        const yesterday = new Date(now);
        yesterday.setDate(now.getDate() - 1);
        if (date.toDateString() === yesterday.toDateString())
            return "Yesterday";
        return Qt.formatDateTime(date, date.getFullYear() === now.getFullYear() ? "d MMMM" : "d MMMM yyyy");
    }

    /**
     * "Now", "38 min ago" or "2 h ago".
     */
    function relativeTime(timestamp, now) {
        const minutes = Math.floor((now.getTime() - timestamp) / 60000);
        if (minutes < 1)
            return "Now";
        return minutes < 60 ? `${minutes} min ago` : `${Math.floor(minutes / 60)} h ago`;
    }

    function processNotificationBody(body, appName) {
        let processedBody = body;
        // Clean Chromium-based browsers notifications - remove first line
        if (appName) {
            const lowerApp = appName.toLowerCase();
            const chromiumBrowsers = ["brave", "chrome", "chromium", "vivaldi", "opera", "microsoft edge"];
            if (chromiumBrowsers.some((name) => {
                return lowerApp.includes(name);
            })) {
                const lines = body.split('\n\n');
                if (lines.length > 1 && lines[0].startsWith('<a'))
                    processedBody = lines.slice(1).join('\n\n');

            }
        }
        processedBody = processedBody.replace(/<img/gi, '\n\n<img');
        return processedBody;
    }

}
