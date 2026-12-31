#!/usr/bin/env python3
# FB Changed (20261226): added unit tests for tool/update_github_pages.py.
# The tests cover tag parsing, release.yml reads and writes, the seed update,
# docs sync, the git commit and push steps, publish options and the CLI.
# They use only the Python standard library and temp folders.

from __future__ import annotations

import contextlib
import io
import json
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
TOOL_DIR = ROOT / "tool"
if str(TOOL_DIR) not in sys.path:
    sys.path.insert(0, str(TOOL_DIR))

import update_github_pages as pages  # noqa: E402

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


SEED_TEXT = (
    "# FB Changed (20261225): old release values. The old lines are kept, "
    "commented, for history.\n"
    '# version: "0.6.0"\n'
    '# version_label: "v0.6.0 Beta"\n'
    '# pi_image_tag: "pi-image-release-2026-12-24-0.6.0"\n'
    '# pi_image_date: "2026-12-24"\n'
    'version: "0.7.4"\n'
    'version_label: "v0.7.4 Beta"\n'
    'pi_image_tag: "pi-image-release-2026-12-25-0.7.4"\n'
    'pi_image_date: "2026-12-25"\n'
)

CURRENT_VALUES = {
    "version": "0.7.4",
    "version_label": "v0.7.4 Beta",
    "pi_image_tag": "pi-image-release-2026-12-25-0.7.4",
    "pi_image_date": "2026-12-25",
}


class _FakeResponse:
    def __init__(self, body: bytes) -> None:
        self._body = body

    def read(self) -> bytes:
        return self._body

    def __enter__(self) -> "_FakeResponse":
        return self

    def __exit__(self, exc_type, exc, tb) -> bool:
        return False


class UpdateGithubPagesTest(unittest.TestCase):
    def setUp(self) -> None:
        self.root = Path(tempfile.mkdtemp(prefix="pages_test_"))
        self.addCleanup(_remove_tree, self.root)
        self.docs = self.root / "docs"
        self.pages = self.root / "pages"
        self.seed_release = self.docs / "_data" / "release.yml"
        self.pages_release = self.pages / "_data" / "release.yml"
        self.seed_release.parent.mkdir(parents=True, exist_ok=True)
        self.pages_release.parent.mkdir(parents=True, exist_ok=True)
        self.seed_release.write_text(SEED_TEXT, encoding="utf-8")
        self.pages_release.write_text(SEED_TEXT, encoding="utf-8")

    def _write_fixture(self, path: Path) -> None:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(SEED_TEXT, encoding="utf-8")

    def _run_git(self, cwd: Path, *args: str) -> str:
        result = subprocess.run(
            ["git", *args],
            cwd=str(cwd),
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
        if result.returncode != 0:
            self.fail(
                f"git {' '.join(args)} failed: {result.stderr or result.stdout}"
            )
        return result.stdout

    def _init_repo(self, path: Path, branch: str = "github_pages") -> None:
        path.mkdir(parents=True, exist_ok=True)
        self._run_git(path, "init", "-b", branch)
        self._run_git(path, "config", "user.name", "Test User")
        self._run_git(path, "config", "user.email", "test@example.com")

    def test_stage_for(self) -> None:
        self.assertEqual(pages.stage_for(0, 0), "Alpha")
        self.assertEqual(pages.stage_for(0, 4), "Alpha")
        self.assertEqual(pages.stage_for(0, 5), "Beta")
        self.assertEqual(pages.stage_for(0, 9), "Beta")
        self.assertEqual(pages.stage_for(1, 0), "")
        self.assertEqual(pages.stage_for(2, 3), "")

    def test_parse_version_tag(self) -> None:
        self.assertEqual(
            pages.parse_version_tag("v0.4.9"), ("0.4.9", "v0.4.9 Alpha")
        )
        self.assertEqual(
            pages.parse_version_tag("v0.7.5"), ("0.7.5", "v0.7.5 Beta")
        )
        self.assertEqual(
            pages.parse_version_tag("v0.7.5-beta"), ("0.7.5", "v0.7.5 Beta")
        )
        self.assertEqual(pages.parse_version_tag("v1.0.0"), ("1.0.0", "v1.0.0"))
        for tag in ("", "0.7.5", "v0.7", "v0.7.5.1", "v0.7.5-", "vx.y.z"):
            with self.subTest(tag=tag):
                with self.assertRaises(pages.UpdateError):
                    pages.parse_version_tag(tag)

    def test_parse_pi_tag(self) -> None:
        self.assertEqual(
            pages.parse_pi_tag("pi-image-release-2026-12-25"),
            ("pi-image-release-2026-12-25", "2026-12-25"),
        )
        self.assertEqual(
            pages.parse_pi_tag("pi-image-release-2026-12-25-0.7.4"),
            ("pi-image-release-2026-12-25-0.7.4", "2026-12-25"),
        )
        for tag in (
            "",
            "2026-12-25",
            "pi-image-release-2026-1-1",
            "pi-image-release-2026-12-25-",
            "pi-image-release-2026-12-25-.x",
        ):
            with self.subTest(tag=tag):
                with self.assertRaises(pages.UpdateError):
                    pages.parse_pi_tag(tag)

    def test_read_release_values_ignores_comments_and_missing_file(self) -> None:
        self.assertEqual(
            pages.read_release_values(self.pages_release), CURRENT_VALUES
        )
        self.assertEqual(
            pages.read_release_values(self.root / "missing.yml"), {}
        )

    def test_yaml_quote(self) -> None:
        self.assertEqual(pages.yaml_quote("simple"), "simple")
        self.assertEqual(pages.yaml_quote('a"b\\c'), 'a\\"b\\\\c')

    def test_write_release_values_comments_old_lines(self) -> None:
        values = {
            "version": "0.7.5",
            "version_label": "v0.7.5 Beta",
            "pi_image_tag": "pi-image-release-2026-12-26-0.7.5",
            "pi_image_date": "2026-12-26",
        }
        pages.write_release_values(self.pages_release, values)
        text = self.pages_release.read_text(encoding="utf-8")
        self.assertEqual(pages.read_release_values(self.pages_release), values)
        for key, value in values.items():
            self.assertIn(f'{key}: "{value}"', text)
        self.assertIn('# version: "0.7.4"', text)
        self.assertIn('# version_label: "v0.7.4 Beta"', text)
        self.assertIn('# pi_image_tag: "pi-image-release-2026-12-25-0.7.4"', text)
        self.assertIn('# pi_image_date: "2026-12-25"', text)
        self.assertNotIn("# # version", text)
        self.assertIn('# version: "0.6.0"', text)
        self.assertRegex(
            text,
            r"# FB Changed \(\d{8}\): set the GitHub Pages release values "
            r"for v0\.7\.5 Beta and pi-image-release-2026-12-26-0\.7\.5\.",
        )

    def test_update_both_values_and_idempotency(self) -> None:
        with contextlib.redirect_stdout(io.StringIO()):
            changed = pages.update(
                self.pages,
                "v0.7.5",
                "pi-image-release-2026-12-26-0.7.5",
            )
        self.assertTrue(changed)
        self.assertEqual(
            pages.read_release_values(self.pages_release),
            {
                "version": "0.7.5",
                "version_label": "v0.7.5 Beta",
                "pi_image_tag": "pi-image-release-2026-12-26-0.7.5",
                "pi_image_date": "2026-12-26",
            },
        )
        text = self.pages_release.read_text(encoding="utf-8")
        self.assertIn('# version: "0.7.4"', text)
        self.assertIn('# version_label: "v0.7.4 Beta"', text)
        self.assertIn('# pi_image_tag: "pi-image-release-2026-12-25-0.7.4"', text)
        self.assertIn('# pi_image_date: "2026-12-25"', text)

        with contextlib.redirect_stdout(io.StringIO()):
            changed = pages.update(
                self.pages,
                "v0.7.5",
                "pi-image-release-2026-12-26-0.7.5",
            )
        self.assertFalse(changed)
        self.assertEqual(self.pages_release.read_text(encoding="utf-8"), text)

    def test_update_tag_only_keeps_pi_values(self) -> None:
        with contextlib.redirect_stdout(io.StringIO()):
            changed = pages.update(self.pages, "v0.7.5", "")
        self.assertTrue(changed)
        values = pages.read_release_values(self.pages_release)
        self.assertEqual(values["version"], "0.7.5")
        self.assertEqual(values["version_label"], "v0.7.5 Beta")
        self.assertEqual(
            values["pi_image_tag"], CURRENT_VALUES["pi_image_tag"]
        )
        self.assertEqual(
            values["pi_image_date"], CURRENT_VALUES["pi_image_date"]
        )

    def test_update_pi_only_keeps_app_values(self) -> None:
        with contextlib.redirect_stdout(io.StringIO()):
            changed = pages.update(
                self.pages, "", "pi-image-release-2026-12-26-0.7.5"
            )
        self.assertTrue(changed)
        values = pages.read_release_values(self.pages_release)
        self.assertEqual(values["version"], CURRENT_VALUES["version"])
        self.assertEqual(
            values["version_label"], CURRENT_VALUES["version_label"]
        )
        self.assertEqual(
            values["pi_image_tag"], "pi-image-release-2026-12-26-0.7.5"
        )
        self.assertEqual(values["pi_image_date"], "2026-12-26")

    def test_update_creates_missing_pages_file_with_both_values(self) -> None:
        self.pages_release.unlink()
        with contextlib.redirect_stdout(io.StringIO()):
            changed = pages.update(
                self.pages, "v0.7.5", "pi-image-release-2026-12-26-0.7.5"
            )
        self.assertTrue(changed)
        self.assertEqual(
            pages.read_release_values(self.pages_release)["version"], "0.7.5"
        )
        self.assertIn(
            "FB Changed (", self.pages_release.read_text(encoding="utf-8")
        )

    def test_update_errors(self) -> None:
        with self.assertRaises(pages.UpdateError):
            pages.update(self.root / "missing", "v0.7.5", "")
        empty = self.root / "empty"
        empty.mkdir()
        with self.assertRaises(pages.UpdateError):
            pages.update(empty, "v0.7.5", "")
        with self.assertRaises(pages.UpdateError):
            pages.update(self.pages, "bad", "")
        with self.assertRaises(pages.UpdateError):
            pages.update(self.pages, "", "bad")
        self.pages_release.write_text("", encoding="utf-8")
        with self.assertRaises(pages.UpdateError) as caught:
            pages.update(self.pages, "", "")
        self.assertIn("Missing release values", str(caught.exception))
        self.assertEqual(self.pages_release.read_text(encoding="utf-8"), "")

    def test_update_seed_pi_release_changes_only_pi_lines(self) -> None:
        new_tag = "pi-image-release-2026-12-26-0.7.5"
        with contextlib.redirect_stdout(io.StringIO()):
            changed = pages.update_seed_pi_release(self.seed_release, new_tag)
        self.assertTrue(changed)
        values = pages.read_release_values(self.seed_release)
        self.assertEqual(values["version"], CURRENT_VALUES["version"])
        self.assertEqual(
            values["version_label"], CURRENT_VALUES["version_label"]
        )
        self.assertEqual(values["pi_image_tag"], new_tag)
        self.assertEqual(values["pi_image_date"], "2026-12-26")
        text = self.seed_release.read_text(encoding="utf-8")
        self.assertIn(
            f'# pi_image_tag: "{CURRENT_VALUES["pi_image_tag"]}"', text
        )
        self.assertIn(
            f'# pi_image_date: "{CURRENT_VALUES["pi_image_date"]}"', text
        )
        self.assertEqual(text.count("# pi_image_tag:"), 2)
        self.assertEqual(text.count("# pi_image_date:"), 2)
        self.assertRegex(
            text,
            r"# FB Changed \(\d{8}\): the seed Pi image values point at the new "
            r"image release, pi-image-release-2026-12-26-0\.7\.5\.",
        )
        self.assertIn('version: "0.7.4"', text)
        self.assertIn('version_label: "v0.7.4 Beta"', text)
        self.assertEqual(
            pages.read_release_values(self.pages_release), CURRENT_VALUES
        )

        with contextlib.redirect_stdout(io.StringIO()):
            changed = pages.update_seed_pi_release(self.seed_release, new_tag)
        self.assertFalse(changed)
        self.assertEqual(self.seed_release.read_text(encoding="utf-8"), text)

    def test_update_seed_pi_release_errors(self) -> None:
        with self.assertRaises(pages.UpdateError):
            pages.update_seed_pi_release(self.seed_release, "  ")
        with self.assertRaises(pages.UpdateError):
            pages.update_seed_pi_release(
                self.root / "missing.yml",
                "pi-image-release-2026-12-26-0.7.5",
            )
        with self.assertRaises(pages.UpdateError):
            pages.update_seed_pi_release(self.seed_release, "bad-tag")
        missing = self.root / "missing-value.yml"
        missing.write_text(
            'version: "0.7.4"\nversion_label: "v0.7.4 Beta"\n'
            'pi_image_tag: "pi-image-release-2026-12-25-0.7.4"\n',
            encoding="utf-8",
        )
        with self.assertRaises(pages.UpdateError) as caught:
            pages.update_seed_pi_release(
                missing, "pi-image-release-2026-12-26-0.7.5"
            )
        self.assertIn("missing active release values", str(caught.exception))
        duplicate = self.root / "duplicate.yml"
        duplicate.write_text(
            SEED_TEXT + 'pi_image_tag: "pi-image-release-2026-12-26-0.7.5"\n',
            encoding="utf-8",
        )
        before = duplicate.read_text(encoding="utf-8")
        with self.assertRaises(pages.UpdateError) as caught:
            pages.update_seed_pi_release(
                duplicate, "pi-image-release-2026-12-26-0.7.5"
            )
        self.assertIn("expected one active pi_image_tag", str(caught.exception))
        self.assertEqual(duplicate.read_text(encoding="utf-8"), before)

    # FB Changed (20261230): added this check. A docs table that follows an
    # HTML comment directly must stop the sync before it copies any file.
    def test_sync_docs_rejects_comment_directly_before_table(self) -> None:
        (self.docs / "Install.md").write_text(
            "<!-- old table note -->\n| a | b |\n| --- | --- |\n",
            encoding="utf-8",
        )
        (self.pages / "Install.md").write_text("old install\n", encoding="utf-8")
        before = self.pages_release.read_text(encoding="utf-8")
        with self.assertRaises(pages.UpdateError) as caught:
            pages.sync_docs(self.docs, self.pages)
        self.assertIn("Install.md:1", str(caught.exception))
        self.assertEqual(
            (self.pages / "Install.md").read_text(encoding="utf-8"),
            "old install\n",
        )
        self.assertEqual(self.pages_release.read_text(encoding="utf-8"), before)

        good = "<!-- ok note -->\n\n| a | b |\n| --- | --- |\n"
        (self.docs / "Install.md").write_text(good, encoding="utf-8")
        with contextlib.redirect_stdout(io.StringIO()):
            pages.sync_docs(self.docs, self.pages)
        self.assertEqual(
            (self.pages / "Install.md").read_text(encoding="utf-8"), good
        )

    # FB Changed (20261230): added this check. The shared validator accepts
    # inline code that shows a comment and rejects a nested broken docs file.
    def test_validate_docs_markdown_shared_rules(self) -> None:
        (self.docs / "nested").mkdir()
        (self.docs / "nested" / "Foo.md").write_text(
            "Use `<!-- note` in prose.\n-->\n| a | b |\n", encoding="utf-8"
        )
        pages.validate_docs_markdown(self.docs)
        (self.docs / "nested" / "Foo.md").write_text(
            "<!-- note -->\n| a | b |\n", encoding="utf-8"
        )
        with self.assertRaises(pages.UpdateError) as caught:
            pages.validate_docs_markdown(self.docs)
        self.assertIn("nested/Foo.md:1", str(caught.exception))

    def test_sync_docs_copies_files_and_keeps_live_data_and_git(self) -> None:
        (self.docs / "index.md").write_text("new index\n", encoding="utf-8")
        (self.docs / "install.md").write_text("new install\n", encoding="utf-8")
        (self.docs / ".git").mkdir()
        (self.docs / ".git" / "HEAD").write_text("docs git\n", encoding="utf-8")
        (self.pages / "index.md").write_text("old index\n", encoding="utf-8")
        (self.pages / "old.md").write_text("stale\n", encoding="utf-8")
        (self.pages / "nested").mkdir()
        (self.pages / "nested" / "deep.txt").write_text(
            "stale\n", encoding="utf-8"
        )
        (self.pages / ".git").mkdir()
        (self.pages / ".git" / "HEAD").write_text(
            "pages git\n", encoding="utf-8"
        )
        live = (
            'version: "0.9.0"\nversion_label: "v0.9.0 Beta"\n'
            'pi_image_tag: "pi-image-release-2026-12-26-0.9.0"\n'
            'pi_image_date: "2026-12-26"\n'
        )
        self.pages_release.write_text(live, encoding="utf-8")

        with contextlib.redirect_stdout(io.StringIO()):
            pages.sync_docs(self.docs, self.pages)

        self.assertEqual(
            (self.pages / "index.md").read_text(encoding="utf-8"),
            "new index\n",
        )
        self.assertEqual(
            (self.pages / "install.md").read_text(encoding="utf-8"),
            "new install\n",
        )
        self.assertFalse((self.pages / "old.md").exists())
        self.assertFalse((self.pages / "nested").exists())
        self.assertEqual(
            (self.pages / ".git" / "HEAD").read_text(encoding="utf-8"),
            "pages git\n",
        )
        self.assertEqual(self.pages_release.read_text(encoding="utf-8"), live)
        self.assertFalse((self.pages / ".git" / "config").exists())

    def test_sync_docs_seeds_missing_release_file(self) -> None:
        self.pages_release.unlink()
        (self.docs / "index.md").write_text("index\n", encoding="utf-8")
        with contextlib.redirect_stdout(io.StringIO()):
            pages.sync_docs(self.docs, self.pages)
        self.assertTrue(self.pages_release.is_file())
        self.assertEqual(
            self.pages_release.read_text(encoding="utf-8"),
            self.seed_release.read_text(encoding="utf-8"),
        )
        self.assertTrue((self.pages / "index.md").is_file())

    def test_sync_docs_missing_or_unsafe_folders(self) -> None:
        with self.assertRaises(pages.UpdateError):
            pages.sync_docs(self.root / "missing", self.pages)
        with self.assertRaises(pages.UpdateError):
            pages.sync_docs(self.docs, self.root / "missing")
        with self.assertRaises(pages.UpdateError):
            pages.sync_docs(self.docs, self.docs)
        nested_pages = self.docs / "nested" / "pages"
        nested_pages.mkdir(parents=True)
        with self.assertRaises(pages.UpdateError):
            pages.sync_docs(self.docs, nested_pages)
        self.pages_release.unlink()
        self.seed_release.unlink()
        with self.assertRaises(pages.UpdateError) as caught:
            pages.sync_docs(self.docs, self.pages)
        self.assertIn("seed is missing", str(caught.exception))

    def test_read_pubspec_tag(self) -> None:
        pubspec = self.root / "pubspec.yaml"
        pubspec.write_text(
            "# old version line\n# version: 0.6.0+1\nname: tempest_dashboard\n"
            "version: 0.7.4+25\n",
            encoding="utf-8",
        )
        self.assertEqual(pages.read_pubspec_tag(pubspec), "v0.7.4")
        pubspec.write_text("version: 1.2.3\n", encoding="utf-8")
        self.assertEqual(pages.read_pubspec_tag(pubspec), "v1.2.3")
        pubspec.write_text("version: bad\n", encoding="utf-8")
        with self.assertRaises(pages.UpdateError):
            pages.read_pubspec_tag(pubspec)
        with self.assertRaises(pages.UpdateError):
            pages.read_pubspec_tag(self.root / "missing.yaml")

    def test_latest_pi_image_tag_uses_api_and_token(self) -> None:
        payload = [
            {"tag_name": "v0.7.5"},
            {"tag_name": "pi-image-release-2026-12-26-0.7.5"},
            {"tag_name": "pi-image-release-2026-12-25-0.7.4"},
        ]
        env = {
            "GITHUB_REPOSITORY": "blainejt/TempestDashboard",
            "GH_TOKEN": "secret",
        }
        with mock.patch.dict(os.environ, env, clear=True), mock.patch.object(
            pages.urllib.request,
            "urlopen",
            return_value=_FakeResponse(json.dumps(payload).encode("utf-8")),
        ) as urlopen:
            tag = pages.latest_pi_image_tag()
        self.assertEqual(tag, "pi-image-release-2026-12-26-0.7.5")
        request = urlopen.call_args[0][0]
        self.assertEqual(
            request.full_url,
            "https://api.github.com/repos/blainejt/TempestDashboard/"
            "releases?per_page=100",
        )
        self.assertEqual(request.get_header("Authorization"), "Bearer secret")
        self.assertEqual(
            request.get_header("Accept"), "application/vnd.github+json"
        )
        self.assertEqual(urlopen.call_args[1].get("timeout"), 30)

    def test_latest_pi_image_tag_no_release_and_errors(self) -> None:
        env = {"GITHUB_REPOSITORY": "blainejt/TempestDashboard"}
        with mock.patch.dict(os.environ, env, clear=True), mock.patch.object(
            pages.urllib.request,
            "urlopen",
            return_value=_FakeResponse(
                json.dumps([{"tag_name": "v0.7.5"}]).encode("utf-8")
            ),
        ), contextlib.redirect_stdout(io.StringIO()) as out:
            self.assertEqual(pages.latest_pi_image_tag(), "")
        self.assertIn("No Raspberry Pi image release", out.getvalue())

        with mock.patch.dict(
            os.environ, {"GITHUB_REPOSITORY": "bad"}, clear=True
        ), mock.patch.object(
            pages.urllib.request, "urlopen"
        ) as urlopen:
            with self.assertRaises(pages.UpdateError):
                pages.latest_pi_image_tag()
        urlopen.assert_not_called()

        with mock.patch.dict(os.environ, env, clear=True), mock.patch.object(
            pages.urllib.request,
            "urlopen",
            side_effect=pages.urllib.error.URLError("offline"),
        ):
            with self.assertRaises(pages.UpdateError):
                pages.latest_pi_image_tag()

        with mock.patch.dict(os.environ, env, clear=True), mock.patch.object(
            pages.urllib.request,
            "urlopen",
            return_value=_FakeResponse(
                json.dumps({"message": "bad"}).encode("utf-8")
            ),
        ):
            with self.assertRaises(pages.UpdateError) as caught:
                pages.latest_pi_image_tag()
        self.assertIn("not a list", str(caught.exception))

    @unittest.skipUnless(HAS_GIT, "git is required for the commit tests")
    def test_commit_and_push_skip_push(self) -> None:
        repo = self.root / "repo"
        self._init_repo(repo)
        self._write_fixture(repo / "_data" / "release.yml")
        self._run_git(repo, "add", "-A")
        self._run_git(repo, "commit", "-m", "Initial pages")

        (repo / "_data" / "release.yml").write_text(
            SEED_TEXT.replace("0.7.4", "0.7.5"), encoding="utf-8"
        )
        with contextlib.redirect_stdout(io.StringIO()):
            changed = pages.commit_and_push(
                repo, "Publish pages", "github_pages", True
            )
        self.assertTrue(changed)
        self.assertEqual(
            self._run_git(repo, "log", "-1", "--pretty=%s").strip(),
            "Publish pages",
        )
        self.assertEqual(
            self._run_git(repo, "status", "--porcelain").strip(), ""
        )

        with contextlib.redirect_stdout(io.StringIO()):
            changed = pages.commit_and_push(
                repo, "Again", "github_pages", True
            )
        self.assertFalse(changed)
        self.assertEqual(
            self._run_git(repo, "log", "-1", "--pretty=%s").strip(),
            "Publish pages",
        )

    @unittest.skipUnless(HAS_GIT, "git is required for the commit tests")
    def test_commit_and_push_to_remote_rebases_remote_work(self) -> None:
        remote = self.root / "remote.git"
        self._run_git(self.root, "init", "--bare", str(remote))
        repo = self.root / "repo"
        self._init_repo(repo)
        self._write_fixture(repo / "_data" / "release.yml")
        self._run_git(repo, "add", "-A")
        self._run_git(repo, "commit", "-m", "Initial pages")
        self._run_git(repo, "remote", "add", "origin", str(remote))
        self._run_git(repo, "push", "-u", "origin", "github_pages")

        other = self.root / "other"
        self._run_git(
            self.root, "clone", "-b", "github_pages", str(remote), str(other)
        )
        self._run_git(other, "config", "user.name", "Other User")
        self._run_git(other, "config", "user.email", "other@example.com")
        (other / "remote.md").write_text("remote work\n", encoding="utf-8")
        self._run_git(other, "add", "-A")
        self._run_git(other, "commit", "-m", "Remote commit")
        self._run_git(other, "push", "origin", "github_pages")

        (repo / "index.md").write_text("changed\n", encoding="utf-8")
        with contextlib.redirect_stdout(io.StringIO()):
            changed = pages.commit_and_push(
                repo, "Remote update", "github_pages", False
            )
        self.assertTrue(changed)
        log = subprocess.run(
            [
                "git",
                f"--git-dir={remote}",
                "log",
                "-2",
                "--pretty=%s",
                "github_pages",
            ],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
        self.assertEqual(log.returncode, 0, log.stderr)
        messages = log.stdout.splitlines()
        self.assertIn("Remote update", messages)
        self.assertIn("Remote commit", messages)

    @unittest.skipUnless(HAS_GIT, "git is required for the commit tests")
    def test_commit_and_push_errors(self) -> None:
        with self.assertRaises(pages.UpdateError):
            pages.commit_and_push(
                self.root / "missing", "msg", "github_pages", True
            )
        not_git = self.root / "not_git"
        not_git.mkdir()
        with self.assertRaises(pages.UpdateError):
            pages.commit_and_push(not_git, "msg", "github_pages", True)

        repo = self.root / "bad_branch"
        self._init_repo(repo)
        self._write_fixture(repo / "_data" / "release.yml")
        self._run_git(repo, "add", "-A")
        self._run_git(repo, "commit", "-m", "Initial pages")
        (repo / "index.md").write_text("changed\n", encoding="utf-8")
        with self.assertRaises(pages.UpdateError) as caught:
            pages.commit_and_push(repo, "Bad branch", "bad branch", False)
        self.assertIn("not valid", str(caught.exception))

    def test_publish_uses_explicit_tag_and_pi_tag(self) -> None:
        with mock.patch.object(pages, "sync_docs") as sync, mock.patch.object(
            pages, "update"
        ) as update, mock.patch.object(pages, "commit_and_push") as commit:
            pages.publish(
                pages_dir=self.pages,
                docs_dir=self.docs,
                pubspec=self.root / "pubspec.yaml",
                tag=" v0.7.5 ",
                pi_image_tag=" pi-image-release-2026-12-26-0.7.5 ",
                use_latest_pi_tag=False,
                commit_message="",
                branch="github_pages",
                skip_push=True,
                skip_sync=False,
            )
        sync.assert_called_once_with(self.docs, self.pages)
        update.assert_called_once_with(
            self.pages, "v0.7.5", "pi-image-release-2026-12-26-0.7.5"
        )
        commit.assert_called_once_with(
            self.pages,
            "Update GitHub Pages for Tempest Dashboard 0.7.5",
            "github_pages",
            True,
        )

    def test_publish_defaults_use_pubspec_latest_pi_and_messages(self) -> None:
        pubspec = self.root / "pubspec.yaml"
        pubspec.write_text(
            "name: tempest_dashboard\nversion: 0.7.4+25\n", encoding="utf-8"
        )
        with mock.patch.object(pages, "sync_docs") as sync, mock.patch.object(
            pages, "update"
        ) as update, mock.patch.object(
            pages, "commit_and_push"
        ) as commit, mock.patch.object(
            pages,
            "latest_pi_image_tag",
            return_value="pi-image-release-2026-12-26-0.7.5",
        ) as latest:
            pages.publish(
                pages_dir=self.pages,
                docs_dir=self.docs,
                pubspec=pubspec,
                tag="",
                pi_image_tag="",
                use_latest_pi_tag=True,
                commit_message="",
                branch="github_pages",
                skip_push=True,
                skip_sync=True,
            )
            latest.assert_called_once_with()
            sync.assert_not_called()
            update.assert_called_once_with(
                self.pages, "v0.7.4", "pi-image-release-2026-12-26-0.7.5"
            )
            commit.assert_called_once_with(
                self.pages,
                "Update GitHub Pages Pi image release to "
                "pi-image-release-2026-12-26-0.7.5",
                "github_pages",
                True,
            )

            update.reset_mock()
            commit.reset_mock()
            pages.publish(
                pages_dir=self.pages,
                docs_dir=self.docs,
                pubspec=pubspec,
                tag="",
                pi_image_tag="",
                use_latest_pi_tag=False,
                commit_message="  Custom message  ",
                branch="github_pages",
                skip_push=True,
                skip_sync=True,
            )
            update.assert_called_once_with(self.pages, "v0.7.4", "")
            commit.assert_called_once_with(
                self.pages, "Custom message", "github_pages", True
            )

            update.reset_mock()
            commit.reset_mock()
            pages.publish(
                pages_dir=self.pages,
                docs_dir=self.docs,
                pubspec=pubspec,
                tag="",
                pi_image_tag="",
                use_latest_pi_tag=False,
                commit_message="",
                branch="github_pages",
                skip_push=True,
                skip_sync=True,
            )
            update.assert_called_once_with(self.pages, "v0.7.4", "")
            commit.assert_called_once_with(
                self.pages, "Sync GitHub Pages with main", "github_pages", True
            )

    def test_publish_rejects_two_pi_image_sources(self) -> None:
        with mock.patch.object(pages, "sync_docs") as sync, mock.patch.object(
            pages, "update"
        ) as update, mock.patch.object(pages, "commit_and_push") as commit:
            with self.assertRaises(pages.UpdateError):
                pages.publish(
                    pages_dir=self.pages,
                    docs_dir=self.docs,
                    pubspec=self.root / "pubspec.yaml",
                    tag="v0.7.5",
                    pi_image_tag="pi-image-release-2026-12-26-0.7.5",
                    use_latest_pi_tag=True,
                    commit_message="",
                    branch="github_pages",
                    skip_push=True,
                    skip_sync=True,
                )
        sync.assert_not_called()
        update.assert_not_called()
        commit.assert_not_called()

    @unittest.skipUnless(HAS_GIT, "git is required for the publish test")
    def test_publish_full_flow_commits_without_push(self) -> None:
        repo = self.root / "repo"
        self._init_repo(repo)
        self._write_fixture(repo / "_data" / "release.yml")
        self._run_git(repo, "add", "-A")
        self._run_git(repo, "commit", "-m", "Initial pages")
        (self.docs / "index.md").write_text(
            "new help page\n", encoding="utf-8"
        )
        pubspec = self.root / "pubspec.yaml"
        pubspec.write_text("version: 0.7.4+25\n", encoding="utf-8")
        with contextlib.redirect_stdout(io.StringIO()):
            pages.publish(
                pages_dir=repo,
                docs_dir=self.docs,
                pubspec=pubspec,
                tag="v0.7.5",
                pi_image_tag="pi-image-release-2026-12-26-0.7.5",
                use_latest_pi_tag=False,
                commit_message="",
                branch="github_pages",
                skip_push=True,
                skip_sync=False,
            )
        self.assertEqual(
            (repo / "index.md").read_text(encoding="utf-8"),
            "new help page\n",
        )
        self.assertEqual(
            pages.read_release_values(repo / "_data" / "release.yml")[
                "version"
            ],
            "0.7.5",
        )
        self.assertEqual(
            self._run_git(repo, "log", "-1", "--pretty=%s").strip(),
            "Update GitHub Pages for Tempest Dashboard 0.7.5",
        )
        self.assertEqual(
            self._run_git(repo, "status", "--porcelain").strip(), ""
        )

    def test_main_seed_mode_and_errors(self) -> None:
        new_tag = "pi-image-release-2026-12-26-0.7.5"
        with contextlib.redirect_stdout(io.StringIO()):
            code = pages.main(
                [
                    "--seed-file",
                    str(self.seed_release),
                    "--pi-image-tag",
                    new_tag,
                ]
            )
        self.assertEqual(code, 0)
        self.assertEqual(
            pages.read_release_values(self.seed_release)["pi_image_tag"],
            new_tag,
        )
        self.assertEqual(
            pages.read_release_values(self.pages_release), CURRENT_VALUES
        )

        conflicts = (
            ["--pages-dir", str(self.pages)],
            ["--tag", "v0.7.5"],
            ["--latest-pi-image-tag"],
            ["--docs-dir", str(self.docs)],
            ["--pubspec", str(self.root / "pubspec.yaml")],
            ["--commit-message", "msg"],
            ["--branch", "other"],
            ["--skip-push"],
            ["--skip-sync"],
        )
        for extra in conflicts:
            with self.subTest(extra=extra):
                with contextlib.redirect_stderr(io.StringIO()) as err:
                    code = pages.main(
                        [
                            "--seed-file",
                            str(self.seed_release),
                            "--pi-image-tag",
                            new_tag,
                            *extra,
                        ]
                    )
                self.assertEqual(code, 1)
                if "--pages-dir" in extra:
                    self.assertIn(
                        "Use --seed-file or --pages-dir, not both.",
                        err.getvalue(),
                    )
                else:
                    self.assertIn("--seed-file uses only", err.getvalue())

        with contextlib.redirect_stderr(io.StringIO()) as err:
            code = pages.main(["--seed-file", str(self.seed_release)])
        self.assertEqual(code, 1)
        self.assertIn("--pi-image-tag", err.getvalue())
        with contextlib.redirect_stderr(io.StringIO()) as err:
            code = pages.main([])
        self.assertEqual(code, 1)
        self.assertIn("Pass --pages-dir", err.getvalue())

    def test_main_publish_forwards_arguments(self) -> None:
        with mock.patch.object(pages, "publish") as publish_mock:
            code = pages.main(
                [
                    "--pages-dir",
                    str(self.pages),
                    "--repo-dir",
                    str(self.root),
                    "--tag",
                    " v0.7.5 ",
                    "--skip-push",
                ]
            )
        self.assertEqual(code, 0)
        kwargs = publish_mock.call_args[1]
        self.assertEqual(kwargs["pages_dir"], self.pages)
        self.assertEqual(kwargs["docs_dir"], self.root / "docs")
        self.assertEqual(kwargs["pubspec"], self.root / "pubspec.yaml")
        self.assertEqual(kwargs["tag"], " v0.7.5 ")
        self.assertEqual(kwargs["pi_image_tag"], "")
        self.assertFalse(kwargs["use_latest_pi_tag"])
        self.assertEqual(kwargs["commit_message"], "")
        self.assertEqual(kwargs["branch"], "github_pages")
        self.assertTrue(kwargs["skip_push"])
        self.assertFalse(kwargs["skip_sync"])


if __name__ == "__main__":
    unittest.main()
