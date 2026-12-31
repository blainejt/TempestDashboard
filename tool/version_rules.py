#!/usr/bin/env python3
# FB Changed (20261230): added this shared release version helper. Both
# tool/bump_version.py and tool/update_github_pages.py use it now, so the
# release stage rule and the version label rule stay in one place. It uses
# only the Python standard library.

"""Shared release version stage and label rules."""

from __future__ import annotations

import re

# FB Changed (20261230): a numeric release version, for example 0.8.7.
VERSION_RE = re.compile(r"^\d+\.\d+\.\d+$")

# FB Changed (20261230): a 0.x version below 0.5 is Alpha, 0.5 and up is Beta,
# and 1.0.0 and up has no stage word.
BETA_FIRST_MINOR = 5


def parse_version(version: str) -> tuple[int, int, int]:
    """Return the major, minor and patch numbers of an X.Y.Z version.

    FB Changed (20261230): added this small parser so the tools share one
    version format check and one error message.
    """
    if not VERSION_RE.fullmatch(version):
        raise ValueError(f"The version '{version}' must look like X.Y.Z.")
    major, minor, patch = (int(part) for part in version.split("."))
    return major, minor, patch


def stage_for_parts(major: int, minor: int) -> str:
    """Return the release stage for a major and minor number.

    FB Changed (20261230): moved the stage rule here so both tools use it.
    """
    if major == 0:
        return "Alpha" if minor < BETA_FIRST_MINOR else "Beta"
    return ""


def version_label(version: str) -> str:
    """Return the display label, for example v0.8.8 Beta or v1.0.0.

    FB Changed (20261230): moved the label rule here so both tools use it.
    """
    major, minor, _patch = parse_version(version)
    stage = stage_for_parts(major, minor)
    return f"v{version} {stage}" if stage else f"v{version}"
