#!/usr/bin/env python3
# FB Changed (20261230): added unit tests for tool/sync_branches.py. The tests
# use a temporary bare origin and two clones. They check that both local
# branches move to the origin tip, that the original branch is restored, that
# a dirty tree or bad arguments stop the sync, and that the CLI reports errors.

from __future__ import annotations

import contextlib
import io
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TOOL_DIR = ROOT / "tool"
if str(TOOL_DIR) not in sys.path:
    sys.path.insert(0, str(TOOL_DIR))

import sync_branches  # noqa: E402

HAS_GIT = shutil.which("git") is not None


def _remove_tree(path: Path) -> None:
    """Remove a temp tree, including read-only git object files on Windows."""

    def handle_error(func, name, exc_info) -> None:
        try:
            os.chmod(name, stat.S_IWRITE)
            func(name)
        except OSError:
            pass

    if path.exists():
        shutil.rmtree(str(path), onerror=handle_error)


@unittest.skipUnless(HAS_GIT, "git is not installed")
class SyncBranchesTest(unittest.TestCase):
    def setUp(self) -> None:
        self.root = Path(tempfile.mkdtemp(prefix="sync_branches_test_"))
        self.addCleanup(_remove_tree, self.root)
        self.origin = self.root / "origin.git"
        self.seed = self.root / "seed"
        self.work = self.root / "work"
        self.other = self.root / "other"
        self._git(self.root, "init", "--bare", "-b", "main", str(self.origin))
        self._git(self.root, "init", "-b", "main", str(self.seed))
        self._configure(self.seed)
        (self.seed / "main.txt").write_text("main 1\n", encoding="utf-8")
        self._git(self.seed, "add", "main.txt")
        self._git(self.seed, "commit", "-m", "main 1")
        self._git(self.seed, "branch", "github_pages")
        self._git(self.seed, "checkout", "github_pages")
        (self.seed / "pages.txt").write_text("pages 1\n", encoding="utf-8")
        self._git(self.seed, "add", "pages.txt")
        self._git(self.seed, "commit", "-m", "pages 1")
        self._git(self.seed, "checkout", "main")
        self._git(self.seed, "remote", "add", "origin", str(self.origin))
        self._git(self.seed, "push", "-u", "origin", "main")
        self._git(self.seed, "push", "-u", "origin", "github_pages")
        self._git(self.origin, "symbolic-ref", "HEAD", "refs/heads/main")
        self._git(self.root, "clone", str(self.origin), str(self.work))
        self._configure(self.work)
        self._git(self.root, "clone", str(self.origin), str(self.other))
        self._configure(self.other)
        # FB Changed (20261230): clone only creates the default branch. Add the
        # local github_pages tracking branch in both clones.
        for clone in (self.work, self.other):
            self._git(clone, "branch", "github_pages", "origin/github_pages")

    def _configure(self, repo: Path) -> None:
        self._git(repo, "config", "user.name", "Test User")
        self._git(repo, "config", "user.email", "test@example.com")

    def _git(self, cwd: Path, *args: str) -> str:
        result = subprocess.run(
            ["git", *args],
            cwd=str(cwd),
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
        if result.returncode != 0:
            self.fail(f"git {' '.join(args)} failed: {result.stderr or result.stdout}")
        return result.stdout.strip()

    def _branch(self, repo: Path) -> str:
        return self._git(repo, "rev-parse", "--abbrev-ref", "HEAD")

    def _push_new_commits(self) -> None:
        (self.other / "main.txt").write_text("main 2\n", encoding="utf-8")
        self._git(self.other, "add", "main.txt")
        self._git(self.other, "commit", "-m", "main 2")
        self._git(self.other, "push", "origin", "main")
        self._git(self.other, "checkout", "github_pages")
        (self.other / "pages.txt").write_text("pages 2\n", encoding="utf-8")
        self._git(self.other, "add", "pages.txt")
        self._git(self.other, "commit", "-m", "pages 2")
        self._git(self.other, "push", "origin", "github_pages")

    def test_sync_branches_pulls_both_and_restores_feature_branch(self) -> None:
        self._git(self.work, "checkout", "-b", "feature")
        self._push_new_commits()
        old_main = self._git(self.work, "rev-parse", "main")
        old_pages = self._git(self.work, "rev-parse", "github_pages")
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            synced = sync_branches.sync_branches(self.work)
        self.assertEqual(["main", "github_pages"], synced)
        self.assertEqual(self._branch(self.work), "feature")
        self.assertEqual(
            self._git(self.work, "rev-parse", "main"),
            self._git(self.other, "rev-parse", "main"),
        )
        self.assertEqual(
            self._git(self.work, "rev-parse", "github_pages"),
            self._git(self.other, "rev-parse", "github_pages"),
        )
        self.assertNotEqual(self._git(self.work, "rev-parse", "main"), old_main)
        self.assertNotEqual(
            self._git(self.work, "rev-parse", "github_pages"), old_pages
        )
        text = out.getvalue()
        self.assertIn("Synced 'main' with origin/main.", text)
        self.assertIn("Synced 'github_pages' with origin/github_pages.", text)
        self.assertIn("Returned to branch 'feature'.", text)

    def test_sync_branches_refuses_dirty_tree(self) -> None:
        old_main = self._git(self.work, "rev-parse", "main")
        old_pages = self._git(self.work, "rev-parse", "github_pages")
        (self.work / "local.txt").write_text("not committed\n", encoding="utf-8")
        with self.assertRaises(sync_branches.SyncError) as caught:
            sync_branches.sync_branches(self.work)
        self.assertIn("uncommitted changes", str(caught.exception))
        self.assertEqual(self._branch(self.work), "main")
        self.assertEqual(self._git(self.work, "rev-parse", "main"), old_main)
        self.assertEqual(
            self._git(self.work, "rev-parse", "github_pages"), old_pages
        )

    def test_sync_branches_validation_and_detached_head(self) -> None:
        with self.assertRaises(sync_branches.SyncError):
            sync_branches.sync_branches(self.root / "missing")
        with self.assertRaises(sync_branches.SyncError):
            sync_branches.sync_branches(self.work, main="bad name")
        with self.assertRaises(sync_branches.SyncError):
            sync_branches.sync_branches(self.work, main="../escape")
        with self.assertRaises(sync_branches.SyncError):
            sync_branches.sync_branches(self.work, pages="main")
        with self.assertRaises(sync_branches.SyncError):
            sync_branches.sync_branches(self.work, pages="missing")
        self.assertEqual(self._branch(self.work), "main")
        self._git(self.work, "checkout", "--detach")
        with self.assertRaises(sync_branches.SyncError) as caught:
            sync_branches.sync_branches(self.work)
        self.assertIn("detached HEAD", str(caught.exception))

    def test_cli_success_and_errors(self) -> None:
        self._push_new_commits()
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = sync_branches.main(["--repo", str(self.work)])
        self.assertEqual(code, 0)
        self.assertIn("Synced: main, github_pages.", out.getvalue())
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            code = sync_branches.main(
                ["--repo", str(self.root / "missing")]
            )
        self.assertEqual(code, 1)
        self.assertIn("Error:", err.getvalue())


if __name__ == "__main__":
    unittest.main()
