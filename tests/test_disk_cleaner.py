import contextlib
import io
import json
import subprocess
import unittest
from unittest.mock import Mock, patch

from scripts.diskCleaner import cleaner


class DiskCleanerTest(unittest.TestCase):
    def test_preview_accounts_for_items_beyond_the_limit(self):
        items = [(str(i), "file", i) for i in range(1, cleaner.ITEM_LIMIT + 3)]
        category = cleaner.category("trash", items)
        shown = category["items"]
        self.assertEqual(len(shown), cleaner.ITEM_LIMIT)
        self.assertEqual(shown[0]["size"], len(items))
        self.assertEqual(category["more"], {"label": "2 more", "size": 3})
        self.assertEqual(sum(item["size"] for item in shown) + category["more"]["size"],
                         category["size"])

    def test_failure_is_reported_without_skipping_other_selections(self):
        succeeded, system = Mock(), Mock()
        actions = {"go-build": cleaner.clean_go, "npm": succeeded, "journal": system}
        output = io.StringIO()
        with patch.object(cleaner, "CLEANERS", actions), \
                patch.object(cleaner.subprocess, "run",
                             side_effect=subprocess.CalledProcessError(1, "go")) as run, \
                contextlib.redirect_stdout(output), contextlib.redirect_stderr(io.StringIO()), \
                self.assertRaises(SystemExit) as result:
            cleaner.clean(["go-build", "npm", "journal"], root=False)
        self.assertEqual(result.exception.code, 1)
        self.assertTrue(run.call_args.kwargs["check"])
        succeeded.assert_called_once()
        system.assert_not_called()
        self.assertEqual([json.loads(line) for line in output.getvalue().splitlines()],
                         [{"id": "go-build", "ok": False}, {"id": "npm", "ok": True}])
