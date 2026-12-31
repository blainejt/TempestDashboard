#!/usr/bin/env python3
# FB Changed (20261230): added this release version helper. It updates the
# version and build in pubspec.yaml, lib/core/app_info.dart,
# windows/runner/Runner.rc, lib/core/changelog.dart, docs/_data/release.yml,
# README.md and test/app_info_test.dart in one step. Every file keeps its old
# lines as comments with an FB Changed note. It checks the current release
# values first, makes all edits in memory with a rollback on failure, and can
# run the Flutter version consistency test at the end. It uses only the
# Python standard library.

"""Bump the Tempest Dashboard release version in all release files."""

from __future__ import annotations

import argparse
import datetime
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

# FB Changed (20261230): the shared README scanner checks the updated README.
import markdown_checks
# FB Changed (20261230): the release stage and label rules are shared with
# tool/update_github_pages.py through this helper.
import version_rules

VERSION_RE = re.compile(r"^\d+\.\d+\.\d+$")
BUILD_RE = re.compile(r"^\d+$")
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")

# FB Changed (20261230): the files that a release bump changes, relative to the
# repository root.
TARGET_FILES = (
    "pubspec.yaml",
    "lib/core/app_info.dart",
    "windows/runner/Runner.rc",
    "lib/core/changelog.dart",
    "docs/_data/release.yml",
    "README.md",
    "test/app_info_test.dart",
)


class BumpError(Exception):
    """Raised when the release files cannot be read or updated."""


def stage_for(version: str) -> str:
    """Return the release stage for a version string.

    FB Changed (20261230): this matches the stage rule in release.yml and
    lib/core/app_info.dart.
    """
    # FB Changed (20261230): moved the stage rule to tool/version_rules.py so
    # tool/update_github_pages.py uses the same rule. The old lines are kept,
    # commented, for history.
    # match = VERSION_RE.fullmatch(version)
    # if not match:
    #     raise BumpError(f"The version '{version}' must look like X.Y.Z.")
    # major, minor, _ = (int(part) for part in version.split("."))
    # if major == 0:
    #     return "Alpha" if minor < 5 else "Beta"
    # return ""
    try:
        major, minor, _patch = version_rules.parse_version(version)
    except ValueError as exc:
        raise BumpError(str(exc)) from exc
    return version_rules.stage_for_parts(major, minor)


def version_label(version: str) -> str:
    """Return the display label, for example v0.8.8 Beta.

    FB Changed (20261230): added this helper for the seed and README labels.
    """
    # FB Changed (20261230): the label rule now lives in tool/version_rules.py,
    # shared with tool/update_github_pages.py. The old lines are kept,
    # commented, for history.
    # stage = stage_for(version)
    # return f"v{version} {stage}" if stage else f"v{version}"
    try:
        return version_rules.version_label(version)
    except ValueError as exc:
        raise BumpError(str(exc)) from exc


def version_title(version: str) -> str:
    """Return the GitHub release title for a version.

    FB Changed (20261230): added this helper for README title examples.
    """
    stage = stage_for(version)
    return f"Tempest Dashboard {version}" + (f" {stage}" if stage else "")


def next_patch(version: str) -> str:
    """Return the next patch version, for example 0.8.8 from 0.8.7.

    FB Changed (20261230): added this helper for app_info_test.dart.
    """
    parts = version.split(".")
    if len(parts) != 3 or not VERSION_RE.fullmatch(version):
        raise BumpError(f"The version '{version}' must look like X.Y.Z.")
    return f"{parts[0]}.{parts[1]}.{int(parts[2]) + 1}"


def _version_tuple(version: str) -> tuple[int, int, int]:
    return tuple(int(part) for part in version.split("."))  # type: ignore[return-value]


def _read_normalized(path: Path) -> tuple[str, str]:
    """Read a UTF-8 file and return (text with LF, original newline style).

    FB Changed (20261230): keeps CRLF files CRLF and LF files LF.
    """
    try:
        raw = path.read_bytes()
    except OSError as exc:
        raise BumpError(f"Cannot read {path}: {exc}") from exc
    newline = "\r\n" if b"\r\n" in raw else "\n"
    try:
        text = raw.decode("utf-8").replace("\r\n", "\n")
    except UnicodeError as exc:
        raise BumpError(f"Cannot decode {path} as UTF-8: {exc}") from exc
    return text, newline


def _write_normalized(path: Path, text: str, newline: str) -> None:
    """Write text with the file's newline style.

    FB Changed (20261230): added this write helper with a clear error message.
    """
    data = text.replace("\n", newline).encode("utf-8")
    try:
        path.write_bytes(data)
    except OSError as exc:
        raise BumpError(f"Cannot write {path}: {exc}") from exc


def _one_match(pattern: str, text: str, what: str) -> re.Match[str]:
    matches = list(re.finditer(pattern, text, re.MULTILINE))
    if len(matches) != 1:
        raise BumpError(
            f"Expected one active {what}, found {len(matches)}."
        )
    return matches[0]


def read_current(repo: Path) -> dict[str, str]:
    """Read and check the current release values from the release files.

    FB Changed (20261230): the helper refuses to bump a tree whose release
    files do not agree, so it cannot carry an old error forward.
    """
    repo = Path(repo)
    pubspec, _ = _read_normalized(repo / "pubspec.yaml")
    match = _one_match(
        r"^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$", pubspec, "version line in pubspec.yaml"
    )
    version, build = match.group(1), match.group(2)

    info, _ = _read_normalized(repo / "lib/core/app_info.dart")
    app_version = _one_match(
        r"^const String appVersion = '([^']+)';$", info, "appVersion in app_info.dart"
    ).group(1)
    app_date = _one_match(
        r"^const String appReleaseDate = '([^']+)';$",
        info,
        "appReleaseDate in app_info.dart",
    ).group(1)
    app_build = _one_match(
        r"^const String appBuild = '([^']+)';$", info, "appBuild in app_info.dart"
    ).group(1)
    if (app_version, app_build) != (version, build):
        raise BumpError(
            "pubspec.yaml and lib/core/app_info.dart do not agree: "
            f"{version}+{build} vs {app_version}+{app_build}."
        )
    if not DATE_RE.fullmatch(app_date):
        raise BumpError(f"appReleaseDate '{app_date}' is not an ISO date.")

    runner, _ = _read_normalized(repo / "windows/runner/Runner.rc")
    parts = version.split(".")
    number = _one_match(
        r"^#define VERSION_AS_NUMBER (\d+),(\d+),(\d+),(\d+)\s*$",
        runner,
        "VERSION_AS_NUMBER in Runner.rc",
    )
    if list(number.groups()) != [parts[0], parts[1], parts[2], "0"]:
        raise BumpError("Runner.rc VERSION_AS_NUMBER does not match pubspec.yaml.")
    runner_string = _one_match(
        r'^#define VERSION_AS_STRING "([^"]+)"\s*$',
        runner,
        "VERSION_AS_STRING in Runner.rc",
    ).group(1)
    if runner_string != version:
        raise BumpError("Runner.rc VERSION_AS_STRING does not match pubspec.yaml.")

    seed, _ = _read_normalized(repo / "docs/_data/release.yml")
    seed_version = _one_match(
        r'^version:\s*"([^"]+)"\s*$', seed, "version in docs/_data/release.yml"
    ).group(1)
    seed_label = _one_match(
        r'^version_label:\s*"([^"]+)"\s*$',
        seed,
        "version_label in docs/_data/release.yml",
    ).group(1)
    if seed_version != version or seed_label != version_label(version):
        raise BumpError(
            "docs/_data/release.yml version or label does not match the app version."
        )
    return {"version": version, "build": build, "date": app_date}


def _validate_inputs(
    current: dict[str, str],
    new_version: str,
    new_build: str,
    new_date: str,
    notes: list[str],
) -> tuple[str, str]:
    """Check the new version, build, date and notes.

    FB Changed (20261230): added this validation before any file change.
    """
    if not VERSION_RE.fullmatch(new_version):
        raise BumpError(f"The version '{new_version}' must look like X.Y.Z.")
    if _version_tuple(new_version) <= _version_tuple(current["version"]):
        raise BumpError(
            f"The new version {new_version} must be higher than {current['version']}."
        )
    if not BUILD_RE.fullmatch(new_build):
        raise BumpError(f"The build '{new_build}' must be a whole number.")
    if int(new_build) <= int(current["build"]):
        raise BumpError(
            f"The new build {new_build} must be higher than {current['build']}."
        )
    if not DATE_RE.fullmatch(new_date):
        raise BumpError(f"The date '{new_date}' must look like YYYY-MM-DD.")
    try:
        parsed_new = datetime.date.fromisoformat(new_date)
        parsed_old = datetime.date.fromisoformat(current["date"])
    except ValueError as exc:
        raise BumpError(f"The release date is not valid: {exc}") from exc
    if parsed_new < parsed_old:
        raise BumpError(
            f"The release date {new_date} is before the current date {current['date']}."
        )
    if not notes:
        raise BumpError("Add at least one changelog note with --note or --notes-file.")
    for note in notes:
        if not note.strip():
            raise BumpError("A changelog note must not be empty.")
        if any(ord(ch) < 32 for ch in note):
            raise BumpError(
                f"The changelog note must be one line without control characters: {note!r}"
            )
    return str(int(new_build)), new_date


def _wrap_dart_line(
    lines: list[str],
    predicate,
    what: str,
    date_tag: str,
    reason: str,
    new_stripped: str,
    path_name: str,
) -> None:
    """Comment out one active Dart line and put the new line below it.

    FB Changed (20261230): one comment-out helper for app_info.dart and
    app_info_test.dart. It skips // comment lines and needs one active match.
    """
    hits = [
        i
        for i, line in enumerate(lines)
        if not line.lstrip().startswith("//") and predicate(line.strip())
    ]
    if len(hits) != 1:
        raise BumpError(
            f"Expected one active {what} in {path_name}, found {len(hits)}."
        )
    index = hits[0]
    old_line = lines[index]
    indent = old_line[: len(old_line) - len(old_line.lstrip())]
    lines[index : index + 1] = [
        f"{indent}// FB Changed ({date_tag}): {reason}",
        f"{indent}// {old_line.strip()}",
        f"{indent}{new_stripped}",
    ]


def _update_pubspec(
    repo: Path, date_tag: str, old: dict[str, str], version: str, build: str
) -> None:
    """Update the active version line in pubspec.yaml.

    FB Changed (20261230): added this updater with commented old lines.
    """
    path = repo / "pubspec.yaml"
    text, newline = _read_normalized(path)
    lines = text.split("\n")
    hits = [
        i
        for i, line in enumerate(lines)
        if re.match(r"^version:\s*\d+\.\d+\.\d+\+\d+\s*$", line)
    ]
    if len(hits) != 1:
        raise BumpError(
            f"Expected one active version line in pubspec.yaml, found {len(hits)}."
        )
    index = hits[0]
    old_line = lines[index]
    lines[index : index + 1] = [
        f"# FB Changed ({date_tag}): the version is {version} with build {build} now. The old line is kept, commented, for history.",
        f"# {old_line}",
        f"version: {version}+{build}",
    ]
    _write_normalized(path, "\n".join(lines), newline)


def _update_app_info(
    repo: Path, date_tag: str, old: dict[str, str], version: str, build: str, date: str
) -> None:
    """Update appVersion, appBuild and appReleaseDate in app_info.dart.

    FB Changed (20261230): added this updater with commented old lines and a
    same-day note when the release date does not change.
    """
    path = repo / "lib/core/app_info.dart"
    text, newline = _read_normalized(path)
    lines = text.split("\n")
    _wrap_dart_line(
        lines,
        lambda line: line == f"const String appVersion = '{old['version']}';",
        "appVersion line",
        date_tag,
        f"the version is {version} now. The old line is kept, commented, for history.",
        f"const String appVersion = '{version}';",
        "lib/core/app_info.dart",
    )
    _wrap_dart_line(
        lines,
        lambda line: line == f"const String appBuild = '{old['build']}';",
        "appBuild line",
        date_tag,
        f"the build is {build} now. The old line is kept, commented, for history.",
        f"const String appBuild = '{build}';",
        "lib/core/app_info.dart",
    )
    if date == old["date"]:
        hits = [
            i
            for i, line in enumerate(lines)
            if not line.lstrip().startswith("//")
            and line.strip() == f"const String appReleaseDate = '{old['date']}';"
        ]
        if len(hits) != 1:
            raise BumpError(
                f"Expected one active appReleaseDate line in lib/core/app_info.dart, found {len(hits)}."
            )
        index = hits[0]
        indent = "  " if lines[index].startswith("  ") else ""
        lines.insert(
            index,
            f"{indent}// FB Changed ({date_tag}): {version} is released on the same day as {old['version']}, so the release date stays {date}.",
        )
    else:
        _wrap_dart_line(
            lines,
            lambda line: line == f"const String appReleaseDate = '{old['date']}';",
            "appReleaseDate line",
            date_tag,
            f"{version} is released on {date} now. The old line is kept, commented, for history.",
            f"const String appReleaseDate = '{date}';",
            "lib/core/app_info.dart",
        )
    _write_normalized(path, "\n".join(lines), newline)


def _update_runner(repo: Path, date_tag: str, old: dict[str, str], version: str) -> None:
    """Update the Windows runner version number and string.

    FB Changed (20261230): added this updater with commented old lines.
    """
    path = repo / "windows/runner/Runner.rc"
    text, newline = _read_normalized(path)
    lines = text.split("\n")
    parts = version.split(".")
    number_line = f"#define VERSION_AS_NUMBER {parts[0]},{parts[1]},{parts[2]},0"
    string_line = f'#define VERSION_AS_STRING "{version}"'
    number_hits = [
        i
        for i, line in enumerate(lines)
        if not line.lstrip().startswith("//")
        and re.fullmatch(r"#define VERSION_AS_NUMBER \d+,\d+,\d+,\d+\s*", line)
    ]
    if len(number_hits) != 1:
        raise BumpError(
            f"Expected one active VERSION_AS_NUMBER line in windows/runner/Runner.rc, found {len(number_hits)}."
        )
    index = number_hits[0]
    lines[index : index + 1] = [
        f"// FB Changed ({date_tag}): the version is {version} now. The old line is kept, commented, for history.",
        f"// {lines[index]}",
        number_line,
    ]
    string_hits = [
        i
        for i, line in enumerate(lines)
        if not line.lstrip().startswith("//")
        and re.fullmatch(r'#define VERSION_AS_STRING "\d+\.\d+\.\d+"\s*', line)
    ]
    if len(string_hits) != 1:
        raise BumpError(
            f"Expected one active VERSION_AS_STRING line in windows/runner/Runner.rc, found {len(string_hits)}."
        )
    index = string_hits[0]
    lines[index : index + 1] = [
        f"// FB Changed ({date_tag}): the version is {version} now. The old line is kept, commented, for history.",
        f"// {lines[index]}",
        string_line,
    ]
    _write_normalized(path, "\n".join(lines), newline)


def _escape_dart_single(text: str) -> str:
    """Escape text for a Dart single-quoted string literal.

    FB Changed (20261230): added this helper for the changelog notes.
    """
    return text.replace("\\", "\\\\").replace("'", "\\'").replace("$", "\\$")


def _wrap_note(note: str, limit: int = 64) -> list[str]:
    """Split a note into short word groups for Dart adjacent strings.

    FB Changed (20261230): keeps the changelog lines near the project style.
    """
    words = note.split()
    chunks: list[str] = []
    current = ""
    for word in words:
        if not current:
            current = word
        elif len(current) + 1 + len(word) <= limit:
            current += " " + word
        else:
            chunks.append(current)
            current = word
    if current:
        chunks.append(current)
    return chunks


def _dart_note_lines(note: str) -> list[str]:
    """Return Dart lines for one changelog note.

    FB Changed (20261230): added this helper for the changelog updater.
    """
    chunks = _wrap_note(note)
    if not chunks:
        raise BumpError("A changelog note must not be empty.")
    if len(chunks) == 1:
        return [f"      '{_escape_dart_single(chunks[0])}',"]
    result: list[str] = []
    for index, chunk in enumerate(chunks):
        suffix = " " if index < len(chunks) - 1 else ""
        prefix = "      " if index == 0 else "          "
        comma = "," if index == len(chunks) - 1 else ""
        result.append(f"{prefix}'{_escape_dart_single(chunk + suffix)}'{comma}")
    return result


def _update_changelog(
    repo: Path, date_tag: str, version: str, date: str, notes: list[str]
) -> None:
    """Add the new AppRelease entry at the top of the changelog list.

    FB Changed (20261230): added this updater with commented style notes.
    """
    path = repo / "lib/core/changelog.dart"
    text, newline = _read_normalized(path)
    lines = text.split("\n")
    hits = [
        i
        for i, line in enumerate(lines)
        if not line.lstrip().startswith("//") and "appReleases = <AppRelease>[" in line
    ]
    if len(hits) != 1:
        raise BumpError(
            f"Expected one active appReleases list in lib/core/changelog.dart, found {len(hits)}."
        )
    block = [
        f"  // FB Changed ({date_tag}): added the {version} release notes. This block is new.",
        "  AppRelease(",
        f"    version: '{version}',",
        f"    date: '{date}',",
        "    changes: <String>[",
    ]
    for note in notes:
        block.extend(_dart_note_lines(note))
    block.extend(["    ],", "  ),"])
    index = hits[0]
    lines[index + 1 : index + 1] = block
    _write_normalized(path, "\n".join(lines), newline)


def _update_seed(repo: Path, date_tag: str, old: dict[str, str], version: str) -> None:
    """Update the seed version and label in docs/_data/release.yml.

    FB Changed (20261230): added this updater. The Pi image values stay as
    they are.
    """
    path = repo / "docs/_data/release.yml"
    text, newline = _read_normalized(path)
    lines = text.split("\n")
    old_version_line = f'version: "{old["version"]}"'
    old_label_line = f'version_label: "{version_label(old["version"])}"'
    version_hits = [i for i, line in enumerate(lines) if line == old_version_line]
    label_hits = [i for i, line in enumerate(lines) if line == old_label_line]
    if len(version_hits) != 1 or len(label_hits) != 1:
        raise BumpError(
            "Expected one active version and version_label pair in docs/_data/release.yml."
        )
    start, end = version_hits[0], label_hits[0]
    if end != start + 1:
        raise BumpError(
            "The active version and version_label lines in docs/_data/release.yml must be next to each other."
        )
    lines[start : end + 1] = [
        f"# FB Changed ({date_tag}): the seed release values are {version} now. The old lines are kept, commented, for history.",
        f"# {lines[start]}",
        f"# {lines[end]}",
        f'version: "{version}"',
        f'version_label: "{version_label(version)}"',
    ]
    _write_normalized(path, "\n".join(lines), newline)


def _active_readme_flags(lines: list[str]) -> list[bool]:
    """Return True for each README line that is not inside an HTML comment.

    FB Changed (20261230): used to find the active examples to update. Old
    history comments in README.md hold older versions and must not be found.
    """
    flags: list[bool] = []
    in_comment = False
    for line in lines:
        if in_comment:
            flags.append(False)
            if "-->" in line:
                in_comment = False
            continue
        if line.lstrip().startswith("<!--"):
            flags.append(False)
            if "-->" not in line:
                in_comment = True
            continue
        flags.append(True)
    return flags


def _one_readme_line(lines: list[str], predicate, what: str) -> int:
    flags = _active_readme_flags(lines)
    hits = [i for i, line in enumerate(lines) if flags[i] and predicate(line)]
    if len(hits) != 1:
        raise BumpError(
            f"Expected one active {what} in README.md, found {len(hits)}."
        )
    return hits[0]


def _line_indent(line: str) -> str:
    """Return the leading spaces of a line.

    FB Changed (20261230): added this small helper for the README fence and
    wrap helpers, so they share one indent rule.
    """
    return line[: len(line) - len(line.lstrip())]


def _readme_fence_open(lines: list[str], index: int, what: str) -> int:
    """Return the opening fence line index for a README code block.

    FB Changed (20261230): split from _readme_fence_block so every README code
    example uses one small opening fence lookup with a clear error.
    """
    open_index = index
    while open_index > 0 and not lines[open_index].strip().startswith("```"):
        open_index -= 1
    if not lines[open_index].strip().startswith("```"):
        raise BumpError(f"The {what} code block in README.md has no opening fence.")
    return open_index


def _readme_fence_close(lines: list[str], open_index: int, what: str) -> int:
    """Return the closing fence line index for a README code block.

    FB Changed (20261230): split from _readme_fence_block so every README code
    example uses one small closing fence lookup with a clear error.
    """
    end = open_index + 1
    while end < len(lines) and not lines[end].strip().startswith("```"):
        end += 1
    if end >= len(lines):
        raise BumpError(f"The {what} code block in README.md has no closing fence.")
    return end


def _readme_fence_block(
    lines: list[str], index: int, what: str
) -> tuple[int, int, str]:
    """Return the opening fence, closing fence and indent of a code block.

    FB Changed (20261230): one fence lookup for the tag, forced tag and
    finish release workflow examples in README.md.
    """
    # FB Changed (20261230): split the fence scan into the two small helpers
    # above. The old lines are kept, commented, for history.
    # open_index = index
    # while open_index > 0 and not lines[open_index].strip().startswith("```"):
    #     open_index -= 1
    # end = index
    # while end < len(lines) and not (
    #     end > open_index and lines[end].strip().startswith("```")
    # ):
    #     end += 1
    # if end >= len(lines):
    #     raise BumpError(f"The {what} code block in README.md has no closing fence.")
    # indent = lines[open_index][
    #     : len(lines[open_index]) - len(lines[open_index].lstrip())
    # ]
    # return open_index, end, indent
    open_index = _readme_fence_open(lines, index, what)
    end = _readme_fence_close(lines, open_index, what)
    return open_index, end, _line_indent(lines[open_index])


def _wrap_readme_block(
    lines: list[str],
    start: int,
    end: int,
    date_tag: str,
    reason: str,
    transform,
    indent: str = "",
) -> None:
    """Put an old README block in a comment and add the changed block below.

    FB Changed (20261230): added this helper. The old lines stay unchanged
    inside the comment and the new lines follow the closing marker.
    """
    old_block = lines[start : end + 1]
    new_block = [transform(line) for line in old_block]
    lines[start : end + 1] = [
        f"{indent}<!-- FB Changed ({date_tag}): {reason}",
        *old_block,
        f"{indent}-->",
        *new_block,
    ]


def _readme_replacements(
    old_version: str, new_version: str
) -> list[tuple[str, str]]:
    """Return the ordered README text replacements for a version bump.

    FB Changed (20261230): moved the README version replacement list out of
    _update_readme, so the wrap helpers share one version transform.
    """
    return [
        (version_title(old_version), version_title(new_version)),
        (version_label(old_version), version_label(new_version)),
        (f"v{old_version}", f"v{new_version}"),
        (old_version, new_version),
    ]


def _replace_readme_version(
    line: str, replacements: list[tuple[str, str]]
) -> str:
    """Apply the README version replacements to one line.

    FB Changed (20261230): added this small helper for the README wrap helpers.
    """
    for old, new in replacements:
        line = line.replace(old, new)
    return line


def _wrap_readme_versioned_block(
    lines: list[str],
    start: int,
    end: int,
    date_tag: str,
    reason: str,
    replacements: list[tuple[str, str]],
    indent: str = "",
) -> None:
    """Comment out README lines and add their version-updated copy below.

    FB Changed (20261230): replaced the local wrap closure in _update_readme
    with this small top-level helper.
    """
    _wrap_readme_block(
        lines,
        start,
        end,
        date_tag,
        reason,
        lambda line: _replace_readme_version(line, replacements),
        indent,
    )


def _wrap_readme_code_example(
    lines: list[str],
    needle: str,
    needle_what: str,
    fence_what: str,
    date_tag: str,
    reason: str,
    replacements: list[tuple[str, str]],
) -> None:
    """Comment out one active README code example and add its updated copy.

    FB Changed (20261230): small shared helper for the tag, forced tag and
    finish release workflow code blocks in README.md.
    """
    index = _one_readme_line(lines, lambda line: needle in line, needle_what)
    open_index, end, indent = _readme_fence_block(lines, index, fence_what)
    _wrap_readme_versioned_block(
        lines, open_index, end, date_tag, reason, replacements, indent
    )


def _wrap_readme_platform_download(
    lines: list[str],
    old_version: str,
    platform: str,
    what: str,
    date_tag: str,
    reason: str,
    replacements: list[tuple[str, str]],
) -> None:
    """Comment out one platform download list and code block in README.md.

    FB Changed (20261230): small shared helper for the Linux PC and Raspberry
    Pi download steps in README.md, so the same fence and wrap logic runs once.
    """
    download_line = (
        f"1. Download `tempest-dashboard-{old_version}-{platform}.tar.gz`."
    )
    index = _one_readme_line(
        lines,
        lambda line: line.strip() == download_line,
        f"{what} download step",
    )
    marker = f"cd tempest-dashboard-{old_version}-{platform}"
    flags = _active_readme_flags(lines)
    marker_hits = [
        i
        for i, line in enumerate(lines)
        if i > index and flags[i] and line.strip() == marker
    ]
    if len(marker_hits) != 1:
        raise BumpError(
            f"Expected one active '{marker}' line in README.md, found {len(marker_hits)}."
        )
    _, end, _ = _readme_fence_block(lines, marker_hits[0], what)
    _wrap_readme_versioned_block(
        lines, index, end, date_tag, reason, replacements
    )


def _wrap_readme_paragraph(
    lines: list[str],
    predicate,
    what: str,
    date_tag: str,
    reason: str,
    replacements: list[tuple[str, str]],
) -> None:
    """Comment out one active README paragraph and add its updated copy.

    FB Changed (20261230): small shared helper for the immutable release and
    finish release paragraphs in README.md.
    """
    index = _one_readme_line(lines, predicate, what)
    flags = _active_readme_flags(lines)
    end = index
    while end + 1 < len(lines) and flags[end + 1] and lines[end + 1].strip():
        end += 1
    _wrap_readme_versioned_block(
        lines, index, end, date_tag, reason, replacements
    )


def _update_readme(
    repo: Path, date_tag: str, old_version: str, new_version: str
) -> None:
    """Update the current version, file names, titles and tags in README.md.

    FB Changed (20261230): added this updater. Each old active block is kept
    in an HTML comment with an FB Changed note and the new block goes below.
    """
    path = repo / "README.md"
    text, newline = _read_normalized(path)
    lines = text.split("\n")
    # FB Changed (20261230): replaced the local transform and wrap closures
    # with the small README helpers above. The old lines are kept, commented,
    # for history.
    # old_label = version_label(old_version)
    # new_label = version_label(new_version)
    # old_title = version_title(old_version)
    # new_title = version_title(new_version)
    #
    # def transform(line: str) -> str:
    #     line = line.replace(old_title, new_title)
    #     line = line.replace(old_label, new_label)
    #     line = line.replace(f"v{old_version}", f"v{new_version}")
    #     line = line.replace(old_version, new_version)
    #     return line
    #
    # def wrap(start: int, end: int, reason: str, indent: str = "") -> None:
    #     _wrap_readme_block(lines, start, end, date_tag, reason, transform, indent)
    replacements = _readme_replacements(old_version, new_version)

    # 1. Current version line.
    index = _one_readme_line(
        lines,
        lambda line: line.startswith("The current version is **")
        and "The top bar shows it as `" in line,
        "current version line",
    )
    # FB Changed (20261230): use the shared README wrap helper. The old lines
    # are kept, commented, for history.
    # wrap(
    #     index,
    #     index,
    #     f"the current version is {new_version} now. The old line is kept, commented, for history.",
    # )
    _wrap_readme_versioned_block(
        lines,
        index,
        index,
        date_tag,
        f"the current version is {new_version} now. The old line is kept, commented, for history.",
        replacements,
    )

    # 2. Release file table.
    index = _one_readme_line(
        lines,
        lambda line: line.strip() == "| Platform | File | Runs on |",
        "release file table",
    )
    flags = _active_readme_flags(lines)
    end = index
    while (
        end + 1 < len(lines)
        and flags[end + 1]
        and lines[end + 1].strip().startswith("|")
    ):
        end += 1
    if old_version not in "\n".join(lines[index : end + 1]):
        raise BumpError("The active README release table has no current version.")
    # FB Changed (20261230): use the shared README wrap helper. The old lines
    # are kept, commented, for history.
    # wrap(
    #     index,
    #     end,
    #     f"the release file names are {new_version} now. The old table is kept, commented, for history.",
    # )
    _wrap_readme_versioned_block(
        lines,
        index,
        end,
        date_tag,
        f"the release file names are {new_version} now. The old table is kept, commented, for history.",
        replacements,
    )

    # 3. Windows download step.
    index = _one_readme_line(
        lines,
        lambda line: line.strip()
        == f"1. Download `tempest-dashboard-{old_version}-windows-x64.zip`.",
        "Windows download step",
    )
    # FB Changed (20261230): use the shared README wrap helper. The old lines
    # are kept, commented, for history.
    # wrap(
    #     index,
    #     index,
    #     f"the Windows file name is {new_version} now. The old line is kept, commented, for history.",
    # )
    _wrap_readme_versioned_block(
        lines,
        index,
        index,
        date_tag,
        f"the Windows file name is {new_version} now. The old line is kept, commented, for history.",
        replacements,
    )

    # 4. Linux PC download steps.
    # FB Changed (20261230): use the shared README download steps helper. The
    # old lines are kept, commented, for history.
    # index = _one_readme_line(
    #     lines,
    #     lambda line: line.strip()
    #     == f"1. Download `tempest-dashboard-{old_version}-linux-x64.tar.gz`.",
    #     "Linux PC download step",
    # )
    # marker = f"cd tempest-dashboard-{old_version}-linux-x64"
    # flags = _active_readme_flags(lines)
    # marker_hits = [
    #     i
    #     for i, line in enumerate(lines)
    #     if i > index and flags[i] and line.strip() == marker
    # ]
    # if len(marker_hits) != 1:
    #     raise BumpError(
    #         f"Expected one active '{marker}' line in README.md, found {len(marker_hits)}."
    #     )
    # end = marker_hits[0]
    # while end < len(lines) and not lines[end].strip().startswith("```"):
    #     end += 1
    # if end >= len(lines):
    #     raise BumpError("The Linux PC code block in README.md has no closing fence.")
    # wrap(
    #     index,
    #     end,
    #     f"the Linux PC file names are {new_version} now. The old lines and code lines are kept, commented, for history.",
    # )
    _wrap_readme_platform_download(
        lines,
        old_version,
        "linux-x64",
        "Linux PC",
        date_tag,
        f"the Linux PC file names are {new_version} now. The old lines and code lines are kept, commented, for history.",
        replacements,
    )

    # 5. Raspberry Pi download steps.
    # FB Changed (20261230): use the shared README download steps helper. The
    # old lines are kept, commented, for history.
    # index = _one_readme_line(
    #     lines,
    #     lambda line: line.strip()
    #     == f"1. Download `tempest-dashboard-{old_version}-linux-arm64.tar.gz`.",
    #     "Raspberry Pi download step",
    # )
    # marker = f"cd tempest-dashboard-{old_version}-linux-arm64"
    # flags = _active_readme_flags(lines)
    # marker_hits = [
    #     i
    #     for i, line in enumerate(lines)
    #     if i > index and flags[i] and line.strip() == marker
    # ]
    # if len(marker_hits) != 1:
    #     raise BumpError(
    #         f"Expected one active '{marker}' line in README.md, found {len(marker_hits)}."
    #     )
    # end = marker_hits[0]
    # while end < len(lines) and not lines[end].strip().startswith("```"):
    #     end += 1
    # if end >= len(lines):
    #     raise BumpError(
    #         "The Raspberry Pi code block in README.md has no closing fence."
    #     )
    # wrap(
    #     index,
    #     end,
    #     f"the Raspberry Pi file names are {new_version} now. The old lines and code lines are kept, commented, for history.",
    # )
    _wrap_readme_platform_download(
        lines,
        old_version,
        "linux-arm64",
        "Raspberry Pi",
        date_tag,
        f"the Raspberry Pi file names are {new_version} now. The old lines and code lines are kept, commented, for history.",
        replacements,
    )

    # 6. Android download step (two lines).
    index = _one_readme_line(
        lines,
        lambda line: line.startswith(
            f"1. Download `tempest-dashboard-{old_version}-android.apk`"
        ),
        "Android download step",
    )
    if (
        index + 1 >= len(lines)
        or "file to the phone." not in lines[index + 1]
        or not _active_readme_flags(lines)[index + 1]
    ):
        raise BumpError("The Android download step in README.md has changed.")
    # FB Changed (20261230): use the shared README wrap helper. The old lines
    # are kept, commented, for history.
    # wrap(
    #     index,
    #     index + 1,
    #     f"the Android file name is {new_version} now. The old lines are kept, commented, for history.",
    # )
    _wrap_readme_versioned_block(
        lines,
        index,
        index + 1,
        date_tag,
        f"the Android file name is {new_version} now. The old lines are kept, commented, for history.",
        replacements,
    )

    # 7. Release title paragraph.
    index = _one_readme_line(
        lines,
        lambda line: line.startswith(
            "The GitHub release title uses the same stage, for example"
        ),
        "release title paragraph",
    )
    if (
        index + 1 >= len(lines)
        or not lines[index + 1].lstrip().startswith("**Tempest Dashboard")
        or not _active_readme_flags(lines)[index + 1]
    ):
        raise BumpError("The release title paragraph in README.md has changed.")
    # FB Changed (20261230): use the shared README wrap helper. The old lines
    # are kept, commented, for history.
    # wrap(
    #     index,
    #     index + 1,
    #     f"the release title example is {new_version} now. The old paragraph is kept, commented, for history.",
    # )
    _wrap_readme_versioned_block(
        lines,
        index,
        index + 1,
        date_tag,
        f"the release title example is {new_version} now. The old paragraph is kept, commented, for history.",
        replacements,
    )

    # 8. Tag and push code block.
    # FB Changed (20261230): use the shared README code example helper. The old
    # lines are kept, commented, for history.
    # index = _one_readme_line(
    #     lines,
    #     lambda line: f"git tag -a v{old_version} -m " in line,
    #     "tag code example",
    # )
    # open_index, end, indent = _readme_fence_block(
    #     lines, index, "tag example"
    # )
    # wrap(
    #     open_index,
    #     end,
    #     f"the tag example is {new_version} now. The old code lines are kept, commented, for history.",
    #     indent,
    # )
    _wrap_readme_code_example(
        lines,
        f"git tag -a v{old_version} -m ",
        "tag code example",
        "tag example",
        date_tag,
        f"the tag example is {new_version} now. The old code lines are kept, commented, for history.",
        replacements,
    )

    # 9. Release title line in step 6.
    index = _one_readme_line(
        lines,
        lambda line: line.strip().startswith(
            "the version and stage, for example **Tempest Dashboard"
        ),
        "step 6 release title line",
    )
    # FB Changed (20261230): use the shared README wrap and indent helpers. The
    # old lines are kept, commented, for history.
    # indent = lines[index][: len(lines[index]) - len(lines[index].lstrip())]
    # wrap(
    #     index,
    #     index,
    #     f"the release title example is {new_version} now. The old line is kept, commented, for history.",
    #     indent,
    # )
    _wrap_readme_versioned_block(
        lines,
        index,
        index,
        date_tag,
        f"the release title example is {new_version} now. The old line is kept, commented, for history.",
        replacements,
        _line_indent(lines[index]),
    )

    # 10. Forced tag and push code block.
    # FB Changed (20261230): use the shared README code example helper. The old
    # lines are kept, commented, for history.
    # index = _one_readme_line(
    #     lines,
    #     lambda line: f"git tag -f -a v{old_version} -m " in line,
    #     "forced tag code example",
    # )
    # open_index, end, indent = _readme_fence_block(
    #     lines, index, "forced tag example"
    # )
    # wrap(
    #     open_index,
    #     end,
    #     f"the forced tag example is {new_version} now. The old code lines are kept, commented, for history.",
    #     indent,
    # )
    _wrap_readme_code_example(
        lines,
        f"git tag -f -a v{old_version} -m ",
        "forced tag code example",
        "forced tag example",
        date_tag,
        f"the forced tag example is {new_version} now. The old code lines are kept, commented, for history.",
        replacements,
    )

    # 11. Immutable release paragraph.
    # FB Changed (20261230): use the shared README paragraph helper. The old
    # lines are kept, commented, for history.
    # index = _one_readme_line(
    #     lines,
    #     lambda line: line.startswith("This repository uses immutable releases."),
    #     "immutable release paragraph",
    # )
    # flags = _active_readme_flags(lines)
    # end = index
    # while end + 1 < len(lines) and flags[end + 1] and lines[end + 1].strip():
    #     end += 1
    # wrap(
    #     index,
    #     end,
    #     f"the immutable release tag and title examples are {new_version} now. The old paragraph is kept, commented, for history.",
    # )
    _wrap_readme_paragraph(
        lines,
        lambda line: line.startswith("This repository uses immutable releases."),
        "immutable release paragraph",
        date_tag,
        f"the immutable release tag and title examples are {new_version} now. The old paragraph is kept, commented, for history.",
        replacements,
    )

    # 12. Finish release paragraph.
    # FB Changed (20261230): use the shared README paragraph helper. The old
    # lines are kept, commented, for history.
    # index = _one_readme_line(
    #     lines,
    #     lambda line: line.startswith(
    #         "If a post-release job fails after the release is published, start the manual"
    #     ),
    #     "finish release paragraph",
    # )
    # flags = _active_readme_flags(lines)
    # end = index
    # while end + 1 < len(lines) and flags[end + 1] and lines[end + 1].strip():
    #     end += 1
    # wrap(
    #     index,
    #     end,
    #     f"the finish release tag example is {new_version} now. The old paragraph is kept, commented, for history.",
    # )
    _wrap_readme_paragraph(
        lines,
        lambda line: line.startswith(
            "If a post-release job fails after the release is published, start the manual"
        ),
        "finish release paragraph",
        date_tag,
        f"the finish release tag example is {new_version} now. The old paragraph is kept, commented, for history.",
        replacements,
    )

    # 13. Finish release workflow code block.
    # FB Changed (20261230): use the shared README code example helper. The old
    # lines are kept, commented, for history.
    # index = _one_readme_line(
    #     lines,
    #     lambda line: f"gh workflow run finish-release.yml --ref main -f tag=v{old_version}"
    #     in line,
    #     "finish release workflow example",
    # )
    # open_index, end, indent = _readme_fence_block(
    #     lines, index, "finish release workflow example"
    # )
    # wrap(
    #     open_index,
    #     end,
    #     f"the finish release workflow example is {new_version} now. The old code lines are kept, commented, for history.",
    #     indent,
    # )
    _wrap_readme_code_example(
        lines,
        f"gh workflow run finish-release.yml --ref main -f tag=v{old_version}",
        "finish release workflow example",
        "finish release workflow example",
        date_tag,
        f"the finish release workflow example is {new_version} now. The old code lines are kept, commented, for history.",
        replacements,
    )

    # 14. Check release tag example in the Checks list. The old bullet goes
    # into a history comment before the clean active list, so Markdown still
    # renders one list.
    anchor = _one_readme_line(
        lines,
        lambda line: f"the published tag, for example `v{old_version}` or `pi-image-release-<date>-{old_version}`."
        in line,
        "Check release tag bullet",
    )
    flags = _active_readme_flags(lines)
    start = anchor
    # FB Changed (20261231): stop the backward scan at the start of the
    # check-release bullet, so only that bullet goes into the history comment
    # and not the whole Checks list. Require a list marker above the tag line,
    # so a reflowed bullet fails with a clear error. The old loop is kept,
    # commented, for history.
    # while (
    #     start > 0
    #     and flags[start - 1]
    #     and (
    #         lines[start - 1].startswith("  ")
    #         or lines[start - 1].startswith("- ")
    #     )
    # ):
    #     start -= 1
    if not markdown_checks.LIST_RE.match(lines[start]):
        while (
            start > 0
            and flags[start - 1]
            and lines[start - 1].startswith("  ")
        ):
            start -= 1
        if (
            start == 0
            or not flags[start - 1]
            or not markdown_checks.LIST_RE.match(lines[start - 1])
        ):
            raise BumpError(
                "The Check release tag bullet in README.md has no list marker."
            )
        start -= 1
    end = anchor
    while (
        end + 1 < len(lines)
        and flags[end + 1]
        and lines[end + 1].startswith("  ")
    ):
        end += 1
    old_bullet = lines[start : end + 1]
    # FB Changed (20261230): use the shared line replacement helper here. The
    # old line is kept, commented, for history.
    # new_bullet = [transform(line) for line in old_bullet]
    new_bullet = [
        _replace_readme_version(line, replacements) for line in old_bullet
    ]
    lines[start : end + 1] = new_bullet
    list_note_hits = [
        i
        for i, line in enumerate(lines)
        if "added the active Checks bullets in one clean list" in line
    ]
    if len(list_note_hits) != 1:
        raise BumpError(
            "Expected one active Checks list note in README.md, "
            f"found {len(list_note_hits)}."
        )
    note_index = list_note_hits[0]
    lines[note_index:note_index] = [
        f"<!-- FB Changed ({date_tag}): the check release tag example is {new_version} now. The old bullet is kept, commented, for history.",
        *old_bullet,
        "-->",
        "",
    ]

    updated = "\n".join(lines)
    flags = _active_readme_flags(lines)
    leftover = [
        str(i + 1)
        for i, line in enumerate(lines)
        if flags[i] and old_version in line
    ]
    if leftover:
        raise BumpError(
            f"README.md still has {old_version} on active line(s): {', '.join(leftover)}."
        )
    try:
        splits = markdown_checks.comment_split_lines(updated)
    except AssertionError as exc:
        raise BumpError(f"README.md Markdown check failed: {exc}") from exc
    if splits:
        raise BumpError(
            "README.md history comments split a list or paragraph at line(s): "
            + ", ".join(str(line) for line in splits)
        )
    _write_normalized(path, updated, newline)


def _update_app_info_test(
    repo: Path, date_tag: str, old_version: str, new_version: str
) -> None:
    """Update the fixed version expectations in test/app_info_test.dart.

    FB Changed (20261230): added this updater for the current and next version
    checks and the label expectations.
    """
    path = repo / "test/app_info_test.dart"
    text, newline = _read_normalized(path)
    lines = text.split("\n")
    old_label = version_label(old_version)
    new_label = version_label(new_version)
    old_next = next_patch(old_version)
    new_next = next_patch(new_version)
    specs = [
        (
            f"expect(appVersion, '{old_version}');",
            f"expect(appVersion, '{new_version}');",
            "appVersion expectation",
            f"the app version is {new_version} now. The old line is kept, commented, for history.",
        ),
        (
            f"expect(appVersionWithStage, '{old_label}');",
            f"expect(appVersionWithStage, '{new_label}');",
            "appVersionWithStage expectation",
            f"the app version is {new_version} now, so the version label changes. The old line is kept, commented, for history.",
        ),
        (
            f"expect(appVersionTooltip, 'Tempest Dashboard {old_label}');",
            f"expect(appVersionTooltip, 'Tempest Dashboard {new_label}');",
            "appVersionTooltip expectation",
            f"the app version is {new_version} now, so the tooltip changes. The old line is kept, commented, for history.",
        ),
        (
            f"expect(find.text('{old_label}'), findsOneWidget);",
            f"expect(find.text('{new_label}'), findsOneWidget);",
            "top bar label expectation",
            f"the app version is {new_version} now, so the top bar label changes. The old line is kept, commented, for history.",
        ),
        (
            f"expect(isNewerVersion('{old_version}'), isFalse);",
            f"expect(isNewerVersion('{new_version}'), isFalse);",
            "current version isNewerVersion expectation",
            f"the app version is {new_version} now. The old line is kept, commented, for history.",
        ),
        (
            f"expect(isNewerVersion('{old_next}'), isTrue);",
            f"expect(isNewerVersion('{new_next}'), isTrue);",
            "next version isNewerVersion expectation",
            f"the app version is {new_version} now, so the next patch is {new_next}. The old line is kept, commented, for history.",
        ),
    ]
    for old_line, new_line, what, reason in specs:
        _wrap_dart_line(
            lines,
            (lambda line, expected=old_line: line == expected),
            what,
            date_tag,
            reason,
            new_line,
            "test/app_info_test.dart",
        )
    # FB Changed (20261230): a generic fixed update check can equal the new
    # version, for example the 1.0.1 check when the new version is 1.0.1. It is
    # not an update any more, so it is kept, commented, for history.
    conflicts: list[tuple[int, str]] = []
    for i, line in enumerate(lines):
        if line.lstrip().startswith("//"):
            continue
        match = re.fullmatch(r"expect\(isNewerVersion\('([^']+)'\), isTrue\);", line.strip())
        if not match:
            continue
        raw = match.group(1)
        base = raw[1:] if raw.startswith("v") else raw
        base = base.split("+", 1)[0]
        if base == new_version:
            conflicts.append((i, line))
    for i, old_line in reversed(conflicts):
        indent = old_line[: len(old_line) - len(old_line.lstrip())]
        lines[i : i + 1] = [
            f"{indent}// FB Changed ({date_tag}): the app version is {new_version} now, so this fixed update check is out of date. The old line is kept, commented, for history.",
            f"{indent}// {old_line.strip()}",
        ]
    _write_normalized(path, "\n".join(lines), newline)


def _resolve_flutter(flutter: str | None) -> str:
    """Find the Flutter command before any file change.

    FB Changed (20261230): added this check so a missing Flutter tool stops the
    bump before the files change.
    """
    candidates: list[str] = []
    if flutter:
        candidates.append(flutter)
    env_flutter = os.environ.get("FLUTTER", "").strip()
    if env_flutter:
        candidates.append(env_flutter)
    if os.name == "nt":
        which = shutil.which("flutter.bat") or shutil.which("flutter")
    else:
        which = shutil.which("flutter")
    if which:
        candidates.append(which)
    for candidate in candidates:
        if shutil.which(candidate) or Path(candidate).is_file():
            return candidate
    raise BumpError(
        "Flutter was not found. Add flutter to PATH, set FLUTTER, or use "
        "--flutter. Use --skip-check to skip test/version_consistency_test.dart."
    )


def _run_version_check(repo: Path, flutter: str) -> None:
    """Run test/version_consistency_test.dart and report a clear error.

    FB Changed (20261230): added the check after the file updates.
    """
    command = [flutter, "test", "--no-pub", "test/version_consistency_test.dart"]
    if os.name == "nt" and flutter.lower().endswith((".bat", ".cmd")):
        command = ["cmd.exe", "/c", *command]
    try:
        result = subprocess.run(
            command,
            cwd=str(repo),
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=600,
        )
    except TimeoutExpired as exc:
        raise BumpError("The Flutter version check timed out.") from exc
    except OSError as exc:
        raise BumpError(f"Cannot run Flutter: {exc}") from exc
    if result.returncode != 0:
        detail = (result.stderr or result.stdout or "").strip()
        if len(detail) > 1200:
            detail = detail[-1200:]
        raise BumpError(
            "test/version_consistency_test.dart failed after the bump: " + detail
        )
    print("Flutter version consistency test passed.")


def _backup(repo: Path) -> dict[Path, bytes]:
    """Read the target files before an update, for rollback.

    FB Changed (20261230): added this backup step for an atomic bump.
    """
    backups: dict[Path, bytes] = {}
    for name in TARGET_FILES:
        path = repo / name
        try:
            backups[path] = path.read_bytes()
        except OSError as exc:
            raise BumpError(f"Cannot read {path}: {exc}") from exc
    return backups


def _restore(backups: dict[Path, bytes]) -> list[str]:
    """Restore the target files after a failed bump.

    FB Changed (20261230): added this rollback helper. It reports every file
    that could not be restored.
    """
    errors: list[str] = []
    for path, data in backups.items():
        try:
            path.write_bytes(data)
        except OSError as exc:
            errors.append(f"{path}: {exc}")
    return errors


def bump_version(
    repo: Path,
    new_version: str,
    new_build: str,
    new_date: str,
    notes: list[str],
    skip_check: bool = False,
    flutter: str | None = None,
) -> list[str]:
    """Update all release files for a new version and build.

    FB Changed (20261230): added the main helper. It validates the current
    files and the new values, backs up the target files, applies every update
    and restores all files if any step or the Flutter check fails.
    """
    repo = Path(repo)
    current = read_current(repo)
    build, date = _validate_inputs(
        current, new_version, new_build, new_date, notes
    )
    flutter_command = None
    if not skip_check:
        flutter_command = _resolve_flutter(flutter)
    backups = _backup(repo)
    date_tag = date.replace("-", "")
    try:
        _update_pubspec(repo, date_tag, current, new_version, build)
        _update_app_info(repo, date_tag, current, new_version, build, date)
        _update_runner(repo, date_tag, current, new_version)
        _update_changelog(repo, date_tag, new_version, date, notes)
        _update_seed(repo, date_tag, current, new_version)
        _update_readme(repo, date_tag, current["version"], new_version)
        _update_app_info_test(repo, date_tag, current["version"], new_version)
        if not skip_check and flutter_command:
            _run_version_check(repo, flutter_command)
    except BaseException as exc:
        restore_errors = _restore(backups)
        if restore_errors:
            raise BumpError(
                "The bump failed and some files could not be restored: "
                + "; ".join(restore_errors)
            ) from exc
        raise
    return list(TARGET_FILES)


def _read_notes_file(path: Path) -> list[str]:
    """Read one changelog note per line from a text file.

    FB Changed (20261230): added this input option for longer release notes.
    """
    try:
        text = path.read_text(encoding="utf-8")
    except (OSError, UnicodeError) as exc:
        raise BumpError(f"Cannot read the notes file {path}: {exc}") from exc
    notes: list[str] = []
    for line in text.splitlines():
        stripped = line.strip()
        if stripped and not stripped.startswith("#"):
            notes.append(stripped)
    return notes


def main(argv: list[str] | None = None) -> int:
    """Parse arguments, run the bump and report errors clearly.

    FB Changed (20261230): added the command line entry point.
    """
    parser = argparse.ArgumentParser(
        description=(
            "Bump the Tempest Dashboard version in every release file. "
            "Old lines are kept as comments with FB Changed notes."
        )
    )
    parser.add_argument("--version", required=True, help="New version, for example 0.8.8.")
    parser.add_argument("--build", required=True, help="New build number, for example 34.")
    parser.add_argument(
        "--date",
        default=datetime.date.today().isoformat(),
        help="Release date in YYYY-MM-DD form. Default: today.",
    )
    parser.add_argument(
        "--note",
        action="append",
        default=[],
        help="One changelog note. Repeat the option for more notes.",
    )
    parser.add_argument(
        "--notes-file",
        type=Path,
        default=None,
        help=(
            "Text file with one changelog note per line. Blank lines and lines "
            "that start with # are skipped."
        ),
    )
    parser.add_argument(
        "--repo",
        type=Path,
        default=Path.cwd(),
        help="Folder of the repository. Default: the current folder.",
    )
    parser.add_argument(
        "--flutter",
        default=None,
        help="Path to the Flutter command. Default: find flutter on PATH or FLUTTER.",
    )
    parser.add_argument(
        "--skip-check",
        action="store_true",
        help="Do not run test/version_consistency_test.dart after the bump.",
    )
    args = parser.parse_args(argv)
    try:
        notes = list(args.note)
        if args.notes_file is not None:
            notes.extend(_read_notes_file(args.notes_file))
        repo = Path(args.repo)
        changed = bump_version(
            repo,
            args.version.strip(),
            args.build.strip(),
            args.date.strip(),
            notes,
            skip_check=args.skip_check,
            flutter=args.flutter,
        )
    except BumpError as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1
    except Exception as exc:
        print(f"Error: the version bump failed: {exc}", file=sys.stderr)
        return 1
    print(
        f"Bumped to {args.version.strip()}+{args.build.strip()} "
        f"on {args.date.strip()}."
    )
    print("Updated: " + ", ".join(changed) + ".")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
