#!/usr/bin/env python3
"""Agent Center's view of `agentctl list`, plus the actions its rows offer.

  sessions.py list            agentctl's rows with title, surface and canEnd added,
                              plus T3 Code threads that worked in the last 24 hours
  sessions.py changes DIR     uncommitted work in DIR as {repo, files, added, removed}
  sessions.py diff DIR        show tracked and untracked changes in DIR
  sessions.py focus NAME      open the T3 Code thread or raise the terminal
  sessions.py end NAME        ask the session's own process to exit

Titles come from the thread names both CLIs publish next to their state
(Codex's session_index.jsonl, Claude's sessions/<pid>.json) and from T3 Code's
thread list, opened read-only. Transcripts and prompts are never read.
"""

import json
import os
import signal
import sqlite3
import subprocess
import sys
import time
from contextlib import closing
from datetime import datetime, timezone
from pathlib import Path
from urllib.parse import quote

HOME = Path.home()
CODEX = Path(os.environ.get("CODEX_HOME") or HOME / ".codex")
CLAUDE = Path(os.environ.get("CLAUDE_CONFIG_DIR") or HOME / ".claude")
PROC = Path("/proc")
T3_STATE = (
    Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share")
    / "t3/userdata/statev2.sqlite"
)
RECENT = 24 * 3600
T3_STATES = {
    "completed": "Finished",
    "failed": "Failed",
    "interrupted": "Interrupted",
    "cancelled": "Interrupted",
}
STOPPED = {*T3_STATES.values(), "Ended"}
T3_THREADS = """
    SELECT json_extract(p.payload_json, '$.nativeThreadRef.nativeId') AS native,
           p.driver, t.thread_id, t.title, t.payload_json AS thread, j.title AS project,
           j.workspace_root AS root
    FROM orchestration_v2_projection_provider_threads p
    JOIN orchestration_v2_projection_threads t USING (thread_id)
    LEFT JOIN projection_projects j ON j.project_id = t.project_id
    WHERE t.deleted_at IS NULL
      AND (p.updated_at >= :since OR native IN (SELECT value FROM json_each(:natives)))
"""
T3_RUNS = """
    SELECT thread_id, status, completed_at AS completed,
           json_extract(payload_json, '$.startedAt') AS started
    FROM orchestration_v2_projection_runs
    WHERE thread_id IN (SELECT value FROM json_each(:threads))
      AND started IS NOT NULL AND status != 'rolled_back'
    ORDER BY ordinal
"""


def output(*args):
    return subprocess.check_output(
        args, text=True, timeout=10, stderr=subprocess.DEVNULL
    )


def stat(pid):
    """Fields of /proc/PID/stat after the command name: [1] parent, [19] start time."""
    try:
        return (PROC / str(pid) / "stat").read_text().rsplit(")", 1)[1].split()
    except (OSError, IndexError):
        return None


def codex_titles(root=CODEX):
    titles = {}
    try:
        lines = (root / "session_index.jsonl").read_text().splitlines()
    except OSError:
        return titles
    for line in lines:
        try:
            row = json.loads(line)
            titles[row["id"]] = row["thread_name"]  # the newest name is last
        except (ValueError, KeyError, TypeError):
            continue
    return titles


def claude_sessions(root=CLAUDE):
    """Live Claude Code processes by session id. A reused pid has another start time."""
    found = {}
    for path in (root / "sessions").glob("*.json"):
        try:
            row = json.loads(path.read_text())
            fields = stat(row["pid"])
            if fields and fields[19] == str(row["procStart"]):
                found[row["sessionId"]] = row
        except (OSError, ValueError, KeyError, TypeError):
            continue
    return found


def codex_processes():
    """Interactive Codex processes by folder. App servers host many threads, so skip them."""
    found = {}
    for proc in PROC.glob("[0-9]*"):
        try:
            if (proc / "comm").read_text().strip() != "codex":
                continue
            if b"app-server" in (proc / "cmdline").read_bytes().split(b"\0"):
                continue
            found.setdefault(os.readlink(proc / "cwd"), []).append(int(proc.name))
        except OSError:
            continue
    return found


def seconds(text):
    return datetime.fromisoformat(text).timestamp() if text else 0


def t3_threads(natives, since, path=T3_STATE):
    """T3 Code's threads by native session id, or None when its state can't be read."""
    if not path.is_file():
        return None
    try:
        with closing(sqlite3.connect(f"{path.as_uri()}?mode=ro", uri=True, timeout=1)) as db:
            db.row_factory = sqlite3.Row
            stamp = datetime.fromtimestamp(since, timezone.utc).isoformat()
            found = db.execute(
                T3_THREADS, {"since": stamp, "natives": json.dumps(natives)}
            ).fetchall()
            ids = json.dumps([row["thread_id"] for row in found])
            runs = {}
            for run in db.execute(T3_RUNS, {"threads": ids}):
                runs.setdefault(run["thread_id"], []).append(run)
        return {
            row["native"]: t3_thread(row, runs.get(row["thread_id"], []), since)
            for row in found
            if row["native"]
        }
    except (sqlite3.Error, ValueError, KeyError, TypeError, AttributeError):
        return None  # T3 Code owns this schema and may change it


def t3_thread(row, runs, since):
    thread = json.loads(row["thread"])
    last = runs[-1] if runs else None
    recent = [r for r in runs if r["completed"] and seconds(r["completed"]) >= since]
    pulls = thread.get("pullRequests") or []
    return {
        "t3ThreadId": row["thread_id"],
        "title": row["title"] or "",
        "project": row["project"] or "",
        "branch": thread.get("branch") or "",
        "cwd": thread.get("worktreePath") or row["root"] or "",
        "provider": "Claude" if row["driver"].startswith("claude") else row["driver"].title(),
        "child": bool((thread.get("lineage") or {}).get("parentThreadId")),
        "pull": {"number": pulls[-1]["number"], "url": pulls[-1]["url"]} if pulls else None,
        "viewed": max(seconds(thread.get("lastVisitedAt")), seconds(thread.get("settledAt"))),
        "status": last["status"] if last else "",
        "completed": seconds(last["completed"]) if last else 0,
        "took": seconds(last["completed"]) - seconds(last["started"])
        if last and last["completed"]
        else 0,
        "turns": len(recent),
        "worked": sum(seconds(r["completed"]) - seconds(r["started"]) for r in recent),
    }


def add_t3(rows, threads, since):
    """Describe T3 rows by their thread and append the threads agentctl has dropped."""
    kept = []
    for row in rows:
        thread = threads.get(row.get("providerSession") or row["name"])
        if thread:
            row.update(
                {k: thread[k] for k in ("branch", "pull", "took", "turns", "worked", "t3ThreadId")},
                title=thread["title"] or row["title"],
                project=thread["project"] or row.get("project", ""),
            )
            if row.get("state") in STOPPED:
                row["seen"] = thread["viewed"] >= (thread["completed"] or row["updated"])
        elif (
            in_t3(row)
            and row.get("state") in STOPPED
            and not (row.get("box") or row.get("requests"))
        ):
            continue  # one of T3 Code's own short helper calls, not a thread
        kept.append(row)
    listed = {row.get("providerSession") or row["name"] for row in kept}
    for native, thread in threads.items():
        state = T3_STATES.get(thread["status"])
        if native in listed or thread["child"] or not state or thread["completed"] < since:
            continue
        kept.append(
            {
                **{k: thread[k] for k in ("title", "project", "branch", "provider")},
                **{k: thread[k] for k in ("pull", "took", "turns", "worked", "t3ThreadId")},
                "name": native,
                "providerSession": native,
                "cwd": thread["cwd"] if os.path.isdir(thread["cwd"]) else "",
                "scope": "",
                "state": state,
                "updated": thread["completed"],
                "seen": thread["viewed"] >= thread["completed"],
                "requests": [],
                "box": False,
                "pid": None,
                "surface": "t3",
                "canEnd": False,
            }
        )
    return kept


def in_t3(row):
    return "/app-t3code" in (row.get("scope") or "")


def enrich(rows, titles, claude, codex):
    for row in rows:
        native = row.get("providerSession") or row["name"]
        live = claude.get(native, {})
        pid = live.get("pid")
        if row.get("provider") == "Codex" and not in_t3(row):
            # Codex doesn't publish its pid. Only trust an unambiguous match.
            peers = [
                r
                for r in rows
                if r.get("provider") == "Codex"
                and not in_t3(r)
                and r.get("cwd") == row.get("cwd")
            ]
            pids = codex.get(row.get("cwd"), [])
            if len(peers) == len(pids) == 1:
                pid = pids[0]
        row["title"] = live.get("name") or titles.get(native) or ""
        row["pid"] = pid
        row["surface"] = "t3" if in_t3(row) else "terminal" if pid else ""
        row["canEnd"] = bool(pid)
    return rows


def sessions():
    rows = json.loads(output("agentctl", "list", "--json"))
    rows = enrich(rows, codex_titles(), claude_sessions(), codex_processes())
    since = time.time() - RECENT
    threads = t3_threads([r.get("providerSession") or r["name"] for r in rows], since)
    return rows if threads is None else add_t3(rows, threads, since)


def find(name):
    for row in sessions():
        if row["name"] == name:
            return row
    sys.exit("That session is no longer running.")


def show_diff(folder):
    root = output("git", "-C", folder, "rev-parse", "--show-toplevel").rstrip("\n")
    git = ["git", "-C", root, "--no-pager"]
    status = output(*git, "status", "--short")
    if not status:
        print(f"No uncommitted changes in {root}.")
        return

    # Before the first commit, compare the working tree with an empty tree.
    base = "HEAD"
    if subprocess.run([*git, "rev-parse", "--verify", "--quiet", "HEAD"],
                      stdout=subprocess.DEVNULL).returncode:
        base = subprocess.check_output(
            [*git, "hash-object", "-t", "tree", "--stdin"], input=b""
        ).decode().strip()

    # Keep one pager for the entire review. Git skips untracked files even
    # when they are the only changes reported by status.
    pager = subprocess.Popen(["less", "-RX"], stdin=subprocess.PIPE) if sys.stdout.isatty() else None
    try:
        if pager:
            pager.stdin.write(status.encode())
            pager.stdin.flush()

        def patch(*args):
            result = subprocess.run(
                [*git, "diff", "--no-ext-diff", "--color=always" if pager else "--no-color", *args],
                stdout=pager.stdin if pager else None,
            )
            if result.returncode == -signal.SIGPIPE:
                return False  # user quit the pager
            if result.returncode != 1 or "--no-index" not in args:
                result.check_returncode()
            return True

        if not patch(base, "--"):
            return
        paths = subprocess.check_output([*git, "ls-files", "--others", "--exclude-standard", "-z"])
        for path in paths.split(b"\0"):
            if not path:
                continue
            file = Path(root, os.fsdecode(path))
            if not (file.is_symlink() or file.is_file()):
                continue
            if not patch("--no-index", "--", os.devnull, os.fsdecode(path)):
                break
    finally:
        if pager:
            pager.stdin.close()
            pager.wait()


def changes(folder):
    def git(*args):
        return output("git", "--no-optional-locks", "-C", folder, *args)

    try:
        files = len(git("status", "--porcelain").splitlines())
    except (OSError, subprocess.SubprocessError):
        return {"repo": False, "files": 0, "added": 0, "removed": 0}
    added = removed = 0
    try:
        for line in git("diff", "--no-ext-diff", "--numstat", "HEAD").splitlines():
            plus, minus = line.split("\t")[:2]
            if plus != "-":  # binary files have no line counts
                added += int(plus)
                removed += int(minus)
    except subprocess.SubprocessError:
        pass  # no commit yet
    return {"repo": True, "files": files, "added": added, "removed": removed}


def ancestors(pid):
    chain = []
    while pid > 1:
        chain.append(pid)
        fields = stat(pid)
        if not fields:
            break
        pid = int(fields[1])
    return chain


def tmux_client(chain):
    """Show the session's pane and return the pid of the terminal displaying it."""
    try:
        panes = output(
            "tmux", "list-panes", "-a", "-F", "#{pane_pid} #{pane_id} #{session_id}"
        )
        for line in panes.splitlines():
            pane_pid, pane, session = line.split()
            if int(pane_pid) not in chain:
                continue
            output("tmux", "select-window", "-t", pane)
            output("tmux", "select-pane", "-t", pane)
            clients = output(
                "tmux", "list-clients", "-t", session, "-F", "#{client_pid}"
            ).split()
            return int(clients[0]) if clients else None
    except (OSError, subprocess.SubprocessError):
        pass
    return None


def focus(row):
    if row["surface"] == "t3":
        thread_id = row.get("t3ThreadId")
        if not thread_id:
            sys.exit("Couldn't find this session's T3 Code thread.")
        try:
            environment_id = T3_STATE.with_name("environment-id").read_text().strip()
        except OSError:
            environment_id = ""
        if not environment_id:
            sys.exit("Couldn't find the T3 Code environment ID.")
        output("xdg-open", f"t3code://threads/{quote(environment_id, safe='')}/{quote(thread_id, safe='')}")
        return

    windows = json.loads(output("hyprctl", "-j", "clients"))
    target = None
    if row["pid"]:
        chain = ancestors(row["pid"])
        client = tmux_client(chain)
        if client:
            chain = ancestors(client)
        by_pid = {w["pid"]: w for w in windows}
        target = next((by_pid[pid] for pid in chain if pid in by_pid), None)
    if not target:
        sys.exit("Couldn't find this session's window.")
    output(
        "hyprctl",
        "dispatch",
        f'hl.dsp.focus({{window = "address:{target["address"]}"}})',
    )


def end(row):
    if not row["canEnd"]:
        sys.exit("This session can only be ended from the app that runs it.")
    os.kill(row["pid"], signal.SIGTERM)


def main(argv):
    match argv:
        case ["list"]:
            print(json.dumps(sessions()))
        case ["changes", folder]:
            print(json.dumps(changes(folder)))
        case ["diff", folder]:
            show_diff(folder)
        case ["focus", name]:
            focus(find(name))
        case ["end", name]:
            end(find(name))
        case _:
            sys.exit(__doc__)


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        sys.exit(f"Agent Center: {error}")
