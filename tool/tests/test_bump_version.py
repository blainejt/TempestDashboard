#!/usr/bin/env python3
# FB Changed (20261230): added unit tests for tool/bump_version.py. The tests
# copy the real release files into a temp folder, run the bump there and check
# every updated file, its commented old lines, the README Markdown, validation
# errors, rollback and the CLI. They use only the Python standard library.

from __future__ import annotations

import contextlib
import datetime
import io
import os
import re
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

import bump_version as bump  # noqa: E402
import markdown_checks  # noqa: E402


def _remove_tree(path: Path) -> None:
    """Remove a temp tree, including read-only files on Windows."""

    def handle_error(func, name, exc_info) -> None:
        try:
            os.chmod(name, stat.S_IWRITE)
            func(name)
        except OSError:
            pass

    if path.exists():
        shutil.rmtree(str(path), onerror=handle_error)


def _active_dart_lines(text: str) -> list[str]:
    lines: list[str] = []
    in_block = False
    for line in text.splitlines():
        stripped = line.strip()
        if in_block:
            if "*/" in stripped:
                in_block = False
            continue
        if stripped.startswith("/*"):
            in_block = "*/" not in stripped
            continue
        if stripped.startswith("//"):
            continue
        if stripped:
            lines.append(line)
    return lines


class BumpVersionTest(unittest.TestCase):
    def setUp(self) -> None:
        self.root = Path(tempfile.mkdtemp(prefix="bump_version_test_"))
        self.addCleanup(_remove_tree, self.root)
        for name in bump.TARGET_FILES:
            source = ROOT / name
            target = self.root / name
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(source, target)
        self.current = bump.read_current(self.root)
        self.original = {
            self.root / name: (self.root / name).read_bytes()
            for name in bump.TARGET_FILES
        }

    def _read(self, name: str) -> str:
        return (self.root / name).read_bytes().decode("utf-8").replace("\r\n", "\n")

    def _assert_all_unchanged(self) -> None:
        for path, data in self.original.items():
            self.assertEqual(path.read_bytes(), data, f"{path.name} changed")

    def _next_version(self) -> str:
        parts = self.current["version"].split(".")
        return f"{parts[0]}.{parts[1]}.{int(parts[2]) + 1}"

    def _next_date(self) -> str:
        current = datetime.date.fromisoformat(self.current["date"])
        return (current + datetime.timedelta(days=1)).isoformat()

    def _major_version(self) -> str:
        return f"{int(self.current['version'].split('.')[0]) + 1}.0.0"

    def test_bump_updates_all_release_files_and_keeps_old_lines(self) -> None:
        old_version = self.current["version"]
        old_build = self.current["build"]
        old_date = self.current["date"]
        new_version = self._next_version()
        new_build = str(int(old_build) + 1)
        new_date = self._next_date()
        notes = [
            "Radar tiles show Bob's alert outline at every size.",
            "This is a longer release note that must wrap over more than one short Dart string line so the changelog stays easy to read and the tool splits it cleanly.",
        ]
        changed = bump.bump_version(
            self.root,
            new_version,
            new_build,
            new_date,
            notes,
            skip_check=True,
        )
        self.assertEqual(list(bump.TARGET_FILES), changed)
        self.assertEqual(
            bump.read_current(self.root),
            {"version": new_version, "build": new_build, "date": new_date},
        )

        pubspec = self._read("pubspec.yaml")
        self.assertRegex(pubspec, rf"(?m)^version: {re.escape(new_version)}\+{new_build}$")
        self.assertIn(f"# version: {old_version}+{old_build}", pubspec)
        self.assertIn("FB Changed (20261231): the version is", pubspec)

        info = self._read("lib/core/app_info.dart")
        self.assertIn(f"const String appVersion = '{new_version}';", info)
        self.assertIn(f"const String appBuild = '{new_build}';", info)
        self.assertIn(f"const String appReleaseDate = '{new_date}';", info)
        self.assertIn(f"// const String appVersion = '{old_version}';", info)
        self.assertIn(f"// const String appBuild = '{old_build}';", info)
        self.assertIn(f"// const String appReleaseDate = '{old_date}';", info)

        runner = self._read("windows/runner/Runner.rc")
        parts = new_version.split(".")
        self.assertIn(
            f"#define VERSION_AS_NUMBER {parts[0]},{parts[1]},{parts[2]},0", runner
        )
        self.assertIn(f'#define VERSION_AS_STRING "{new_version}"', runner)
        old_parts = old_version.split(".")
        self.assertIn(
            f"// #define VERSION_AS_NUMBER {old_parts[0]},{old_parts[1]},{old_parts[2]},0",
            runner,
        )
        self.assertIn(f'// #define VERSION_AS_STRING "{old_version}"', runner)

        seed = self._read("docs/_data/release.yml")
        self.assertIn(f'version: "{new_version}"', seed)
        self.assertIn(f'version_label: "{bump.version_label(new_version)}"', seed)
        self.assertIn(f'# version: "{old_version}"', seed)
        self.assertIn(f'# version_label: "{bump.version_label(old_version)}"', seed)
        self.assertRegex(seed, r'(?m)^pi_image_tag: "pi-image-release-[^"]+"$')

        changelog = self._read("lib/core/changelog.dart")
        self.assertIn("added the {} release notes".format(new_version), changelog)
        active = _active_dart_lines(changelog)
        list_start = next(i for i, line in enumerate(active) if "appReleases" in line)
        first = next(
            i
            for i, line in enumerate(active)
            if i > list_start and line.strip().startswith("AppRelease(")
        )
        entry_end = next(
            (
                i
                for i in range(first + 1, len(active))
                if "AppRelease(" in active[i] or active[i].strip() == "];"
            ),
            len(active),
        )
        entry = "\n".join(active[first:entry_end])
        self.assertIn(f"version: '{new_version}'", entry)
        self.assertIn(f"date: '{new_date}'", entry)
        self.assertIn("Bob\\'s alert outline", entry)
        self.assertIn("changelog stays easy to read", entry)
        self.assertIn(f"version: '{old_version}'", changelog)
        self.assertIn("This is a longer release note", changelog.replace("\n          '", ""))

        readme = self._read("README.md")
        active_readme = re.sub(r"<!--[\s\S]*?-->", "", readme)
        self.assertNotIn(old_version, active_readme)
        # FB Changed (20261231): the check-release history comment must hold
        # only the old bullet, not a copy of the whole Checks list. These
        # checks are new.
        tag_notes = re.findall(
            r"<!-- FB Changed \("
            + new_date.replace("-", "")
            + r"\): the check release tag example is "
            + re.escape(new_version)
            + r" now\.[\s\S]*?-->",
            readme,
        )
        self.assertEqual(1, len(tag_notes))
        self.assertIn("- To check the current published release again", tag_notes[0])
        self.assertIn(f"`v{old_version}`", tag_notes[0])
        self.assertNotIn("- With the archives from a release build", tag_notes[0])
        self.assertNotIn("`flutter analyze`", tag_notes[0])
        self.assertIn("- `flutter analyze` checks", active_readme)
        self.assertIn(
            f"The current version is **{new_version}**. The top bar shows it as "
            f"`{bump.version_label(new_version)}`.",
            active_readme,
        )
        self.assertIn(
            f"**Tempest Dashboard {new_version} Beta**.", active_readme
        )
        self.assertIn(
            f"git tag -a v{new_version} -m \"Tempest Dashboard {new_version} Beta\"",
            active_readme,
        )
        self.assertIn(f"git tag -f -a v{new_version}", active_readme)
        self.assertIn(
            f"gh workflow run finish-release.yml --ref main -f tag=v{new_version}",
            active_readme,
        )
        self.assertIn(
            f"`v{new_version}` or `pi-image-release-<date>-{new_version}`",
            active_readme,
        )
        for suffix in (
            "windows-x64.zip",
            "linux-x64.tar.gz",
            "linux-arm64.tar.gz",
            "android.apk",
        ):
            self.assertIn(f"tempest-dashboard-{new_version}-{suffix}", active_readme)
        self.assertIn(f"The current version is **{old_version}**", readme)
        self.assertEqual([], markdown_checks.comment_split_lines(readme))
        self.assertEqual(readme.count("<!--"), readme.count("-->"))

        app_test = self._read("test/app_info_test.dart")
        active_test = "\n".join(_active_dart_lines(app_test))
        old_next = bump.next_patch(old_version)
        new_next = bump.next_patch(new_version)
        new_label = bump.version_label(new_version)
        self.assertIn(f"expect(appVersion, '{new_version}');", active_test)
        self.assertIn(f"expect(appVersionWithStage, '{new_label}');", active_test)
        self.assertIn(
            f"expect(appVersionTooltip, 'Tempest Dashboard {new_label}');",
            active_test,
        )
        self.assertIn(f"expect(find.text('{new_label}'), findsOneWidget);", active_test)
        self.assertIn(
            f"expect(isNewerVersion('{new_version}'), isFalse);", active_test
        )
        self.assertIn(f"expect(isNewerVersion('{new_next}'), isTrue);", active_test)
        self.assertNotIn(f"expect(appVersion, '{old_version}');", active_test)
        self.assertNotIn(f"expect(isNewerVersion('{old_next}'), isTrue);", active_test)
        self.assertIn(f"// expect(appVersion, '{old_version}');", app_test)
        self.assertIn(f"// expect(isNewerVersion('{old_next}'), isTrue);", app_test)

    def test_bump_same_day_and_major_version_stage_change(self) -> None:
        old_version = self.current["version"]
        old_date = self.current["date"]
        new_version = self._next_version()
        new_build = str(int(self.current["build"]) + 1)
        bump.bump_version(
            self.root,
            new_version,
            new_build,
            old_date,
            ["Same day release note."],
            skip_check=True,
        )
        info = self._read("lib/core/app_info.dart")
        self.assertIn(
            f"// FB Changed ({old_date.replace('-', '')}): {new_version} is released on the same day as {old_version}, so the release date stays {old_date}.",
            info,
        )
        self.assertIn(f"const String appReleaseDate = '{old_date}';", info)

        major_root = Path(tempfile.mkdtemp(prefix="bump_major_test_"))
        self.addCleanup(_remove_tree, major_root)
        for name in bump.TARGET_FILES:
            target = major_root / name
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(ROOT / name, target)
        current = bump.read_current(major_root)
        major_version = self._major_version()
        next_major_patch = bump.next_patch(major_version)
        bump.bump_version(
            major_root,
            major_version,
            str(int(current["build"]) + 1),
            self._next_date(),
            ["First stable release."],
            skip_check=True,
        )
        self.assertEqual(bump.read_current(major_root)["version"], major_version)
        self.assertEqual(bump.version_label(major_version), f"v{major_version}")
        self.assertEqual(
            bump.version_title(major_version),
            f"Tempest Dashboard {major_version}",
        )
        readme = (major_root / "README.md").read_text(encoding="utf-8")
        active_readme = re.sub(r"<!--[\s\S]*?-->", "", readme)
        self.assertIn(
            f"The current version is **{major_version}**. The top bar shows it as "
            f"`v{major_version}`.",
            active_readme,
        )
        self.assertIn(f"**Tempest Dashboard {major_version}**.", active_readme)
        self.assertNotIn(
            f"Tempest Dashboard {major_version} Beta", active_readme
        )
        self.assertEqual([], markdown_checks.comment_split_lines(readme))
        app_test = (major_root / "test/app_info_test.dart").read_text(
            encoding="utf-8"
        )
        active_test = "\n".join(_active_dart_lines(app_test))
        self.assertIn(
            f"expect(appVersionWithStage, 'v{major_version}');", active_test
        )
        self.assertIn(
            f"expect(appVersionTooltip, 'Tempest Dashboard v{major_version}');",
            active_test,
        )
        self.assertIn(
            f"expect(isNewerVersion('{next_major_patch}'), isTrue);", active_test
        )

    def test_invalid_inputs_raise_and_leave_files_unchanged(self) -> None:
        old_version = self.current["version"]
        old_build = int(self.current["build"])
        valid_version = self._next_version()
        valid_build = str(old_build + 1)
        valid_date = self._next_date()
        cases = [
            ({"new_version": old_version}, "must be higher"),
            ({"new_version": "0.8.6"}, "must be higher"),
            ({"new_version": "0.8"}, "must look like"),
            ({"new_build": str(old_build)}, "must be higher"),
            ({"new_build": "abc"}, "whole number"),
            (
                {
                    "new_date": (
                        datetime.date.fromisoformat(self.current["date"])
                        - datetime.timedelta(days=1)
                    ).isoformat()
                },
                "before the current date",
            ),
            ({"new_date": "2026-13-01"}, "not valid"),
            ({"new_date": "bad"}, "must look like"),
            ({"notes": []}, "at least one"),
            ({"notes": ["   "]}, "must not be empty"),
            ({"notes": ["two\nlines"]}, "one line"),
        ]
        for overrides, message in cases:
            with self.subTest(overrides=overrides):
                kwargs = {
                    "new_version": valid_version,
                    "new_build": valid_build,
                    "new_date": valid_date,
                    "notes": ["A note."],
                }
                kwargs.update(overrides)
                with self.assertRaises(bump.BumpError) as caught:
                    bump.bump_version(self.root, skip_check=True, **kwargs)
                self.assertIn(message, str(caught.exception))
                self._assert_all_unchanged()

    def test_read_current_rejects_disagreeing_files(self) -> None:
        path = self.root / "lib/core/app_info.dart"
        text = path.read_bytes().decode("utf-8")
        old = f"const String appVersion = '{self.current['version']}';"
        path.write_bytes(text.replace(old, "const String appVersion = '9.9.9';").encode("utf-8"))
        with self.assertRaises(bump.BumpError) as caught:
            bump.read_current(self.root)
        self.assertIn("do not agree", str(caught.exception))

    def test_failed_update_rolls_back_late_error(self) -> None:
        path = self.root / "test/app_info_test.dart"
        text = path.read_bytes().decode("utf-8")
        old_line = f"expect(appVersionWithStage, '{bump.version_label(self.current['version'])}');"
        self.assertIn(old_line, text)
        path.write_bytes(text.replace(old_line, "// " + old_line).encode("utf-8"))
        broken_tree = {
            target: target.read_bytes() for target in self.original
        }
        with self.assertRaises(bump.BumpError) as caught:
            bump.bump_version(
                self.root,
                self._next_version(),
                str(int(self.current["build"]) + 1),
                self._next_date(),
                ["A note."],
                skip_check=True,
            )
        self.assertIn("Expected one active", str(caught.exception))
        for target, data in broken_tree.items():
            self.assertEqual(target.read_bytes(), data, f"{target.name} was not restored")

    def test_failed_version_check_rolls_back(self) -> None:
        failed = subprocess.CompletedProcess(
            ["flutter"], 1, "", "version test failed"
        )
        with mock.patch.object(bump, "_resolve_flutter", return_value="flutter"), mock.patch.object(
            bump.subprocess, "run", return_value=failed
        ):
            with self.assertRaises(bump.BumpError) as caught:
                bump.bump_version(
                    self.root,
                    self._next_version(),
                    str(int(self.current["build"]) + 1),
                    self._next_date(),
                    ["A note."],
                    skip_check=False,
                )
        self.assertIn("version test failed", str(caught.exception))
        self._assert_all_unchanged()

    def test_notes_file_and_cli(self) -> None:
        notes_file = self.root / "notes.txt"
        notes_file.write_text(
            "\n# comment\nFirst CLI note\n\nSecond CLI note\n", encoding="utf-8"
        )
        self.assertEqual(
            ["First CLI note", "Second CLI note"],
            bump._read_notes_file(notes_file),
        )
        new_version = self._next_version()
        new_build = str(int(self.current["build"]) + 1)
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = bump.main(
                [
                    "--repo",
                    str(self.root),
                    "--version",
                    new_version,
                    "--build",
                    new_build,
                    "--date",
                    self._next_date(),
                    "--notes-file",
                    str(notes_file),
                    "--skip-check",
                ]
            )
        self.assertEqual(code, 0)
        self.assertIn("Bumped", out.getvalue())
        self.assertIn("Updated:", out.getvalue())
        self.assertEqual(bump.read_current(self.root)["version"], new_version)
        changelog = self._read("lib/core/changelog.dart")
        self.assertIn("First CLI note", changelog)
        self.assertIn("Second CLI note", changelog)

        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            code = bump.main(
                [
                    "--repo",
                    str(self.root),
                    "--version",
                    "0.0.1",
                    "--build",
                    new_build,
                    "--skip-check",
                ]
            )
        self.assertEqual(code, 1)
        self.assertIn("Error:", err.getvalue())

    def test_update_app_info_test_comments_generic_conflict(self) -> None:
        old_version = self.current["version"]
        bump._update_app_info_test(self.root, "20261230", old_version, "1.0.1")
        app_test = self._read("test/app_info_test.dart")
        active_test = "\n".join(_active_dart_lines(app_test))
        self.assertIn("expect(isNewerVersion('1.0.1'), isFalse);", active_test)
        self.assertNotIn("expect(isNewerVersion('1.0.1'), isTrue);", active_test)
        self.assertIn("// expect(isNewerVersion('1.0.1'), isTrue);", app_test)
        self.assertIn("expect(isNewerVersion('1.0.2'), isTrue);", active_test)

    def test_stage_and_title_helpers(self) -> None:
        self.assertEqual(bump.stage_for("0.4.9"), "Alpha")
        self.assertEqual(bump.stage_for("0.5.0"), "Beta")
        self.assertEqual(bump.stage_for("1.0.0"), "")
        self.assertEqual(bump.version_label("0.4.9"), "v0.4.9 Alpha")
        self.assertEqual(bump.version_label("0.8.7"), "v0.8.7 Beta")
        self.assertEqual(bump.version_label("1.0.0"), "v1.0.0")
        self.assertEqual(bump.version_title("0.8.7"), "Tempest Dashboard 0.8.7 Beta")
        self.assertEqual(bump.next_patch("0.8.9"), "0.8.10")
        with self.assertRaises(bump.BumpError):
            bump.stage_for("bad")
        with self.assertRaises(bump.BumpError):
            bump.next_patch("0.8")

    # FB Changed (20261230): added checks for the shared version helper and the
    # new README fence helpers. These lines are new.
    def test_shared_version_rules_and_readme_fence_errors(self) -> None:
        self.assertEqual(bump.version_rules.parse_version("0.8.7"), (0, 8, 7))
        with self.assertRaises(ValueError) as caught:
            bump.version_rules.parse_version("0.8")
        self.assertIn("must look like X.Y.Z", str(caught.exception))
        with self.assertRaises(bump.BumpError) as caught:
            bump._readme_fence_open(["no fence here"], 0, "tag example")
        self.assertIn("has no opening fence", str(caught.exception))
        with self.assertRaises(bump.BumpError) as caught:
            bump._readme_fence_close(["```sh", "line"], 0, "tag example")
        self.assertIn("has no closing fence", str(caught.exception))


if __name__ == "__main__":
    unittest.main()
