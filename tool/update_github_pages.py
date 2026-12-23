#!/usr/bin/env python3
# FB Changed (20261223): added this release helper. It updates the release
# values shown on the GitHub Pages help site: the app version, the version
# label with the release stage, and the current Raspberry Pi image release.
# The release workflows copy docs/ to the github_pages branch and run this
# helper, so the help pages, download names and Pi image link stay current.
# Every file or validation error stops the step with a clear message.

"""Update the release values in the GitHub Pages _data/release.yml file."""

from __future__ import annotations

import argparse
import datetime
import re
import sys
from pathlib import Path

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
    if major == 0:
        return "Alpha" if minor < 5 else "Beta"
    return ""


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
    stage = stage_for(major, minor)
    label = f"v{version} {stage}" if stage else f"v{version}"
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


def main(argv: list[str] | None = None) -> int:
    """Parse arguments and run the update with top-level error handling."""
    parser = argparse.ArgumentParser(
        description="Update the release values in the GitHub Pages help site."
    )
    parser.add_argument(
        "--pages-dir",
        type=Path,
        required=True,
        help="Folder with the checked out github_pages branch files.",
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
    args = parser.parse_args(argv)

    try:
        update(args.pages_dir, args.tag.strip(), args.pi_image_tag.strip())
    except UpdateError as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1
    except Exception as exc:  # FB Changed (20261223): keep the release step clear on any unexpected failure.
        print(f"Unexpected error: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
