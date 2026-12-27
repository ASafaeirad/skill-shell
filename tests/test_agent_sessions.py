import json
import os
import subprocess
import sys
import tempfile
import unittest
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
        self.assertEqual(self.call("focus", "x1").returncode, 0)
        self.assertIn('hl.dsp.focus({window = "address:0xabc"})', (self.root / "hyprctl.log").read_text())

    def test_changes(self):
        repo = self.root / "repo"
        repo.mkdir()
        self.assertFalse(json.loads(self.call("changes", str(repo)).stdout)["repo"])
        git = ["git", "-C", str(repo), "-c", "user.name=t", "-c", "user.email=t@t", "-c", "commit.gpgsign=false"]
        subprocess.run([*git, "init", "-q"], check=True)
        (repo / "a").write_text("1\n2\n")
        subprocess.run([*git, "add", "a"], check=True)
        subprocess.run([*git, "commit", "-qm", "a"], check=True)
        (repo / "a").write_text("1\n3\n4\n")
        (repo / "b").write_text("new\n")
        self.assertEqual(
            json.loads(self.call("changes", str(repo)).stdout),
            {"repo": True, "files": 2, "added": 2, "removed": 1},
        )


if __name__ == "__main__":
    unittest.main()
