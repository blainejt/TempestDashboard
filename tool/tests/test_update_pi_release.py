#!/usr/bin/env python3
# FB Changed (20261226): added unit tests for tool/update_pi_release.py.
# The tests copy the real Pi files to a temp folder, run the update, and check
# the old lines stay commented, the new values are active, and bad input fails.
# They use only the Python standard library and run from any folder.

from __future__ import annotations

import contextlib
import io
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TOOL_DIR = ROOT / "tool"
if str(TOOL_DIR) not in sys.path:
    sys.path.insert(0, str(TOOL_DIR))

import update_pi_release as release  # noqa: E402

PI_FILES = (
    release.INSTALL_SCRIPT,
    release.STAGE_RUN,
    release.STAGE_CHROOT,
    release.START_HERE,
    release.VERIFY_ROOTFS,
    release.IMAGE_README,
)
VALID_SHA = "0123456789abcdef" * 4
DATE = "20261226"


class UpdatePiReleaseTest(unittest.TestCase):
    def setUp(self) -> None:
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        for rel in PI_FILES:
            source = ROOT / rel
            target = self.root / rel
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(source, target)
        old_version, old_url, old_sha = release.read_active_version(self.root)
        self.old_version = old_version
        self.old_url = old_url
        self.old_sha = old_sha
        major, minor, patch = (int(part) for part in old_version.split("."))
        self.new_version = f"{major}.{minor}.{patch + 1}"
        self.new_url = f'TEMPEST_URL="{release.arm64_url(self.new_version)}"'

    def _read(self, rel: str) -> str:
        return (self.root / rel).read_text(encoding="utf-8")

    def _update(self) -> bool:
        with contextlib.redirect_stdout(io.StringIO()):
            return release.update(self.root, self.new_version, VALID_SHA, DATE)

    def test_update_changes_all_pi_files_and_keeps_old_lines(self) -> None:
        self.assertTrue(self._update())
        version, url, sha = release.read_active_version(self.root)
        self.assertEqual(version, self.new_version)
        self.assertEqual(url, self.new_url)
        self.assertEqual(sha, VALID_SHA)

        install = self._read(release.INSTALL_SCRIPT)
        self.assertIn(f'TEMPEST_VERSION="{self.new_version}"', install)
        self.assertIn(f'# TEMPEST_VERSION="{self.old_version}"', install)
        self.assertIn(f"# {self.old_url}", install)
        self.assertIn(f'# TEMPEST_SHA256="{self.old_sha}"', install)
        self.assertIn(f"FB Changed ({DATE})", install)

        for rel in PI_FILES:
            text = self._read(rel)
            with self.subTest(file=rel):
                self.assertIn(self.new_version, text)
                self.assertIn(self.old_version, text)
                self.assertIn(f"FB Changed ({DATE})", text)

        stage_run = self._read(release.STAGE_RUN)
        self.assertIn(f"# {self.old_url}", stage_run)
        stage_chroot = self._read(release.STAGE_CHROOT)
        self.assertIn(
            f"# Dashboard {self.old_version} and WeatherFlow PiConsole",
            stage_chroot,
        )
        self.assertIn(
            f'# echo "== 2. Tempest Dashboard {self.old_version} =="',
            stage_chroot,
        )
        self.assertIn(self.new_version, stage_chroot)
        readme = self._read(release.IMAGE_README)
        self.assertIn(f"<!-- - **Tempest Dashboard {self.old_version}**", readme)
        self.assertIn(f"- **Tempest Dashboard {self.new_version}**", readme)
        start_here = self._read(release.START_HERE)
        self.assertIn(self.new_version, start_here)
        verify = self._read(release.VERIFY_ROOTFS)
        escaped_new = self.new_version.replace(".", "\\.")
        escaped_old = self.old_version.replace(".", "\\.")
        self.assertIn(f"tempest_dashboard={escaped_new}", verify)
        self.assertIn(
            f"# grep -q '^tempest_dashboard={escaped_old}$'", verify
        )

    def test_update_is_idempotent(self) -> None:
        self.assertTrue(self._update())
        self.assertFalse(self._update())
        self.assertEqual(release.read_active_version(self.root)[0], self.new_version)
        snapshot = {rel: self._read(rel) for rel in PI_FILES}
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertFalse(
                release.update(self.root, self.new_version, VALID_SHA, DATE)
            )
        self.assertEqual(snapshot, {rel: self._read(rel) for rel in PI_FILES})

    def test_same_version_with_other_sha_fails(self) -> None:
        self.assertTrue(self._update())
        with self.assertRaises(release.UpdateError):
            release.update(self.root, self.new_version, "f" * 64, DATE)

    def test_invalid_inputs_fail_without_changes(self) -> None:
        before = {rel: self._read(rel) for rel in PI_FILES}
        with self.assertRaises(release.UpdateError):
            release.update(self.root, "0.7", VALID_SHA, DATE)
        with self.assertRaises(release.UpdateError):
            release.update(self.root, self.new_version, "not-a-sha", DATE)
        with self.assertRaises(release.UpdateError):
            release.update(self.root, self.new_version, "A" * 64, DATE)
        self.assertEqual(before, {rel: self._read(rel) for rel in PI_FILES})

    def test_missing_folder_raises_clear_error(self) -> None:
        with self.assertRaises(release.UpdateError) as caught:
            release.update(
                self.root / "missing", self.new_version, VALID_SHA, DATE
            )
        self.assertIn("does not exist", str(caught.exception))

    def test_missing_pi_file_raises(self) -> None:
        (self.root / release.INSTALL_SCRIPT).unlink()
        with self.assertRaises(release.UpdateError):
            release.update(self.root, self.new_version, VALID_SHA, DATE)

    def test_sd_image_workflow_is_not_changed(self) -> None:
        workflow = (
            self.root / ".github" / "workflows" / "sd-image.yml"
        )
        workflow.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(
            ROOT / ".github" / "workflows" / "sd-image.yml", workflow
        )
        before = workflow.read_bytes()
        self.assertTrue(self._update())
        self.assertTrue(workflow.is_file())
        self.assertEqual(workflow.read_bytes(), before)

    def test_url_mismatch_is_detected(self) -> None:
        path = self.root / release.INSTALL_SCRIPT
        text = path.read_text(encoding="utf-8")
        wrong = release.arm64_url("9.9.9")
        path.write_text(
            text.replace(release.arm64_url(self.old_version), wrong),
            encoding="utf-8",
        )
        with self.assertRaises(release.UpdateError) as caught:
            release.read_active_version(self.root)
        self.assertIn("does not match TEMPEST_VERSION", str(caught.exception))

    def test_crlf_newlines_are_kept(self) -> None:
        path = self.root / release.INSTALL_SCRIPT
        path.write_bytes(
            path.read_bytes().replace(b"\r\n", b"\n").replace(b"\n", b"\r\n")
        )
        self.assertTrue(self._update())
        data = path.read_bytes()
        self.assertIn(b"\r\n", data)
        self.assertNotIn(b"\n", data.replace(b"\r\n", b""))

    def test_main_success_and_error_codes(self) -> None:
        with contextlib.redirect_stdout(io.StringIO()):
            code = release.main(
                [
                    "--version",
                    self.new_version,
                    "--sha256",
                    VALID_SHA,
                    "--date",
                    DATE,
                    "--root",
                    str(self.root),
                ]
            )
        self.assertEqual(code, 0)
        self.assertEqual(release.read_active_version(self.root)[0], self.new_version)

        with contextlib.redirect_stderr(io.StringIO()) as err:
            code = release.main(
                [
                    "--version",
                    self.new_version,
                    "--sha256",
                    VALID_SHA,
                    "--date",
                    "26-12-2026",
                    "--root",
                    str(self.root),
                ]
            )
        self.assertEqual(code, 1)
        self.assertIn("YYYYMMDD", err.getvalue())

        with contextlib.redirect_stderr(io.StringIO()) as err:
            code = release.main(
                ["--version", "bad", "--sha256", VALID_SHA, "--root", str(self.root)]
            )
        self.assertEqual(code, 1)
        self.assertIn("Error:", err.getvalue())
        self.assertEqual(release.read_active_version(self.root)[0], self.new_version)


if __name__ == "__main__":
    unittest.main()
