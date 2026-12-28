import json
import os
import sqlite3
import subprocess
import sys
import tempfile
import unittest
from datetime import datetime, timedelta, timezone
from pathlib import Path

SCRIPT = Path(__file__).parents[1] / "scripts/agents/sessions.py"
T3 = "/sys/fs/cgroup/app-t3code.slice/x.scope"


class AgentSessionsTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        (self.root / "sessions").mkdir()
        self.agent = subprocess.Popen(["sleep", "60"])
        self.addCleanup(self.agent.wait)
        self.addCleanup(self.agent.kill)
        self.env = {
            **os.environ,
            "CODEX_HOME": str(self.root),
            "CLAUDE_CONFIG_DIR": str(self.root),
            "XDG_DATA_HOME": str(self.root),
            "PATH": f"{self.root}:{os.environ['PATH']}",
        }
        rows = [
            {"name": "c1", "providerSession": "c1", "provider": "Claude", "scope": "", "cwd": "/x"},
            {"name": "x1", "providerSession": "x1", "provider": "Codex", "scope": T3, "cwd": "/x"},
        ]
        self.stub("agentctl", json.dumps(rows))
        (self.root / "session_index.jsonl").write_text(
            '{"id":"x1","thread_name":"Old"}\nnot json\n{"id":"x1","thread_name":"New"}\n'
        )
        self.publish()

    def stub(self, name, text):
        path = self.root / name
        path.write_text(f"#!/bin/sh\necho \"$@\" >> '{self.root}/{name}.log'\ncat <<'END'\n{text}\nEND\n")
        path.chmod(0o755)

    def publish(self, start=None):
        fields = Path(f"/proc/{self.agent.pid}/stat").read_text().rsplit(")", 1)[1].split()
        (self.root / "sessions/1.json").write_text(
            json.dumps({"pid": self.agent.pid, "procStart": start or fields[19], "sessionId": "c1", "name": "Task"})
        )

    def call(self, *args):
        return subprocess.run(
            [sys.executable, SCRIPT, *args], env=self.env, text=True, capture_output=True
        )

    def rows(self):
        return {r["name"]: r for r in json.loads(self.call("list").stdout)}

    def test_titles_and_surfaces(self):
        rows = self.rows()
        self.assertEqual((rows["c1"]["title"], rows["c1"]["surface"], rows["c1"]["canEnd"]), ("Task", "terminal", True))
        self.assertEqual((rows["x1"]["title"], rows["x1"]["surface"], rows["x1"]["canEnd"]), ("New", "t3", False))

    def test_codex_process_requires_one_terminal_session_per_folder(self):
        codex = self.root / "codex"
        codex.symlink_to("/usr/bin/sleep")
        process = subprocess.Popen([codex, "60"], cwd=self.root)
        self.addCleanup(process.wait)
        self.addCleanup(process.kill)
        terminal = {"name": "one", "provider": "Codex", "cwd": str(self.root)}
        rows = [terminal, {**terminal, "name": "app", "scope": T3}]
        self.stub("agentctl", json.dumps(rows))
        found = self.rows()
        self.assertEqual(found["one"]["pid"], process.pid)
        self.assertFalse(found["app"]["canEnd"])

        self.stub("agentctl", json.dumps([*rows, {**terminal, "name": "two"}]))
        self.assertFalse(any(row["canEnd"] for row in self.rows().values()))

    def test_end_stops_only_the_session(self):
        self.assertEqual(self.call("end", "c1").returncode, 0)
        self.assertEqual(self.agent.wait(timeout=5), -15)

    def test_never_ends_a_reused_pid_or_shared_server(self):
        self.publish(start="1")
        for name in ("c1", "x1", "gone"):
            self.assertNotEqual(self.call("end", name).returncode, 0)
        self.assertIsNone(self.agent.poll())

    def test_focus_t3(self):
        self.stub("hyprctl", '[{"class":"com.t3tools.T3Code","address":"0xabc","pid":1}]')
        self.stub("xdg-open", "")
        self.t3_state(("x1", 5, 9), ("past", 60, 1))
        (self.root / "t3/userdata/environment-id").write_text("local-env\n")

        calls = [self.call("focus", name) for name in ("x1", "past")]
        self.assertEqual([call.returncode for call in calls], [0, 0])
        log = self.root / "xdg-open.log"
        self.assertTrue(log.exists(), "Focus raised the window without opening a thread link")
        self.assertEqual(log.read_text().splitlines(), [
            "t3code://threads/local-env/thread-x1",
            "t3code://threads/local-env/thread-past",
        ])
        self.assertFalse((self.root / "hyprctl.log").exists())

    def test_focus_t3_without_a_matching_thread(self):
        self.stub("hyprctl", '[{"class":"com.t3tools.T3Code","address":"0xabc","pid":1}]')
        self.stub("xdg-open", "")
        result = self.call("focus", "x1")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("find this session's T3 Code thread", result.stderr)
        self.assertFalse((self.root / "xdg-open.log").exists())

    def t3_state(self, *threads):
        """Each thread: native id, minutes since it finished, minutes since it was opened."""
        path = self.root / "t3/userdata/statev2.sqlite"
        path.parent.mkdir(parents=True)
        db = sqlite3.connect(path)
        db.executescript("""
            CREATE TABLE orchestration_v2_projection_provider_threads (thread_id, driver, updated_at, payload_json);
            CREATE TABLE orchestration_v2_projection_threads (thread_id, project_id, title, deleted_at, payload_json);
            CREATE TABLE orchestration_v2_projection_runs (thread_id, ordinal, status, completed_at, payload_json);
            CREATE TABLE projection_projects (project_id, title, workspace_root);
            INSERT INTO projection_projects VALUES ('p', 'Shell', '/');
        """)

        def ago(minutes):
            return (datetime.now(timezone.utc) - timedelta(minutes=minutes)).isoformat()

        for native, done, opened in threads:
            thread_id = f"thread-{native}"
            ref = json.dumps({"nativeThreadRef": {"nativeId": native}})
            thread = json.dumps({"branch": "fix", "lastVisitedAt": ago(opened), "settledAt": None})
            run = json.dumps({"startedAt": ago(done + 2)})
            db.execute("INSERT INTO orchestration_v2_projection_provider_threads VALUES (?,?,?,?)", (thread_id, "codex", ago(done), ref))
            db.execute("INSERT INTO orchestration_v2_projection_threads VALUES (?,?,?,?,?)", (thread_id, "p", f"T {native}", None, thread))
            db.execute("INSERT INTO orchestration_v2_projection_runs VALUES (?,?,?,?,?)", (thread_id, 1, "completed", ago(done), run))
        db.commit()
        db.close()

    def test_t3_threads(self):
        row = {"provider": "Codex", "scope": T3, "cwd": "/x", "project": "t3-hash", "requests": [], "updated": 1}
        self.stub("agentctl", json.dumps([
            {**row, "name": "alias", "providerSession": "real", "state": "Finished"},
            {**row, "name": "helper", "state": "Interrupted"},
            {**row, "name": "new", "state": "Working"},
            {**row, "name": "asks", "state": "Interrupted", "requests": [{}]},
        ]))
        self.t3_state(("real", 5, 9), ("past", 60, 1), ("old", 3000, 1))
        rows = self.rows()
        self.assertEqual(set(rows), {"alias", "new", "asks", "past"})
        real, past = rows["alias"], rows["past"]
        self.assertEqual((real["title"], real["project"], real["branch"], real["seen"]), ("T real", "Shell", "fix", False))
        self.assertEqual((past["state"], past["seen"], past["surface"], past["turns"], round(past["took"])), ("Finished", True, "t3", 1, 120))

    def test_unreadable_t3_state_changes_nothing(self):
        path = self.root / "t3/userdata/statev2.sqlite"
        path.parent.mkdir(parents=True)
        path.write_text("not a database, but long enough to be read as one" * 20)
        self.assertEqual(set(self.rows()), {"c1", "x1"})

    def test_changes(self):
        repo = self.root / "repo"
        repo.mkdir()
        self.assertFalse(json.loads(self.call("changes", str(repo)).stdout)["repo"])
        git = ["git", "-C", str(repo), "-c", "user.name=t", "-c", "user.email=t@t", "-c", "commit.gpgsign=false"]
        subprocess.run([*git, "init", "-q"], check=True)
        (repo / "a").write_text("1\n2\n")
        subprocess.run([*git, "add", "a"], check=True)
        self.assertIn("+2", self.call("diff", str(repo)).stdout)
        subprocess.run([*git, "commit", "-qm", "a"], check=True)
        self.assertIn("No uncommitted changes", self.call("diff", str(repo)).stdout)
        sub = repo / "sub folder"
        sub.mkdir()
        (sub / "-new file").write_text("untracked\n")
        self.assertIn("+untracked", self.call("diff", str(sub)).stdout)
        (sub / "-new file").unlink()
        (repo / "a").write_text("1\n3\n4\n")
        (repo / "b").write_text("new\n")
        diff = self.call("diff", str(sub))
        self.assertEqual(diff.returncode, 0, diff.stderr)
        self.assertIn("-2", diff.stdout)
        self.assertIn("+new", diff.stdout)
        self.assertEqual(
            json.loads(self.call("changes", str(repo)).stdout),
            {"repo": True, "files": 2, "added": 2, "removed": 1},
        )


if __name__ == "__main__":
    unittest.main()
