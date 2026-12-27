pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions

/**
 * Coding agent sessions on this machine, most urgent first. Every row carries a
 * `kind`: ask (needs an answer), work, limit (stopped by a usage limit), failed,
 * done, or idle.
 */
Singleton {
    id: root

    property bool active: false
    // Set in one go, so a session that moves between the two lists below never drops out
    property var everySession: []
    // Sessions that are busy, waiting, or stopped with a result not looked at yet
    readonly property var sessions: root.everySession.filter(s => !s.earlier)
    // Stopped sessions already looked at, newest first, up to a day old
    readonly property var earlier: root.everySession.filter(s => s.earlier)
    property string error: ""
    property double sampledAt: 0
    // Uncommitted work by folder: { repo, files, added, removed }
    property var changes: ({})
    // Sessions ended from here, by name. agentctl keeps listing them for a while.
    property var ended: ({})
    readonly property int waiting: root.count("ask")
    readonly property var kindOrder: ["ask", "work", "limit", "failed", "done", "idle"]
    readonly property string helper: FileUtils.trimFileProtocol(`${Directories.scriptPath}/agents/sessions.py`)
    readonly property string sampleError: "Unable to read agent sessions. Run agentctl doctor."
    signal showSession(string name)

    function count(kind): int {
        return root.sessions.filter(s => s.kind === kind).length;
    }

    function refresh(): void {
        if (!sample.running)
            sample.running = true;
        else
            sample.again = true;
    }

    function run(argv): void {
        if (action.running)
            return;
        root.error = "";
        action.ending = null;
        action.command = argv;
        action.running = true;
    }

    function focusSession(session): void {
        root.run(["python3", root.helper, "focus", session.name]);
    }

    function endSession(session): void {
        if (action.running)
            return;
        root.run(["python3", root.helper, "end", session.name]);
        action.ending = session;
    }

    function loadChanges(cwd): void {
        if (!cwd || changesProcess.running)
            return;
        changesProcess.cwd = cwd;
        changesProcess.running = true;
    }

    function limitedUntil(session): double {
        const provider = session.provider === "Claude" ? AiUsage.claude : session.provider === "Codex" ? AiUsage.codex : null;
        return AiUsage.limitedUntil(provider);
    }

    function kindOf(session): string {
        if (session.requests.length || session.state === "Attention")
            return "ask";
        switch (session.state) {
        case "Finished":
            return "done";
        case "Failed":
            return root.limitedUntil(session) ? "limit" : "failed";
        case "Ready":
        case "Interrupted":
        case "Ended":
            return "idle";
        default:
            return root.limitedUntil(session) ? "limit" : "work";
        }
    }

    function statusText(session): string {
        switch (session.kind) {
        case "ask":
            return "Needs you";
        case "limit":
            return "Paused by limit";
        case "work":
            return session.state === "Manual control" ? session.state : "Working";
        case "done":
            return session.seen ? "Finished" : "To review";
        default:
            return session.state ?? "";
        }
    }

    function timeText(session): string {
        if (session.kind === "limit")
            return `until ${AiUsage.clockText(root.limitedUntil(session))}`;
        const since = session.kind === "work" ? (session.submitted || session.updated) : session.updated;
        if (!since)
            return "";
        const elapsed = AiUsage.durationText(root.sampledAt / 1000 - since);
        return session.kind === "ask" || session.kind === "work" ? `for ${elapsed}` : `${elapsed} ago`;
    }

    // "1 needs you · 2 working"
    function summary(): string {
        const words = {ask: "needs you", work: "working", limit: "paused", failed: "failed", done: "to review", idle: "idle"};
        const parts = root.kindOrder.map(kind => {
            const n = root.count(kind);
            return n ? `${n} ${kind === "ask" && n > 1 ? "need you" : words[kind]}` : "";
        }).filter(Boolean);
        return parts.length ? parts.join(" · ") : root.earlier.length ? "All caught up" : "Nothing running";
    }

    // Work T3 Code recorded over the last 24 hours. Terminal sessions keep no such record.
    function recap(): string {
        let turns = 0, worked = 0;
        for (const row of root.everySession) {
            turns += row.turns ?? 0;
            worked += row.worked ?? 0;
        }
        return turns ? `${turns} T3 Code ${turns === 1 ? "turn" : "turns"}, ${AiUsage.durationText(worked)} of work in 24 hours` : "";
    }

    function titleOf(session): string {
        return session.title || session.project || session.name || "";
    }

    function whereOf(session): string {
        const branch = ["main", "master"].includes(session.branch) ? "" : session.branch;
        return [session.title ? session.project : "", branch, session.provider].filter(Boolean).join(" · ");
    }

    function update(data): void {
        const now = Date.now();
        const rows = JSON.parse(data).filter(row => (row.state !== "Ended" || row.box) && root.ended[row.name] !== (row.updated ?? 0));
        for (const row of rows) {
            const previous = root.everySession.find(s => s.name === row.name && s.scope === row.scope);
            if (previous?.cpuUsec !== undefined && row.cpuUsec >= previous.cpuUsec && now > sampledAt)
                row.cpu = Math.round((row.cpuUsec - previous.cpuUsec) / (10 * (now - sampledAt)));
            row.kind = root.kindOf(row);
            row.earlier = row.seen === true && ["done", "failed", "idle"].includes(row.kind);
        }
        rows.sort((a, b) => root.kindOrder.indexOf(a.kind) - root.kindOrder.indexOf(b.kind) || (b.updated ?? 0) - (a.updated ?? 0));
        root.sampledAt = now;
        root.everySession = rows.filter(row => !row.earlier).concat(rows.filter(row => row.earlier).sort((a, b) => b.updated - a.updated));
        if (root.error === root.sampleError)
            root.error = "";
    }

    Timer {
        running: true
        repeat: true
        triggeredOnStart: true
        interval: root.active ? 2000 : 30000
        onTriggered: root.refresh()
    }

    Process {
        id: sample
        property bool again: false
        command: ["python3", root.helper, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.update(text);
                } catch (e) {
                    root.error = root.sampleError;
                }
            }
        }
        onExited: {
            if (again) {
                again = false;
                Qt.callLater(root.refresh);
            }
        }
    }

    Process {
        id: action
        property var ending: null
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim())
                    root.error = text.trim();
            }
        }
        onExited: exitCode => {
            if (exitCode === 0 && action.ending) {
                const name = action.ending.name;
                root.ended = Object.assign({}, root.ended, {[name]: action.ending.updated ?? 0});
                root.everySession = root.everySession.filter(s => s.name !== name);
            }
            action.ending = null;
            root.refresh();
        }
    }

    Process {
        id: changesProcess
        property string cwd: ""
        command: ["python3", root.helper, "changes", cwd]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.changes = Object.assign({}, root.changes, {[changesProcess.cwd]: JSON.parse(text)});
                } catch (e) {
                    console.warn(`[AgentSessions] Could not read changes: ${e.message}`);
                }
            }
        }
    }
}
