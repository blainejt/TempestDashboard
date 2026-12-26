#!/usr/bin/env python3
# FB Changed (20261225): added this release helper. It points the Raspberry Pi
# installer and SD image files at the published arm64 file and its SHA-256.
# The release workflow runs this helper after each app release, commits the
# result to main, tags the Raspberry Pi image release and starts the SD image
# build. Every file or validation error stops the step with a clear message.

"""Point the Raspberry Pi installer and SD image files at a new release."""

from __future__ import annotations

import argparse
import datetime
import re
import sys
from pathlib import Path

# FB Changed (20261225): the release version and the SHA-256 of the arm64 file.
VERSION_RE = re.compile(r"^\d+\.\d+\.\d+$")
SHA_RE = re.compile(r"^[0-9a-f]{64}$")

# FB Changed (20261225): the GitHub release file address for the arm64 file.
REPO_URL = "https://github.com/blainejt/TempestDashboard"
ARM64_NAME = "tempest-dashboard-{version}-linux-arm64.tar.gz"

# FB Changed (20261225): the files that hold the Tempest Dashboard version.
INSTALL_SCRIPT = "image/install-pi-apps.sh"
STAGE_RUN = "image/pi-gen/stage-console/00-setup/00-run.sh"
STAGE_CHROOT = "image/pi-gen/stage-console/00-setup/01-run-chroot.sh"
START_HERE = "image/pi-gen/stage-console/00-setup/files/START-HERE.txt"
VERIFY_ROOTFS = "image/verify-rootfs.sh"
IMAGE_README = "image/README.md"
# FB Changed (20261226): the SD image workflow reads the app version from
# pubspec.yaml, so this helper no longer edits .github/workflows/sd-image.yml.
# The old line is kept, commented, for history.
# SD_WORKFLOW = ".github/workflows/sd-image.yml"

# FB Changed (20261225): active shell assignment lines in the Pi files.
TEMPEST_VERSION_LINE = re.compile(r'^TEMPEST_VERSION="([^"]+)"$')
TEMPEST_URL_LINE = re.compile(
    r'^TEMPEST_URL="https://github\.com/blainejt/TempestDashboard/releases/'
    r'download/v([^/]+)/tempest-dashboard-([^"]+)-linux-arm64\.tar\.gz"$'
)
TEMPEST_SHA_LINE = re.compile(r'^TEMPEST_SHA256="([0-9a-f]{64})"$')


class UpdateError(Exception):
    """Raised when a Pi file cannot be read or updated safely."""


def arm64_url(version: str) -> str:
    """Return the GitHub release address of the arm64 file."""
    return (
        f"{REPO_URL}/releases/download/v{version}/"
        f"tempest-dashboard-{version}-linux-arm64.tar.gz"
    )


def _read(path: Path) -> tuple[list[str], str]:
    """Read a UTF-8 file as lines and return its newline style too."""
    try:
        raw = path.read_bytes().decode("utf-8")
    except (OSError, UnicodeError) as exc:
        raise UpdateError(f"Cannot read {path}: {exc}") from exc
    # FB Changed (20261225): keep the line ending style of the checkout, so a
    # Windows working tree with CRLF files does not show a whole file change.
    newline = "\r\n" if "\r\n" in raw else "\n"
    text = raw.replace("\r\n", "\n")
    if text.endswith("\n"):
        text = text[:-1]
    return text.split("\n") if text else [], newline


def _write(path: Path, lines: list[str], newline: str) -> None:
    """Write the lines back with the original newline style."""
    try:
        path.write_bytes(("\n".join(lines) + "\n").encode("utf-8").replace(b"\n", newline.encode("ascii")))
    except OSError as exc:
        raise UpdateError(f"Cannot write {path}: {exc}") from exc
    # FB Changed (20261225): the replace above turns the LF joins into CRLF on
    # a CRLF checkout. A CRLF input has no lone LF, so no double CR is made.


def _find(lines: list[str], wanted: str, path: Path, what: str) -> int:
    """Return the one line index equal to wanted, or raise a clear error."""
    matches = [index for index, line in enumerate(lines) if line == wanted]
    if len(matches) != 1:
        raise UpdateError(
            f"{path}: expected one {what}, found {len(matches)}. "
            f"Looked for: {wanted}"
        )
    return matches[0]


def _find_re(lines: list[str], pattern: re.Pattern[str], path: Path, what: str) -> tuple[int, re.Match[str]]:
    """Return the one active line that matches pattern, or raise an error."""
    matches: list[tuple[int, re.Match[str]]] = []
    for index, line in enumerate(lines):
        match = pattern.fullmatch(line)
        if match:
            matches.append((index, match))
    if len(matches) != 1:
        raise UpdateError(
            f"{path}: expected one active {what}, found {len(matches)}."
        )
    return matches[0]


def _indent_of(line: str) -> str:
    """Return the leading whitespace of a line."""
    return line[: len(line) - len(line.lstrip())]


def _comment(line: str) -> str:
    """Comment out a line and keep its indentation."""
    indent = _indent_of(line)
    return f"{indent}# {line[len(indent):]}"


def _replace_block(
    path: Path,
    lines: list[str],
    start: int,
    count: int,
    new_lines: list[str],
) -> list[str]:
    """Replace a block of lines with new_lines. The caller comments old code."""
    return lines[:start] + new_lines + lines[start + count :]


def _insert_after(
    path: Path, lines: list[str], index: int, new_lines: list[str]
) -> list[str]:
    """Insert new_lines after the line at index."""
    return lines[: index + 1] + new_lines + lines[index + 1 :]


def read_active_version(root: Path) -> tuple[str, str, str]:
    """Return the active version, URL and SHA-256 in the Pi installer."""
    path = root / INSTALL_SCRIPT
    lines, _ = _read(path)
    _, version_match = _find_re(lines, TEMPEST_VERSION_LINE, path, "TEMPEST_VERSION line")
    _, url_match = _find_re(lines, TEMPEST_URL_LINE, path, "TEMPEST_URL line")
    _, sha_match = _find_re(lines, TEMPEST_SHA_LINE, path, "TEMPEST_SHA256 line")
    version = version_match.group(1)
    if url_match.group(1) != version or url_match.group(2) != version:
        raise UpdateError(
            f"{path}: the active TEMPEST_URL does not match TEMPEST_VERSION {version}."
        )
    return version, url_match.group(0), sha_match.group(1)


def _check_inputs(version: str, sha256: str) -> None:
    """Validate the new version and SHA-256 values."""
    if not VERSION_RE.fullmatch(version):
        raise UpdateError(
            f"The version '{version}' must look like <major>.<minor>.<patch>."
        )
    if not SHA_RE.fullmatch(sha256):
        raise UpdateError(
            "The SHA-256 value must be 64 lowercase hexadecimal characters."
        )


def update_install_script(
    root: Path, old: str, new: str, sha256: str, date: str
) -> None:
    """Update the Pi installer script header and its active values."""
    path = root / INSTALL_SCRIPT
    lines, newline = _read(path)
    header_old = (
        f"# {old} and WeatherFlow PiConsole to an existing 64-bit Raspberry Pi OS"
    )
    header = _find(lines, header_old, path, "installer header line")
    lines = _insert_after(
        path,
        lines,
        header,
        [
            f"# FB Changed ({date}): the installer adds Tempest Dashboard {new} now. The",
            "# old line is kept, commented, for history.",
            f"# {new} and WeatherFlow PiConsole to an existing 64-bit Raspberry Pi OS",
        ],
    )

    version_index, version_match = _find_re(
        lines, TEMPEST_VERSION_LINE, path, "TEMPEST_VERSION line"
    )
    if version_match.group(1) != old:
        raise UpdateError(
            f"{path}: the active TEMPEST_VERSION is {version_match.group(1)}, expected {old}."
        )
    url_index, _ = _find_re(lines, TEMPEST_URL_LINE, path, "TEMPEST_URL line")
    sha_index, _ = _find_re(lines, TEMPEST_SHA_LINE, path, "TEMPEST_SHA256 line")
    if sorted([version_index, url_index, sha_index]) != [
        version_index,
        version_index + 1,
        version_index + 2,
    ]:
        raise UpdateError(
            f"{path}: TEMPEST_VERSION, TEMPEST_URL and TEMPEST_SHA256 must be consecutive lines."
        )
    old_block = lines[version_index : version_index + 3]
    lines = _replace_block(
        path,
        lines,
        version_index,
        3,
        [
            *[_comment(line) for line in old_block],
            f"# FB Changed ({date}): use the published {new} arm64 file and its SHA-256. The old lines are kept, commented, for history.",
            f'TEMPEST_VERSION="{new}"',
            f'TEMPEST_URL="{arm64_url(new)}"',
            f'TEMPEST_SHA256="{sha256}"',
        ],
    )
    _write(path, lines, newline)


def update_stage_run(root: Path, old: str, new: str, sha256: str, date: str) -> None:
    """Update the image stage download URL and SHA-256."""
    path = root / STAGE_RUN
    lines, newline = _read(path)
    url_index, url_match = _find_re(lines, TEMPEST_URL_LINE, path, "TEMPEST_URL line")
    if url_match.group(1) != old:
        raise UpdateError(
            f"{path}: the active TEMPEST_URL is for {url_match.group(1)}, expected {old}."
        )
    sha_index, _ = _find_re(lines, TEMPEST_SHA_LINE, path, "TEMPEST_SHA256 line")
    if sha_index != url_index + 1:
        raise UpdateError(
            f"{path}: TEMPEST_URL and TEMPEST_SHA256 must be consecutive lines."
        )
    old_block = lines[url_index : url_index + 2]
    lines = _replace_block(
        path,
        lines,
        url_index,
        2,
        [
            *[_comment(line) for line in old_block],
            f"# FB Changed ({date}): the stage now uses the published {new} arm64 file and its SHA-256. The old lines are kept, commented, for history.",
            f'TEMPEST_URL="{arm64_url(new)}"',
            f'TEMPEST_SHA256="{sha256}"',
        ],
    )
    _write(path, lines, newline)


def update_stage_chroot(root: Path, old: str, new: str, date: str) -> None:
    """Update the version text in the in-image install step."""
    path = root / STAGE_CHROOT
    lines, newline = _read(path)

    header_old = (
        f"# Dashboard {old} and WeatherFlow PiConsole with the official PiConsole"
    )
    header = _find(lines, header_old, path, "image header line")
    lines = _insert_after(
        path,
        lines,
        header,
        [
            f"# FB Changed ({date}): the image installs Tempest Dashboard {new} now. The",
            "# old line is kept, commented, for history.",
            f"# Dashboard {new} and WeatherFlow PiConsole with the official PiConsole",
        ],
    )

    heading_old = f'echo "== 2. Tempest Dashboard {old} =="'
    heading = _find(lines, heading_old, path, "Tempest Dashboard step heading")
    lines = _replace_block(
        path,
        lines,
        heading,
        1,
        [
            f"# FB Changed ({date}): the release folder is {new} now. The old line is kept, commented, for history.",
            f"# {heading_old}",
            f'echo "== 2. Tempest Dashboard {new} =="',
        ],
    )

    mv_old = (
        f'mv "${{IMGHOME}}/tempest-dashboard-{old}-linux-arm64" '
        '"${IMGHOME}/tempest-dashboard"'
    )
    mv_index = _find(lines, mv_old, path, "Tempest Dashboard mv line")
    lines = _replace_block(
        path,
        lines,
        mv_index,
        1,
        [
            f"# FB Changed ({date}): the release folder is {new} now. The old line is kept, commented, for history.",
            f"# {mv_old}",
            f'mv "${{IMGHOME}}/tempest-dashboard-{new}-linux-arm64" '
            '"${IMGHOME}/tempest-dashboard"',
        ],
    )

    meta_index, _ = _find_re(
        lines,
        re.compile(r'^(\s*)echo "tempest_dashboard=([0-9.]+)"$'),
        path,
        "tempest_dashboard metadata line",
    )
    meta_line = lines[meta_index]
    indent = _indent_of(meta_line)
    current_version = re.fullmatch(
        r'\s*echo "tempest_dashboard=([0-9.]+)"', meta_line
    )
    if current_version is None or current_version.group(1) != old:
        found = current_version.group(1) if current_version else "unknown"
        raise UpdateError(
            f"{path}: the tempest_dashboard metadata line is for {found}, expected {old}."
        )
    lines = _replace_block(
        path,
        lines,
        meta_index,
        1,
        [
            f"{indent}# FB Changed ({date}): record the {new} version now. The old line is kept, commented, for history.",
            _comment(meta_line),
            f'{indent}echo "tempest_dashboard={new}"',
        ],
    )
    _write(path, lines, newline)


def update_start_here(root: Path, old: str, new: str, date: str) -> None:
    """Update the version in the first-boot guide and add a change note."""
    path = root / START_HERE
    lines, newline = _read(path)
    old_line = (
        f"1. Tempest Dashboard {old} - https://github.com/blainejt/TempestDashboard"
    )
    index = _find(lines, old_line, path, "Tempest Dashboard version line")
    # FB Changed (20261225): keep the old guide line as a comment, so no line
    # is replaced in place. The new line is added below it.
    # lines = _replace_block(
    #     path,
    #     lines,
    #     index,
    #     1,
    #     [
    #         f"1. Tempest Dashboard {new} - https://github.com/blainejt/TempestDashboard"
    #     ],
    # )
    lines = _replace_block(
        path,
        lines,
        index,
        1,
        [
            f"# FB Changed ({date}): the guide is for Tempest Dashboard {new} now. The old line is kept, commented, for history.",
            f"# {old_line}",
            f"1. Tempest Dashboard {new} - https://github.com/blainejt/TempestDashboard",
        ],
    )
    # FB Changed (20261225): the guide keeps the old version in its change
    # notes at the end, so the body line can carry the current version.
    while lines and not lines[-1].strip():
        lines.pop()
    lines.extend(
        [
            f"- FB Changed ({date}): the image has Tempest Dashboard {new} now. The old",
            f"  version was {old}.",
        ]
    )
    _write(path, lines, newline)


def update_verify_rootfs(root: Path, old: str, new: str, date: str) -> None:
    """Update the version check in the image verification script."""
    path = root / VERIFY_ROOTFS
    lines, newline = _read(path)
    old_escaped = old.replace(".", r"\.")
    new_escaped = new.replace(".", r"\.")
    old_line = f"grep -q '^tempest_dashboard={old_escaped}$' \"${{METAFILE}}\""
    index = _find(lines, old_line, path, "tempest_dashboard check line")
    lines = _replace_block(
        path,
        lines,
        index,
        1,
        [
            f"# FB Changed ({date}): the image must hold Tempest Dashboard {new} now. The old line is kept, commented, for history.",
            f"# {old_line}",
            f"grep -q '^tempest_dashboard={new_escaped}$' \"${{METAFILE}}\"",
        ],
    )
    _write(path, lines, newline)


def update_image_readme(root: Path, old: str, new: str, date: str) -> None:
    """Update the image guide version lines and keep the old lines as comments."""
    path = root / IMAGE_README
    lines, newline = _read(path)

    bullet_old = (
        f"- **Tempest Dashboard {old}** - the Flutter dashboard from this project."
    )
    bullet_index = _find(lines, bullet_old, path, "Tempest Dashboard guide bullet")
    lines = _replace_block(
        path,
        lines,
        bullet_index,
        1,
        [
            f"<!-- FB Changed ({date}): the image guide is for Tempest Dashboard {new} now. The old line is kept, commented, for history. -->",
            f"<!-- {bullet_old} -->",
            f"- **Tempest Dashboard {new}** - the Flutter dashboard from this project.",
        ],
    )

    install_first = (
        "3. Enter your sudo password when the script asks. It installs system packages,"
    )
    install_second_old = (
        f"   downloads Tempest Dashboard {old} and checks its SHA-256 value."
    )
    install_index = _find(lines, install_first, path, "installer guide step 3")
    if (
        install_index + 1 >= len(lines)
        or lines[install_index + 1] != install_second_old
    ):
        raise UpdateError(
            f"{path}: step 3 no longer matches the expected Tempest Dashboard {old} text."
        )
    lines = _replace_block(
        path,
        lines,
        install_index,
        2,
        [
            f"<!-- FB Changed ({date}): the installer guide is for Tempest Dashboard {new} now. The old lines are kept, commented, for history. -->",
            f"<!-- {install_first}",
            f"{install_second_old} -->",
            install_first,
            f"   downloads Tempest Dashboard {new} and checks its SHA-256 value.",
        ],
    )

    contents_first_old = (
        f"- Tempest Dashboard {old}, arm64 release, installed in"
    )
    contents_second_old = "  `/home/pi/tempest-dashboard`."
    contents_index = _find(
        lines, contents_first_old, path, "image contents Tempest Dashboard line"
    )
    if (
        contents_index + 1 >= len(lines)
        or lines[contents_index + 1] != contents_second_old
    ):
        raise UpdateError(
            f"{path}: the image contents block no longer matches Tempest Dashboard {old}."
        )
    lines = _replace_block(
        path,
        lines,
        contents_index,
        2,
        [
            f"<!-- FB Changed ({date}): the image holds Tempest Dashboard {new} now. The old lines are kept, commented, for history. -->",
            f"<!-- {contents_first_old}",
            f"{contents_second_old} -->",
            f"- Tempest Dashboard {new}, arm64 release, installed in",
            contents_second_old,
        ],
    )
    _write(path, lines, newline)


# FB Changed (20261226): this helper no longer edits the SD image workflow.
# The workflow reads the Tempest Dashboard version from pubspec.yaml, so the
# old function is kept, commented, for history.
# def update_sd_workflow(root: Path, old: str, new: str, date: str) -> None:
#     """Update the version text in the SD image workflow."""
#     path = root / SD_WORKFLOW
#     lines, newline = _read(path)
#
#     header_old = (
#         f"# Pi OS SD card images with Tempest Dashboard {old} and WeatherFlow PiConsole"
#     )
#     header = _find(lines, header_old, path, "SD image workflow header line")
#     lines = _insert_after(
#         path,
#         lines,
#         header,
#         [
#             f"# FB Changed ({date}): the images hold Tempest Dashboard {new} now. The old",
#             "# line is kept, commented, for history.",
#             f"# Pi OS SD card images with Tempest Dashboard {new} and WeatherFlow PiConsole",
#         ],
#     )
#
#     note_old = (
#         f'echo "Tempest Dashboard {old} and WeatherFlow PiConsole, preinstalled on Raspberry Pi OS 64-bit Desktop."'
#     )
#     note_index, _ = _find_re(
#         lines,
#         re.compile(r'^(\s*)' + re.escape(note_old) + r"$"),
#         path,
#         "release notes version echo line",
#     )
#     note_line = lines[note_index]
#     indent = _indent_of(note_line)
#     lines = _replace_block(
#         path,
#         lines,
#         note_index,
#         1,
#         [
#             f"{indent}# FB Changed ({date}): the images hold Tempest Dashboard {new} now. The old line is kept, commented, for history.",
#             f"{indent}# {note_old}",
#             f'{indent}echo "Tempest Dashboard {new} and WeatherFlow PiConsole, preinstalled on Raspberry Pi OS 64-bit Desktop."',
#         ],
#     )
#     _write(path, lines, newline)


def update(root: Path, version: str, sha256: str, date: str) -> bool:
    """Update all Pi files. Return False when they already point at version."""
    _check_inputs(version, sha256)
    if not root.is_dir():
        raise UpdateError(f"The repository folder does not exist: {root}")
    old_version, old_url, old_sha = read_active_version(root)
    if old_version == version:
        # FB Changed (20261225): read_active_version returns the whole
        # TEMPEST_URL assignment line, so compare it with the same form.
        if old_url == f'TEMPEST_URL="{arm64_url(version)}"' and old_sha == sha256:
            print(
                f"The Pi files already point at Tempest Dashboard {version} "
                "and its arm64 SHA-256."
            )
            return False
        raise UpdateError(
            f"The Pi files already point at Tempest Dashboard {version} with a "
            "different URL or SHA-256 value. Fix them by hand."
        )

    update_install_script(root, old_version, version, sha256, date)
    update_stage_run(root, old_version, version, sha256, date)
    update_stage_chroot(root, old_version, version, date)
    update_start_here(root, old_version, version, date)
    update_verify_rootfs(root, old_version, version, date)
    update_image_readme(root, old_version, version, date)
    # FB Changed (20261226): the SD image workflow gets the app version from
    # pubspec.yaml, so this helper no longer edits it. The old call is kept,
    # commented, for history.
    # update_sd_workflow(root, old_version, version, date)
    print(
        f"Updated the Pi installer and SD image files from Tempest Dashboard "
        f"{old_version} to {version}."
    )
    return True


def main(argv: list[str] | None = None) -> int:
    """Parse arguments and run the update with top-level error handling."""
    parser = argparse.ArgumentParser(
        description=(
            "Point the Raspberry Pi installer and SD image files at a published "
            "Tempest Dashboard arm64 release."
        )
    )
    parser.add_argument(
        "--version",
        required=True,
        help="Release version, for example 0.7.4.",
    )
    parser.add_argument(
        "--sha256",
        required=True,
        help="SHA-256 value of the tempest-dashboard-<version>-linux-arm64.tar.gz file.",
    )
    parser.add_argument(
        "--date",
        default="",
        help="Change comment date as YYYYMMDD. Default is today in UTC.",
    )
    parser.add_argument(
        "--root",
        type=Path,
        default=Path("."),
        help="Repository root folder. Default is the current folder.",
    )
    args = parser.parse_args(argv)
    date = args.date.strip()
    if not date:
        date = datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%d")
    if not re.fullmatch(r"\d{8}", date):
        print("Error: --date must look like YYYYMMDD.", file=sys.stderr)
        return 1
    try:
        update(args.root, args.version.strip(), args.sha256.strip(), date)
    except UpdateError as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1
    except Exception as exc:  # FB Changed (20261225): keep the release step clear on any unexpected failure.
        print(f"Unexpected error: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
