pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions

Singleton {
    id: root

    readonly property var options: Config.options?.bar?.aiUsage
    readonly property bool enabled: options?.enable ?? true
    readonly property bool paused: options?.paused ?? false
    readonly property int refreshIntervalMinutes: Math.max(1, options?.refreshIntervalMinutes ?? 5)
    readonly property int staleAfterSeconds: refreshIntervalMinutes * 120
    readonly property string codexCachePath: FileUtils.trimFileProtocol(`${Directories.state}/user/codex-usage.json`)
    readonly property string claudeCachePath: FileUtils.trimFileProtocol(`${Directories.state}/user/claude-usage.json`)

    property var codex: null
    property var claude: null
    readonly property bool syncing: codexSyncProcess.running || claudeSyncProcess.running
    property string lastError: ""
    property double nowSeconds: Date.now() / 1000

    function loadProvider(fileView, providerName) {
        const contents = fileView.text().trim();
        if (contents.length === 0)
            return;
        try {
            const parsed = JSON.parse(contents);
            if (providerName === "codex")
                root.codex = parsed;
            else
                root.claude = parsed;
        } catch (error) {
            console.warn(`[AiUsage] Could not parse ${providerName} usage cache: ${error.message}`);
        }
    }

    function sync() {
        claudeCache.reload();
        root.lastError = "";
        if (!codexSyncProcess.running)
            codexSyncProcess.running = true;
        if (!claudeSyncProcess.running)
            claudeSyncProcess.running = true;
    }

    function togglePaused() {
        Config.options.bar.aiUsage.paused = !root.paused;
    }

    function isStale(provider) {
        if (!provider || !provider.capturedAt)
            return true;
        if (provider.fiveHour?.resetsAt && root.nowSeconds >= provider.fiveHour.resetsAt)
            return true;
        return root.nowSeconds - provider.capturedAt > root.staleAfterSeconds;
    }

    function remainingPercent(target, window = "fiveHour") {
        if (!target)
            return null;
        let used;
        if (typeof window === "object" && window !== null) {
            used = window.usedPercent;
        } else if (target.usedPercent !== undefined) {
            used = target.usedPercent;
        } else {
            used = target[window]?.usedPercent;
        }
        if (used === undefined || used === null)
            return null;
        return Math.max(0, Math.min(100, Math.round(100 - used)));
    }

    function usageLevel(provider, window = "fiveHour") {
        if (!provider || root.isStale(provider))
            return "unknown";
        const remaining = root.remainingPercent(provider, window);
        if (remaining === null)
            return "unknown";
        if (remaining <= 20)
            return "critical";
        if (remaining <= 40)
            return "warning";
        return "normal";
    }

    function level(provider, window = "fiveHour") {
        return root.usageLevel(provider, window);
    }

    function remainingText(provider) {
        const remaining = root.remainingPercent(provider);
        return remaining === null ? "--" : `${remaining}%`;
    }

    // The windows a provider reported. Codex can put its weekly window in the
    // first slot, so go by each window's own duration, not the slot it is in.
    function windowsOf(provider) {
        return [provider?.fiveHour, provider?.sevenDay].filter(w => root.remainingPercent(w, w) !== null);
    }

    function isExpired(window) {
        return !!window?.resetsAt && root.nowSeconds >= window.resetsAt;
    }

    // When a used-up provider works again, in epoch seconds; 0 when it isn't used up.
    function limitedUntil(provider) {
        const spent = root.windowsOf(provider).filter(w => !root.isExpired(w) && w.resetsAt && root.remainingPercent(w, w) === 0);
        return Math.max(0, ...spent.map(w => w.resetsAt));
    }

    function clockText(seconds) {
        const date = new Date(seconds * 1000);
        const today = date.toDateString() === new Date(root.nowSeconds * 1000).toDateString();
        return Qt.formatDateTime(date, today ? "HH:mm" : "ddd HH:mm");
    }

    function durationText(seconds) {
        const minutes = Math.max(1, Math.floor(seconds / 60));
        if (minutes < 60)
            return `${minutes} min`;
        const hours = Math.floor(minutes / 60);
        if (hours < 24)
            return minutes % 60 ? `${hours}h ${minutes % 60}m` : `${hours}h`;
        return `${Math.floor(hours / 24)}d`;
    }

    function resetCountdown(window, seconds) {
        const minutes = Math.ceil(seconds / 60);
        if (window.windowDurationMins === 300)
            return `${Math.floor(minutes / 60)}h ${minutes % 60}m`;
        if (window.windowDurationMins === 10080)
            return seconds >= 86400 ? `${Math.floor(seconds / 86400)}d` : `${Math.ceil(seconds / 3600)}h`;
        return root.durationText(seconds);
    }

    function windowLabel(window) {
        const minutes = window.windowDurationMins ?? 0;
        return minutes === 10080 ? "Weekly" : minutes === 1440 ? "Daily" : minutes > 0 ? `${Math.round(minutes / 60)}-hour` : "Limit";
    }

    /**
     * One limit window, ready to show.
     * pace: the share of the window still ahead (0-1), where an even spend would
     * leave the bar; -1 when there is none. The warning uses the average rate
     * so far, once enough of the window has passed for that to mean something.
     */
    function describeWindow(provider, window) {
        const remaining = root.remainingPercent(window, window);
        const used = 100 - remaining;
        const duration = (window.windowDurationMins ?? 0) * 60;
        const expired = root.isExpired(window);
        const running = !!window.resetsAt && !expired;
        const result = {
            label: root.windowLabel(window),
            remaining,
            pace: -1,
            when: "Starts with your next message",
            runsOut: false,
            low: !expired && remaining <= 20
        };
        if (expired) {
            result.when = `Reset ${root.clockText(window.resetsAt)}`;
            result.outlook = "Updates on next sync";
        } else if (running) {
            const ahead = window.resetsAt - root.nowSeconds;
            result.when = `Resets in ${root.resetCountdown(window, ahead)}`;
            if (remaining > 0 && used > 0 && duration > 0) {
                result.pace = Math.max(0, Math.min(1, ahead / duration));
                const measuredAt = Math.min(provider.capturedAt, root.nowSeconds);
                const elapsed = measuredAt - (window.resetsAt - duration);
                if (elapsed >= duration * 0.05)
                    result.runsOut = used * duration / elapsed >= 100;
            }
        } else if (used > 0) {
            result.when = "Reset time unknown";
        }
        return result;
    }

    // One word for a provider: none | stale | limit | low | fast | ok
    function health(provider) {
        const windows = root.windowsOf(provider);
        if (windows.length === 0)
            return "none";
        if (root.limitedUntil(provider))
            return "limit";
        if (root.isStale(provider))
            return "stale";
        const described = windows.map(w => root.describeWindow(provider, w));
        return described.some(w => w.low) ? "low" : described.some(w => w.runsOut) ? "fast" : "ok";
    }

    // The bar's figure: the tightest window, or when a used-up provider is back.
    function barText(provider) {
        const until = root.limitedUntil(provider);
        if (until)
            return root.clockText(until);
        return `${Math.min(...root.windowsOf(provider).map(w => root.remainingPercent(w, w)))}%`;
    }

    function ageText(provider) {
        if (!provider?.capturedAt)
            return "Never";
        const seconds = Math.max(0, Math.floor(root.nowSeconds - provider.capturedAt));
        if (seconds < 60)
            return "Just now";
        const minutes = Math.floor(seconds / 60);
        if (minutes < 60)
            return `${minutes} min ago`;
        const hours = Math.floor(minutes / 60);
        return `${hours} hr ago`;
    }

    onPausedChanged: {
        if (!root.paused && root.enabled)
            root.sync();
    }

    Component.onCompleted: {
        codexCache.reload();
        claudeCache.reload();
        if (root.enabled && !root.paused)
            initialSync.start();
    }

    Timer {
        id: initialSync
        interval: 500
        onTriggered: root.sync()
    }

    Timer {
        interval: root.refreshIntervalMinutes * 60000
        running: root.enabled && !root.paused
        repeat: true
        onTriggered: root.sync()
    }

    Timer {
        interval: 30000
        running: root.enabled
        repeat: true
        onTriggered: root.nowSeconds = Date.now() / 1000
    }

    FileView {
        id: codexCache
        path: root.codexCachePath
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.loadProvider(codexCache, "codex")
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound)
                setText("{}");
        }
    }

    FileView {
        id: claudeCache
        path: root.claudeCachePath
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.loadProvider(claudeCache, "claude")
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound)
                setText("{}");
        }
    }

    Process {
        id: codexSyncProcess
        command: [FileUtils.trimFileProtocol(`${Directories.scriptPath}/ai/codex-usage.sh`)]

        stderr: StdioCollector {
            id: codexErrorCollector
        }

        onExited: exitCode => {
            root.nowSeconds = Date.now() / 1000;
            codexCache.reload();
            if (exitCode !== 0) {
                root.lastError = codexErrorCollector.text.trim() || "Codex sync failed";
                console.warn(`[AiUsage] ${root.lastError}`);
            }
        }
    }

    Process {
        id: claudeSyncProcess
        command: [FileUtils.trimFileProtocol(`${Directories.scriptPath}/ai/claude-usage.sh`)]

        stderr: StdioCollector {
            id: claudeErrorCollector
        }

        onExited: exitCode => {
            root.nowSeconds = Date.now() / 1000;
            claudeCache.reload();
            if (exitCode !== 0) {
                root.lastError = claudeErrorCollector.text.trim() || "Claude sync failed";
                console.warn(`[AiUsage] ${root.lastError}`);
            }
        }
    }

    IpcHandler {
        target: "aiUsage"

        function sync(): void {
            root.sync();
        }

        function togglePause(): void {
            root.togglePaused();
        }

        function status(): string {
            return JSON.stringify({
                paused: root.paused,
                syncing: root.syncing,
                refreshIntervalMinutes: root.refreshIntervalMinutes,
                claudeRemainingPercent: root.remainingPercent(root.claude),
                claudeStale: root.isStale(root.claude),
                codexRemainingPercent: root.remainingPercent(root.codex),
                codexStale: root.isStale(root.codex),
                lastError: root.lastError
            });
        }
    }
}
