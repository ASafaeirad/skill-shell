pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Live system and process samples for the Process Explorer panel.
 *
 * Runs scripts/processExplorer/sampler.py, which streams one JSON sample per
 * `interval` ms, only while `active` is true and `paused` is false. Histories
 * hold the last `historyLength` samples, oldest first. Signals and renice go
 * through kill(1) and renice(1) as the current user; the result comes back
 * through actionFinished().
 */
Singleton {
    id: root

    // Set by the panel while it is open; sampling stops when it closes.
    property bool active: false
    property bool paused: false
    property int interval: 1000
    readonly property int historyLength: 60

    readonly property bool ready: root.sample !== null
    property var sample: null

    property list<real> cpuHistory: []
    property list<real> downHistory: []
    property list<real> upHistory: []
    // CPU history of one process, for the selected-process detail.
    property int trackedPid: -1
    property list<real> trackedHistory: []

    readonly property var processes: root.sample?.processes ?? []

    signal actionFinished(bool success, string message)

    function push(history: list<real>, value: real): list<real> {
        const next = history.slice(Math.max(0, history.length - root.historyLength + 1));
        next.push(value);
        return next;
    }

    function resetHistories(): void {
        root.cpuHistory = [];
        root.downHistory = [];
        root.upHistory = [];
        root.trackedHistory = [];
    }

    function track(pid: int): void {
        if (root.trackedPid === pid)
            return;
        root.trackedPid = pid;
        root.trackedHistory = [];
    }

    function sendSignal(pid: int, name: string, signal: string): void {
        actionProc.successMessage = `Sent SIG${signal} to ${name} (${pid})`;
        actionProc.failureMessage = `Couldn't send SIG${signal} to ${name}`;
        actionProc.command = ["kill", "-s", signal, String(pid)];
        actionProc.running = true;
    }

    function renice(pid: int, name: string, nice: int): void {
        const value = Math.max(-20, Math.min(19, nice));
        actionProc.successMessage = `Set nice ${value} on ${name} (${pid})`;
        actionProc.failureMessage = `Couldn't renice ${name}: raising priority needs root`;
        actionProc.command = ["renice", "-n", String(value), "-p", String(pid)];
        actionProc.running = true;
    }

    function formatBytes(bytes: real): string {
        const units = ["B", "KiB", "MiB", "GiB", "TiB"];
        let value = Math.max(0, bytes);
        let unit = 0;
        while (value >= 1024 && unit < units.length - 1) {
            value /= 1024;
            unit++;
        }
        return `${value.toFixed(unit === 0 ? 0 : 1)} ${units[unit]}`;
    }

    function formatRate(bytesPerSecond: real): string {
        if (bytesPerSecond >= 1024 * 1024)
            return `${(bytesPerSecond / 1024 / 1024).toFixed(1)} MB/s`;
        return `${Math.round(bytesPerSecond / 1024)} KB/s`;
    }

    function formatUptime(seconds: real): string {
        const days = Math.floor(seconds / 86400);
        const hours = Math.floor(seconds % 86400 / 3600);
        const minutes = Math.floor(seconds % 3600 / 60);
        return days > 0 ? `${days}d ${hours}h ${minutes}m` : hours > 0 ? `${hours}h ${minutes}m` : `${minutes}m`;
    }

    onActiveChanged: if (root.active) root.resetHistories()
    // A new interval restarts the sampler; the next sample primes itself.
    onIntervalChanged: {
        if (sampler.running) {
            sampler.running = false;
            Qt.callLater(() => sampler.running = root.active && !root.paused);
        }
    }

    Process {
        id: sampler

        running: root.active && !root.paused
        command: ["python3", Quickshell.shellPath("scripts/processExplorer/sampler.py"), String(root.interval)]
        stdout: SplitParser {
            onRead: line => {
                let sample;
                try {
                    sample = JSON.parse(line);
                } catch (error) {
                    console.warn("[SystemMonitor] bad sample:", error);
                    return;
                }
                root.sample = sample;
                root.cpuHistory = root.push(root.cpuHistory, sample.cpu.total);
                root.downHistory = root.push(root.downHistory, sample.net.down);
                root.upHistory = root.push(root.upHistory, sample.net.up);
                if (root.trackedPid >= 0) {
                    const tracked = sample.processes.find(process => process.pid === root.trackedPid);
                    root.trackedHistory = root.push(root.trackedHistory, tracked ? Math.min(100, tracked.cpu) : 0);
                }
            }
        }
        stderr: SplitParser {
            onRead: line => console.warn("[SystemMonitor]", line)
        }
    }

    Process {
        id: actionProc

        property string successMessage: ""
        property string failureMessage: ""

        onExited: exitCode => {
            root.actionFinished(exitCode === 0, exitCode === 0 ? actionProc.successMessage : actionProc.failureMessage);
        }
    }
}
