#!/usr/bin/env python3
# FB Changed (20261223): added this release helper. It updates the release
# values shown on the GitHub Pages help site: the app version, the version
# label with the release stage, and the current Raspberry Pi image release.
# The release workflows copy docs/ to the github_pages branch and run this
# helper, so the help pages, download names and Pi image link stay current.
# Every file or validation error stops the step with a clear message.
# FB Changed (20261226): this helper also updates the Pi image tag and date in
# the main seed docs/_data/release.yml file after each Pi image release.

"""Update the release values in the GitHub Pages _data/release.yml file."""

from __future__ import annotations

import argparse
import datetime
import re
import sys
from pathlib import Path
# FB Changed (20261225): the shared GitHub Pages publish helper needs JSON, the
# environment, file copy, git and the GitHub API. The old import lines are kept
# above, unchanged.
import json
import os
import shutil
import subprocess
import urllib.error
import urllib.request
# FB Changed (20261230): the docs sync uses the shared Markdown table check.
import markdown_checks
# FB Changed (20261230): the release stage and label rules come from the shared
# version helper, so tool/bump_version.py uses the same rule.
import version_rules

# FB Changed (20261223): each release value that is written to release.yml.
RELEASE_KEYS = ("version", "version_label", "pi_image_tag", "pi_image_date")

# FB Changed (20261223): a release tag looks like v0.6.1 or v0.6.1-beta.
TAG_RE = re.compile(r"^v(\d+)\.(\d+)\.(\d+)(?:-[A-Za-z0-9._-]+)?$")

# FB Changed (20261223): a Raspberry Pi image release tag.
# PI_TAG_RE = re.compile(r"^pi-image-release-([A-Za-z0-9][A-Za-z0-9._-]*)$")
# FB Changed (20261223): the tag may have a suffix after the date, so a second
# image release on the same day gets a unique tag. The shown date is the date
# part of the tag.
PI_TAG_RE = re.compile(
    r"^pi-image-release-(\d{4}-\d{2}-\d{2})(?:-[A-Za-z0-9][A-Za-z0-9._-]*)?$"
)

# FB Changed (20261223): an active release value line in release.yml.
VALUE_RE = re.compile(r'^(version|version_label|pi_image_tag|pi_image_date):\s*"([^"]*)"\s*$')


class UpdateError(Exception):
    """Raised when the release values cannot be read or updated."""


def stage_for(major: int, minor: int) -> str:
    """Return the release stage used in the app title and release title.

    FB Changed (20261223): this matches the stage rule in release.yml.
    """
    # FB Changed (20261230): moved the stage rule to tool/version_rules.py so
    # tool/bump_version.py uses the same rule. The old lines are kept,
    # commented, for history.
    # if major == 0:
    #     return "Alpha" if minor < 5 else "Beta"
    # return ""
    return version_rules.stage_for_parts(major, minor)


def parse_version_tag(tag: str) -> tuple[str, str]:
    """Return the app version and its display label from a release tag."""
    match = TAG_RE.fullmatch(tag)
    if not match:
        raise UpdateError(
            f"The tag '{tag}' must look like v<major>.<minor>.<patch>, "
            "with an optional suffix after a hyphen."
        )
    major = int(match.group(1))
    minor = int(match.group(2))
    patch = int(match.group(3))
    version = f"{major}.{minor}.{patch}"
    # FB Changed (20261230): use the shared label rule. The old lines are kept,
    # commented, for history.
    # stage = stage_for(major, minor)
    # label = f"v{version} {stage}" if stage else f"v{version}"
    label = version_rules.version_label(version)
    return version, label


def parse_pi_tag(tag: str) -> tuple[str, str]:
    """Return the Pi image tag and its display date from a release tag."""
    match = PI_TAG_RE.fullmatch(tag)
    if not match:
        # FB Changed (20261223): the tag may carry a suffix after the date.
        # The old lines are kept, commented, for history.
        # raise UpdateError(
        #     f"The Raspberry Pi image tag '{tag}' must look like "
        #     "pi-image-release-<date>."
        # )
        raise UpdateError(
            f"The Raspberry Pi image tag '{tag}' must look like "
            "pi-image-release-<date> or pi-image-release-<date>-<suffix>."
        )
    return tag, match.group(1)


def read_release_values(path: Path) -> dict[str, str]:
    """Read the active quoted values from release.yml."""
    if not path.exists():
        return {}
    try:
        text = path.read_text(encoding="utf-8")
    except (OSError, UnicodeError) as exc:
        raise UpdateError(f"Cannot read {path}: {exc}") from exc
    values: dict[str, str] = {}
    for line in text.splitlines():
        match = VALUE_RE.fullmatch(line)
        if match:
            values[match.group(1)] = match.group(2)
    return values


def yaml_quote(value: str) -> str:
    """Quote a scalar for the small release.yml file."""
    # FB Changed (20261223): values are checked by the tag patterns, and this
    # escape keeps the YAML valid if a value ever has a quote or backslash.
    return value.replace("\\", "\\\\").replace('"', '\\"')


def write_release_values(path: Path, values: dict[str, str]) -> None:
    """Write release.yml and keep the old active lines as history comments."""
    lines: list[str] = []
    if path.exists():
        try:
            old_lines = path.read_text(encoding="utf-8").splitlines()
        except (OSError, UnicodeError) as exc:
            raise UpdateError(f"Cannot read {path}: {exc}") from exc
        for line in old_lines:
            if VALUE_RE.fullmatch(line):
                lines.append(f"# {line}")
            else:
                lines.append(line)

    today = datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%d")
    lines.append(
        f"# FB Changed ({today}): set the GitHub Pages release values for "
        f"{values['version_label']} and {values['pi_image_tag']}. Any old value "
        "lines are kept, commented, for history."
    )
    for key in RELEASE_KEYS:
        lines.append(f'{key}: "{yaml_quote(values[key])}"')

    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.open("w", encoding="utf-8", newline="\n") as handle:
            handle.write("\n".join(lines) + "\n")
    except OSError as exc:
        raise UpdateError(f"Cannot write {path}: {exc}") from exc


def update(pages_dir: Path, tag: str, pi_image_tag: str) -> bool:
    """Update release.yml under pages_dir. Return True when the file changed."""
    if not pages_dir.is_dir():
        raise UpdateError(f"The GitHub Pages folder does not exist: {pages_dir}")
    release_file = pages_dir / "_data" / "release.yml"
    if not release_file.parent.is_dir():
        raise UpdateError(
            f"The GitHub Pages data folder does not exist: {release_file.parent}. "
            "Copy docs/ to the github_pages branch first."
        )

    old_values = read_release_values(release_file)
    new_values = dict(old_values)

    if tag:
        version, version_label = parse_version_tag(tag)
        new_values["version"] = version
        new_values["version_label"] = version_label

    if pi_image_tag:
        parsed_tag, parsed_date = parse_pi_tag(pi_image_tag)
        new_values["pi_image_tag"] = parsed_tag
        new_values["pi_image_date"] = parsed_date

    missing = [key for key in RELEASE_KEYS if not new_values.get(key)]
    if missing:
        raise UpdateError(
            "Missing release values: "
            + ", ".join(missing)
            + ". Pass --tag and --pi-image-tag, or keep the current values in "
            "release.yml."
        )

    current_values = {key: new_values[key] for key in RELEASE_KEYS}
    if old_values == current_values:
        print("The GitHub Pages release values are already current.")
        return False

    write_release_values(release_file, current_values)
    print(
        "Updated "
        f"{release_file}: version={current_values['version']}, "
        f"version_label={current_values['version_label']}, "
        f"pi_image_tag={current_values['pi_image_tag']}."
    )
    return True


# FB Changed (20261226): added this seed update function. After a Pi image
# release, the seed docs/_data/release.yml on main must show the same image tag
# and date as the live GitHub Pages file. This function changes only the Pi
# image lines and keeps the old lines as comments. The update() function above
# stays for the github_pages branch.
def update_seed_pi_release(seed_file: Path, pi_image_tag: str) -> bool:
    """Update the Pi image tag and date in a seed release.yml file.

    FB Changed (20261226): the app version lines are not changed. The old Pi
    image lines are kept, commented, for history. Return True when the file
    changed.
    """
    tag_text = pi_image_tag.strip()
    if not tag_text:
        raise UpdateError("Pass --pi-image-tag with --seed-file.")
    if not seed_file.is_file():
        raise UpdateError(f"The seed release file does not exist: {seed_file}")
    old_values = read_release_values(seed_file)
    missing = [
        key
        for key in ("version", "version_label", "pi_image_tag", "pi_image_date")
        if not old_values.get(key)
    ]
    if missing:
        raise UpdateError(
            f"{seed_file}: missing active release values: " + ", ".join(missing)
        )
    parsed_tag, parsed_date = parse_pi_tag(tag_text)
    if (
        old_values.get("pi_image_tag") == parsed_tag
        and old_values.get("pi_image_date") == parsed_date
    ):
        print(f"The seed Pi image values are already current: {parsed_tag}.")
        return False
    try:
        old_lines = seed_file.read_text(encoding="utf-8").splitlines()
    except (OSError, UnicodeError) as exc:
        raise UpdateError(f"Cannot read {seed_file}: {exc}") from exc
    new_lines: list[str] = []
    commented = 0
    for line in old_lines:
        match = VALUE_RE.fullmatch(line)
        if match and match.group(1) in ("pi_image_tag", "pi_image_date"):
            new_lines.append(f"# {line}")
            commented += 1
        else:
            new_lines.append(line)
    if commented != 2:
        raise UpdateError(
            f"{seed_file}: expected one active pi_image_tag line and one "
            f"active pi_image_date line, found {commented}."
        )
    today = datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%d")
    new_lines.extend(
        [
            f"# FB Changed ({today}): the seed Pi image values point at the new image release, {parsed_tag}. The old lines are kept, commented, for history.",
            f'pi_image_tag: "{yaml_quote(parsed_tag)}"',
            f'pi_image_date: "{yaml_quote(parsed_date)}"',
        ]
    )
    try:
        with seed_file.open("w", encoding="utf-8", newline="\n") as handle:
            handle.write("\n".join(new_lines) + "\n")
    except OSError as exc:
        raise UpdateError(f"Cannot write {seed_file}: {exc}") from exc
    print(
        f"Updated {seed_file}: pi_image_tag={parsed_tag}, "
        f"pi_image_date={parsed_date}."
    )
    return True


# FB Changed (20261225): the release, SD image and sync workflows each had
# their own copy of the GitHub Pages publish steps (copy docs, seed and update
# _data/release.yml, commit and push). This helper now owns the whole publish,
# so the three workflows call one script and their steps cannot drift apart.

# FB Changed (20261225): top-level folders in docs/ that are never copied.
DOCS_SKIP_DIRS = {".git"}
# FB Changed (20261225): the live release data on the pages branch is kept.
RELEASE_DATA_PATH = "_data/release.yml"
# FB Changed (20261225): the GitHub owner/name form used in the API link.
GITHUB_REPO_RE = re.compile(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$")
# FB Changed (20261225): a safe git branch name for the push step.
BRANCH_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._/-]*$")
# FB Changed (20261225): the version line in pubspec.yaml, for example
# version: 0.7.3+24. The build number after + is not part of the release tag.
PUBSPEC_VERSION_RE = re.compile(
    r"^version:\s*(\d+\.\d+\.\d+)(?:\+\d+)?\s*$", re.MULTILINE
)


# FB Changed (20261230): added this check before the docs copy. A docs table
# with an HTML comment directly before it shows as plain text on the site, so
# the publish step stops before it copies a broken help page.
def validate_docs_markdown(docs_dir: Path) -> None:
    """Raise UpdateError if a docs Markdown table follows a comment directly."""
    if not docs_dir.is_dir():
        raise UpdateError(f"The help folder does not exist: {docs_dir}")
    docs_root = docs_dir.resolve()
    problems: list[str] = []
    try:
        for path in sorted(docs_root.rglob("*.md")):
            text = path.read_text(encoding="utf-8")
            relative = path.relative_to(docs_root).as_posix()
            for line_number in markdown_checks.comment_before_table_lines(text):
                problems.append(f"{relative}:{line_number}")
    except (OSError, UnicodeError) as exc:
        raise UpdateError(f"Cannot check the help Markdown: {exc}") from exc
    if problems:
        raise UpdateError(
            "Add a blank line between the HTML comment and the table row in: "
            + ", ".join(problems)
        )


def sync_docs(docs_dir: Path, pages_dir: Path) -> None:
    """Copy docs/ to the pages folder, like rsync -a --delete.

    FB Changed (20261225): the helper keeps the pages .git folder and the live
    _data/release.yml file. It seeds release.yml from docs/ only when the pages
    branch does not have one yet, and removes help files that are gone from
    docs/. Any copy error stops the publish with a clear message.
    """
    if not docs_dir.is_dir():
        raise UpdateError(f"The help folder does not exist: {docs_dir}")
    if not pages_dir.is_dir():
        raise UpdateError(f"The GitHub Pages folder does not exist: {pages_dir}")
    docs_root = docs_dir.resolve()
    pages_root = pages_dir.resolve()
    # FB Changed (20261225): never let a wrong path copy a folder into itself.
    if (
        pages_root == docs_root
        or docs_root in pages_root.parents
        or pages_root in docs_root.parents
    ):
        raise UpdateError(
            "The help folder and the GitHub Pages folder must be separate folders."
        )
    # FB Changed (20261230): stop before any copy or delete if a docs Markdown
    # table follows an HTML comment directly.
    validate_docs_markdown(docs_root)

    seed = docs_root / RELEASE_DATA_PATH
    release_file = pages_root / RELEASE_DATA_PATH
    try:
        if not release_file.exists():
            if not seed.is_file():
                raise UpdateError(
                    f"The GitHub Pages release seed is missing: {seed}"
                )
            release_file.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(seed, release_file)
    except OSError as exc:
        raise UpdateError(f"Cannot seed {release_file}: {exc}") from exc

    wanted: set[str] = set()
    copied = 0
    try:
        for source in sorted(docs_root.rglob("*")):
            rel = source.relative_to(docs_root)
            if rel.parts and rel.parts[0] in DOCS_SKIP_DIRS:
                continue
            rel_text = rel.as_posix()
            if rel_text == RELEASE_DATA_PATH:
                continue
            target = pages_root / rel
            if source.is_dir():
                target.mkdir(parents=True, exist_ok=True)
                continue
            if source.is_file():
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(source, target)
                wanted.add(rel_text)
                copied += 1
    except OSError as exc:
        raise UpdateError(f"Cannot copy the help pages: {exc}") from exc

    removed = 0
    try:
        for current, dirs, files in os.walk(pages_root, topdown=False):
            current_path = Path(current)
            rel_dir = current_path.relative_to(pages_root)
            if rel_dir.parts and rel_dir.parts[0] in DOCS_SKIP_DIRS:
                continue
            for name in files:
                path = current_path / name
                rel = path.relative_to(pages_root).as_posix()
                if rel == ".git" or rel.startswith(".git/"):
                    continue
                if rel == RELEASE_DATA_PATH:
                    continue
                if rel not in wanted:
                    path.unlink()
                    removed += 1
            for name in dirs:
                path = current_path / name
                rel = path.relative_to(pages_root)
                if rel.parts and rel.parts[0] in DOCS_SKIP_DIRS:
                    continue
                if path.is_dir():
                    try:
                        path.rmdir()
                    except OSError:
                        # FB Changed (20261225): a folder that still holds a
                        # kept file, such as _data/release.yml, stays.
                        pass
    except OSError as exc:
        raise UpdateError(f"Cannot remove stale help files: {exc}") from exc
    print(
        f"Copied {copied} help file(s) from {docs_root} to {pages_root} "
        f"and removed {removed} stale file(s)."
    )


def read_pubspec_tag(path: Path) -> str:
    """Return v<version> from a pubspec.yaml file.

    FB Changed (20261225): the sync workflow used to read the version with a
    shell pipeline. The shared script reads it in one place now.
    """
    try:
        text = path.read_text(encoding="utf-8")
    except (OSError, UnicodeError) as exc:
        raise UpdateError(f"Cannot read {path}: {exc}") from exc
    match = PUBSPEC_VERSION_RE.search(text)
    if not match:
        raise UpdateError(f"No version line in {path}.")
    return f"v{match.group(1)}"


def latest_pi_image_tag() -> str:
    """Return the newest pi-image-release-* tag from the GitHub API.

    FB Changed (20261225): the release workflow used a gh api pipeline for
    this. The shared script does the lookup, validates the repository name,
    uses the token from the environment and gives a clear error on failure.
    """
    repo = os.environ.get("GITHUB_REPOSITORY", "").strip()
    if not GITHUB_REPO_RE.fullmatch(repo):
        raise UpdateError("GITHUB_REPOSITORY is not set to owner/name.")
    token = os.environ.get("GH_TOKEN", "").strip()
    if not token:
        token = os.environ.get("GITHUB_TOKEN", "").strip()
    url = f"https://api.github.com/repos/{repo}/releases?per_page=100"
    headers = {
        "Accept": "application/vnd.github+json",
        "X-GitHub-Api-Version": "2022-11-28",
        "User-Agent": "tempest-dashboard-pages",
    }
    if token:
        headers["Authorization"] = f"Bearer {token}"
    request = urllib.request.Request(url, headers=headers)
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            data = json.loads(response.read().decode("utf-8"))
    except (urllib.error.URLError, OSError, UnicodeError, ValueError) as exc:
        raise UpdateError(f"Cannot read the GitHub releases: {exc}") from exc
    if not isinstance(data, list):
        raise UpdateError("The GitHub releases answer is not a list.")
    for release in data:
        if isinstance(release, dict):
            name = release.get("tag_name")
            if isinstance(name, str) and name.startswith("pi-image-release-"):
                return name
    print("No Raspberry Pi image release was found. The current image link is kept.")
    return ""


def _git(pages_dir: Path, args: list[str], check: bool = True) -> str:
    """Run git in the pages folder and return its standard output.

    FB Changed (20261225): one place for the git calls of the publish step,
    with captured errors and no shell, so a bad path or branch cannot inject
    a command.
    """
    try:
        result = subprocess.run(
            ["git", *args],
            cwd=str(pages_dir),
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
    except OSError as exc:
        raise UpdateError(f"Cannot run git: {exc}") from exc
    if check and result.returncode != 0:
        detail = (result.stderr or result.stdout or "").strip()
        raise UpdateError(f"git {' '.join(args)} failed: {detail}")
    return result.stdout


def commit_and_push(
    pages_dir: Path, message: str, branch: str, skip_push: bool
) -> bool:
    """Commit the pages changes, rebase on the branch tip and push.

    FB Changed (20261225): this replaces the three copied commit and push
    blocks in the workflows. It exits cleanly when the branch is current.
    """
    if not pages_dir.is_dir():
        raise UpdateError(f"The GitHub Pages folder does not exist: {pages_dir}")
    if not _git(pages_dir, ["status", "--porcelain"]).strip():
        print("The GitHub Pages branch is already current.")
        return False
    if not _git(pages_dir, ["config", "user.name"], check=False).strip():
        _git(pages_dir, ["config", "user.name", "github-actions[bot]"])
    if not _git(pages_dir, ["config", "user.email"], check=False).strip():
        _git(
            pages_dir,
            ["config", "user.email", "41898282+github-actions[bot]@users.noreply.github.com"],
        )
    _git(pages_dir, ["add", "-A"])
    _git(pages_dir, ["commit", "-m", message or "Update GitHub Pages"])
    if not skip_push:
        if not BRANCH_RE.fullmatch(branch):
            raise UpdateError(f"The branch name '{branch}' is not valid.")
        # FB Changed (20261225): rebase on the branch tip first, so a sync
        # push from another job does not make this push fail.
        _git(pages_dir, ["pull", "--rebase", "origin", branch])
        _git(pages_dir, ["push", "origin", f"HEAD:{branch}"])
        print(f"Committed and pushed the GitHub Pages update: {message}")
    else:
        print(f"Committed the GitHub Pages update: {message}")
    return True


def publish(
    pages_dir: Path,
    docs_dir: Path,
    pubspec: Path,
    tag: str,
    pi_image_tag: str,
    use_latest_pi_tag: bool,
    commit_message: str,
    branch: str,
    skip_push: bool,
    skip_sync: bool,
) -> None:
    """Run the whole GitHub Pages publish in one shared place.

    FB Changed (20261225): copy docs/, update _data/release.yml and commit and
    push the branch. The workflows call this with flags only.
    """
    tag_from_cli = bool(tag.strip())
    if use_latest_pi_tag:
        if pi_image_tag.strip():
            raise UpdateError(
                "Use --pi-image-tag or --latest-pi-image-tag, not both."
            )
        pi_image_tag = latest_pi_image_tag()
    if not tag_from_cli:
        tag = read_pubspec_tag(pubspec)
    if not skip_sync:
        sync_docs(docs_dir, pages_dir)
    update(pages_dir, tag.strip(), pi_image_tag.strip())
    message = commit_message.strip()
    if not message:
        if tag_from_cli:
            version, _ = parse_version_tag(tag.strip())
            message = f"Update GitHub Pages for Tempest Dashboard {version}"
        elif pi_image_tag.strip():
            message = (
                "Update GitHub Pages Pi image release to "
                f"{pi_image_tag.strip()}"
            )
        else:
            message = "Sync GitHub Pages with main"
    commit_and_push(pages_dir, message, branch, skip_push)


def main(argv: list[str] | None = None) -> int:
    """Parse arguments and run the update with top-level error handling."""
    parser = argparse.ArgumentParser(
        # FB Changed (20261226): the script also updates the main seed release
        # file now. The old description line is kept, commented, for history.
        # description="Update the release values in the GitHub Pages help site.",
        description=(
            "Update the release values in the GitHub Pages help site or the "
            "main seed release file."
        ),
    )
    # FB Changed (20261226): --pages-dir is optional now, because --seed-file
    # updates only the seed release file on main. The old argument lines are
    # kept, commented, for history.
    # parser.add_argument(
    #     "--pages-dir",
    #     type=Path,
    #     required=True,
    #     help="Folder with the checked out github_pages branch files.",
    # )
    parser.add_argument(
        "--pages-dir",
        type=Path,
        default=None,
        help=(
            "Folder with the checked out github_pages branch files. Required "
            "unless --seed-file is used."
        ),
    )
    # FB Changed (20261226): added this option to keep the seed
    # docs/_data/release.yml on main current after each Pi image release.
    parser.add_argument(
        "--seed-file",
        type=Path,
        default=None,
        help=(
            "Seed docs/_data/release.yml file. Update only its Pi image tag and "
            "date, then exit without copying docs or touching github_pages."
        ),
    )
    parser.add_argument(
        "--tag",
        default="",
        help="App release tag, for example v0.6.1. Omit to keep the current version.",
    )
    parser.add_argument(
        "--pi-image-tag",
        default="",
        # FB Changed (20261223): show a tag with a suffix after the date too.
        # The old lines are kept, commented, for history.
        # help=(
        #     "Raspberry Pi image release tag, for example "
        #     "pi-image-release-2026-12-20. Omit to keep the current image link."
        # ),
        help=(
            "Raspberry Pi image release tag, for example "
            "pi-image-release-2026-12-20 or pi-image-release-2026-12-20-2. "
            "Omit to keep the current image link."
        ),
    )
    # FB Changed (20261225): the shared publish script takes the folder, tag
    # and git options the three workflows used to repeat. The old comment
    # above the options stays; these options are new below it.
    parser.add_argument(
        "--repo-dir",
        type=Path,
        default=Path("."),
        help="Folder with the repository files. Default is the current folder.",
    )
    parser.add_argument(
        "--docs-dir",
        type=Path,
        default=None,
        help="Help source folder. Default is docs under --repo-dir.",
    )
    parser.add_argument(
        "--pubspec",
        type=Path,
        default=None,
        help=(
            "pubspec.yaml used to read the version when --tag is omitted. "
            "Default is pubspec.yaml under --repo-dir."
        ),
    )
    parser.add_argument(
        "--latest-pi-image-tag",
        action="store_true",
        help="Read the newest pi-image-release-* tag from the GitHub API.",
    )
    parser.add_argument(
        "--commit-message",
        default="",
        help="Git commit message. Omit to use a message from the tag or image tag.",
    )
    parser.add_argument(
        "--branch",
        default="github_pages",
        help="GitHub Pages branch name. Default is github_pages.",
    )
    parser.add_argument(
        "--skip-push",
        action="store_true",
        help="Commit the pages update but do not pull, rebase or push.",
    )
    parser.add_argument(
        "--skip-sync",
        action="store_true",
        help="Do not copy docs to the pages folder. Used for local checks.",
    )
    args = parser.parse_args(argv)

    try:
        # FB Changed (20261226): --seed-file updates only the seed release file
        # on main and does not copy docs or touch the github_pages branch. The
        # old publish-only path is kept below, after this new check.
        if args.seed_file is not None:
            if args.pages_dir is not None:
                raise UpdateError("Use --seed-file or --pages-dir, not both.")
            # FB Changed (20261226): seed mode uses only --pi-image-tag. Reject
            # the other publish options, so the caller cannot expect them to
            # take effect.
            if (
                args.tag.strip()
                or args.latest_pi_image_tag
                or args.docs_dir is not None
                or args.pubspec is not None
                or args.commit_message.strip()
                or args.branch != "github_pages"
                or args.skip_push
                or args.skip_sync
            ):
                raise UpdateError(
                    "--seed-file uses only --pi-image-tag. Remove the other options."
                )
            update_seed_pi_release(args.seed_file, args.pi_image_tag)
            return 0
        if args.pages_dir is None:
            raise UpdateError(
                "Pass --pages-dir to publish GitHub Pages, or pass --seed-file "
                "to update the seed release file."
            )
        # FB Changed (20261225): the old call updated release.yml only. The
        # workflows ran the copy, commit and push steps themselves. The shared
        # publish call below owns all of those steps now. The old call is kept,
        # commented, for history.
        # update(args.pages_dir, args.tag.strip(), args.pi_image_tag.strip())
        docs_dir = args.docs_dir
        if docs_dir is None:
            docs_dir = args.repo_dir / "docs"
        pubspec = args.pubspec
        if pubspec is None:
            pubspec = args.repo_dir / "pubspec.yaml"
        publish(
            pages_dir=args.pages_dir,
            docs_dir=docs_dir,
            pubspec=pubspec,
            tag=args.tag,
            pi_image_tag=args.pi_image_tag,
            use_latest_pi_tag=args.latest_pi_image_tag,
            commit_message=args.commit_message,
            branch=args.branch,
            skip_push=args.skip_push,
            skip_sync=args.skip_sync,
        )
    except UpdateError as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1
    except Exception as exc:  # FB Changed (20261223): keep the release step clear on any unexpected failure.
        print(f"Unexpected error: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
