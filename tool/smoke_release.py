#!/usr/bin/env python3
# FB Changed (20261226): added release smoke checks. This helper checks that
# built app archives hold the Moon picture, map data and app files. It also
# checks the published app release files, the Raspberry Pi installer and image
# files, the published Pi image release assets, and the live GitHub Pages
# release values after each release. It uses only the Python standard library.
# Every file, archive, API and validation error stops the check with a clear
# message.

"""Smoke checks for Tempest Dashboard releases."""

from __future__ import annotations

import argparse
import base64
import binascii
import hashlib
import json
import os
import re
import sys
import tarfile
import tempfile
import urllib.error
import urllib.parse
import urllib.request
import zipfile
import zlib
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

# FB Changed (20261226): the release helpers own the tag and Pi rules. This
# script uses them so the smoke checks and the release tools agree.
import update_github_pages as pages_tool
import update_pi_release as pi_tool

VERSION_RE = re.compile(r"^\d+\.\d+\.\d+$")
SHA256_RE = re.compile(r"^[0-9a-f]{64}$")
GITHUB_REPO_RE = re.compile(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$")

# FB Changed (20261226): only these bounded asset reads are allowed, so a bad
# archive cannot force a huge memory use.
MAX_ASSET_BYTES = 8 * 1024 * 1024
DOWNLOAD_CHUNK = 1024 * 1024

# FB Changed (20261226): the files the app needs at runtime. The Moon picture
# and the three map files are the main release defects these checks cover.
# FB Changed (20261231): the MeteoAlarm Europe warning area file is now a
# required asset too, so a release cannot ship without it. The new asset line
# is below the old list.
REQUIRED_ASSETS = (
    "assets/moon/moon_near_side.jpg",
    "assets/map/ne_110m_admin_0_boundary_lines_land.geojson",
    "assets/map/ne_110m_admin_1_states_provinces_lines.geojson",
    "assets/map/ne_110m_land.geojson",
    "assets/map/meteoalarm_areas.json",
    "assets/earth/earth_day.jpg",
    "assets/icon/weather-station-icon-72.png",
)

APP_ARCHIVES = (
    ("windows", "windows-x64.zip"),
    ("linux-x64", "linux-x64.tar.gz"),
    ("linux-arm64", "linux-arm64.tar.gz"),
    ("android", "android.apk"),
)
APP_SUFFIXES = {kind: suffix for kind, suffix in APP_ARCHIVES}
PI_VARIANTS = ("trixie", "bookworm")


class SmokeError(Exception):
    """Raised when a release smoke check fails."""


# FB Changed (20261226): basic input checks keep bad values out of file and API
# paths.
def _check_version(version: str) -> str:
    text = version.strip()
    if not VERSION_RE.fullmatch(text):
        raise SmokeError(
            f"The version '{version}' must look like <major>.<minor>.<patch>."
        )
    return text


def _check_sha256(sha256: str) -> str:
    text = sha256.strip()
    if not SHA256_RE.fullmatch(text):
        raise SmokeError(
            "The SHA-256 value must be 64 lowercase hexadecimal characters."
        )
    return text


def _asset_name(version: str, kind: str) -> str:
    suffix = APP_SUFFIXES.get(kind)
    if suffix is None:
        raise SmokeError(f"Unknown app file kind: {kind}.")
    return f"tempest-dashboard-{version}-{suffix}"


# FB Changed (20261226): asset content checks prove the Moon picture is a JPEG,
# the map files are GeoJSON FeatureCollections with features and the other
# files are present. The fingerprint check below also proves each bundled file
# is the same file as the repository asset, with line endings ignored for
# GeoJSON.
def _validate_and_fingerprint(label: str, relative: str, data: bytes) -> str:
    if not data:
        raise SmokeError(f"{label}: the file is empty.")
    if relative.endswith(".jpg"):
        if len(data) < 1024 or not data.startswith(b"\xff\xd8\xff"):
            raise SmokeError(f"{label}: the picture is not a valid JPEG file.")
    elif relative.endswith(".png"):
        if not data.startswith(b"\x89PNG\r\n\x1a\n"):
            raise SmokeError(f"{label}: the picture is not a valid PNG file.")
    elif relative.endswith(".geojson"):
        try:
            parsed = json.loads(data.decode("utf-8"))
        except (UnicodeError, ValueError) as exc:
            raise SmokeError(f"{label}: the map data is not valid JSON: {exc}") from exc
        if not isinstance(parsed, dict) or parsed.get("type") != "FeatureCollection":
            raise SmokeError(
                f"{label}: the map data is not a GeoJSON FeatureCollection."
            )
        features = parsed.get("features")
        if not isinstance(features, list) or not features:
            raise SmokeError(f"{label}: the map data has no features.")
        canonical = json.dumps(
            parsed, sort_keys=True, separators=(",", ":"), ensure_ascii=False
        ).encode("utf-8")
        return hashlib.sha256(canonical).hexdigest()
    # FB Changed (20261231): the MeteoAlarm area file must be valid JSON with
    # the expected schema and a nonempty area list. This check is new.
    elif relative == "assets/map/meteoalarm_areas.json":
        try:
            parsed = json.loads(data.decode("utf-8"))
        except (UnicodeError, ValueError) as exc:
            raise SmokeError(
                f"{label}: the MeteoAlarm area data is not valid JSON: {exc}"
            ) from exc
        if (
            not isinstance(parsed, dict)
            or parsed.get("schema") != "tempest.meteoalarm-areas/1"
        ):
            raise SmokeError(
                f"{label}: the MeteoAlarm area data has an unexpected schema."
            )
        areas = parsed.get("areas")
        if not isinstance(areas, list) or not areas:
            raise SmokeError(
                f"{label}: the MeteoAlarm area data has no areas."
            )
        # FB Changed (20270101): use a canonical JSON hash so Windows CRLF and
        # Linux LF checkouts of the area file give the same fingerprint. The old
        # raw byte hash is kept, commented, for history.
        # return hashlib.sha256(data).hexdigest()
        canonical = json.dumps(
            parsed, sort_keys=True, separators=(",", ":"), ensure_ascii=False
        ).encode("utf-8")
        return hashlib.sha256(canonical).hexdigest()
    return hashlib.sha256(data).hexdigest()


def _validate_asset(
    name: str,
    relative: str,
    data: bytes,
    expected_fingerprint: Optional[str] = None,
) -> None:
    actual_fingerprint = _validate_and_fingerprint(name, relative, data)
    if expected_fingerprint is not None and actual_fingerprint != expected_fingerprint:
        raise SmokeError(
            f"{name}: the bundled file does not match the repository asset."
        )


def _expected_asset_fingerprints() -> Dict[str, str]:
    root = Path(__file__).resolve().parents[1]
    result: Dict[str, str] = {}
    for relative in REQUIRED_ASSETS:
        path = root / relative
        try:
            data = path.read_bytes()
        except OSError as exc:
            raise SmokeError(
                f"Cannot read the repository asset {relative}: {exc}"
            ) from exc
        result[relative] = _validate_and_fingerprint(
            f"repository asset {relative}", relative, data
        )
    return result


def _normalize_member(name: str) -> str:
    text = name.replace("\\", "/")
    while text.startswith("./"):
        text = text[2:]
    return text


def _read_zip_bytes(
    archive: zipfile.ZipFile,
    info: zipfile.ZipInfo,
    archive_path: Path,
    name: str,
) -> bytes:
    if info.file_size > MAX_ASSET_BYTES:
        raise SmokeError(
            f"{archive_path.name}: {name} is larger than {MAX_ASSET_BYTES} bytes."
        )
    try:
        with archive.open(info, "r") as handle:
            data = handle.read(MAX_ASSET_BYTES + 1)
    except (OSError, RuntimeError, zipfile.BadZipFile, EOFError, zlib.error) as exc:
        raise SmokeError(f"{archive_path.name}: cannot read {name}: {exc}") from exc
    if len(data) > MAX_ASSET_BYTES:
        raise SmokeError(
            f"{archive_path.name}: {name} is larger than {MAX_ASSET_BYTES} bytes."
        )
    if not data:
        raise SmokeError(f"{archive_path.name}: {name} is empty.")
    return data


def _read_tar_bytes(
    archive: tarfile.TarFile,
    member: tarfile.TarInfo,
    archive_path: Path,
    name: str,
) -> bytes:
    if member.size > MAX_ASSET_BYTES:
        raise SmokeError(
            f"{archive_path.name}: {name} is larger than {MAX_ASSET_BYTES} bytes."
        )
    try:
        handle = archive.extractfile(member)
        if handle is None:
            raise SmokeError(f"{archive_path.name}: cannot read {name}.")
        with handle:
            data = handle.read(MAX_ASSET_BYTES + 1)
    except (OSError, tarfile.TarError, EOFError, zlib.error) as exc:
        raise SmokeError(f"{archive_path.name}: cannot read {name}: {exc}") from exc
    if len(data) > MAX_ASSET_BYTES:
        raise SmokeError(
            f"{archive_path.name}: {name} is larger than {MAX_ASSET_BYTES} bytes."
        )
    if not data:
        raise SmokeError(f"{archive_path.name}: {name} is empty.")
    return data


def _check_zip_archive(
    path: Path,
    version: str,
    kind: str,
    expected_assets: Dict[str, str],
) -> None:
    if kind == "windows":
        prefix = f"tempest-dashboard-{version}-windows-x64/"
        asset_prefix = prefix + "data/flutter_assets/"
        required = (
            prefix + "tempest_dashboard.exe",
            prefix + "flutter_windows.dll",
            prefix + "data/app.so",
        )
    else:
        asset_prefix = "assets/flutter_assets/"
        required = ("AndroidManifest.xml",)
    try:
        with zipfile.ZipFile(str(path)) as archive:
            members: Dict[str, zipfile.ZipInfo] = {}
            for info in archive.infolist():
                name = _normalize_member(info.filename)
                if name in members:
                    raise SmokeError(f"{path.name}: duplicate archive entry {name}.")
                members[name] = info
            for name in required:
                info = members.get(name)
                if info is None or info.is_dir() or info.file_size <= 0:
                    raise SmokeError(f"{path.name}: missing or empty {name}.")
            if kind == "android":
                libapp = [
                    name
                    for name, info in members.items()
                    if re.fullmatch(r"lib/[^/]+/libapp\.so", name)
                    and not info.is_dir()
                    and info.file_size > 0
                ]
                if not libapp:
                    raise SmokeError(
                        f"{path.name}: no lib/<abi>/libapp.so file was found."
                    )
            for relative in REQUIRED_ASSETS:
                name = asset_prefix + relative
                info = members.get(name)
                if info is None or info.is_dir():
                    raise SmokeError(f"{path.name}: missing {name}.")
                data = _read_zip_bytes(archive, info, path, name)
                _validate_asset(
                    f"{path.name}: {name}",
                    relative,
                    data,
                    expected_assets[relative],
                )
    except zipfile.BadZipFile as exc:
        raise SmokeError(f"{path.name}: not a valid zip file: {exc}") from exc
    except OSError as exc:
        raise SmokeError(f"Cannot read {path}: {exc}") from exc


def _check_tar_archive(
    path: Path,
    version: str,
    kind: str,
    expected_assets: Dict[str, str],
) -> None:
    prefix = f"tempest-dashboard-{version}-{kind}/"
    asset_prefix = prefix + "data/flutter_assets/"
    required = (
        prefix + "tempest_dashboard",
        prefix + "lib/libflutter_linux_gtk.so",
        prefix + "lib/libapp.so",
    )
    try:
        with tarfile.open(str(path), "r:gz") as archive:
            members: Dict[str, tarfile.TarInfo] = {}
            for member in archive.getmembers():
                name = _normalize_member(member.name)
                if not member.isfile():
                    continue
                if name in members:
                    raise SmokeError(f"{path.name}: duplicate archive entry {name}.")
                members[name] = member
            for name in required:
                member = members.get(name)
                if member is None or member.size <= 0:
                    raise SmokeError(f"{path.name}: missing or empty {name}.")
            executable = members[prefix + "tempest_dashboard"]
            if not executable.mode & 0o111:
                raise SmokeError(
                    f"{path.name}: {prefix}tempest_dashboard is not executable."
                )
            for relative in REQUIRED_ASSETS:
                name = asset_prefix + relative
                member = members.get(name)
                if member is None:
                    raise SmokeError(f"{path.name}: missing {name}.")
                data = _read_tar_bytes(archive, member, path, name)
                _validate_asset(
                    f"{path.name}: {name}",
                    relative,
                    data,
                    expected_assets[relative],
                )
    except (tarfile.TarError, OSError, EOFError, zlib.error) as exc:
        raise SmokeError(f"{path.name}: not a valid tar.gz file: {exc}") from exc


def check_archive(path: Path, version: str, kind: str) -> None:
    """Check one app archive for its runtime files and bundled assets."""
    version = _check_version(version)
    if not path.is_file():
        raise SmokeError(f"The app archive is missing: {path}")
    expected_assets = _expected_asset_fingerprints()
    if kind in ("windows", "android"):
        _check_zip_archive(path, version, kind, expected_assets)
    elif kind in ("linux-x64", "linux-arm64"):
        _check_tar_archive(path, version, kind, expected_assets)
    else:
        raise SmokeError(f"Unknown app archive kind: {kind}.")


def check_archives(dist_dir: Path, version: str) -> None:
    """Check all four release archives before they are published."""
    version = _check_version(version)
    if not dist_dir.is_dir():
        raise SmokeError(f"The release file folder does not exist: {dist_dir}")
    for kind, _ in APP_ARCHIVES:
        path = dist_dir / _asset_name(version, kind)
        check_archive(path, version, kind)
        print(
            f"Archive OK: {path.name} (Moon picture, map data and app files)."
        )


# FB Changed (20261226): Pi file checks prove all six installer and image files
# point at the new version and arm64 SHA-256, not just the installer script.
def _read_text_file(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except (OSError, UnicodeError) as exc:
        raise SmokeError(f"Cannot read {path}: {exc}") from exc


def _exact_line_count(lines: List[str], wanted: str) -> int:
    return sum(1 for line in lines if line == wanted)


def check_pi_files(root: Path, version: str, sha256: str) -> None:
    """Check the Raspberry Pi installer and image files on main."""
    version = _check_version(version)
    sha256 = _check_sha256(sha256)
    if not root.is_dir():
        raise SmokeError(f"The repository folder does not exist: {root}")
    try:
        active_version, active_url, active_sha = pi_tool.read_active_version(root)
    except pi_tool.UpdateError as exc:
        raise SmokeError(f"Pi installer check failed: {exc}") from exc
    expected_url = f'TEMPEST_URL="{pi_tool.arm64_url(version)}"'
    if active_version != version:
        raise SmokeError(
            f"{pi_tool.INSTALL_SCRIPT}: active version is {active_version}, "
            f"expected {version}."
        )
    if active_url != expected_url:
        raise SmokeError(
            f"{pi_tool.INSTALL_SCRIPT}: active URL is not for {version}."
        )
    if active_sha != sha256:
        raise SmokeError(
            f"{pi_tool.INSTALL_SCRIPT}: active SHA-256 is not the arm64 file SHA-256."
        )

    stage_run = _read_text_file(root / pi_tool.STAGE_RUN).splitlines()
    url_lines = [
        line for line in stage_run if pi_tool.TEMPEST_URL_LINE.fullmatch(line)
    ]
    sha_lines = [
        line for line in stage_run if pi_tool.TEMPEST_SHA_LINE.fullmatch(line)
    ]
    if len(url_lines) != 1 or url_lines[0] != expected_url:
        raise SmokeError(f"{pi_tool.STAGE_RUN}: active URL is not for {version}.")
    expected_sha_line = f'TEMPEST_SHA256="{sha256}"'
    if len(sha_lines) != 1 or sha_lines[0] != expected_sha_line:
        raise SmokeError(
            f"{pi_tool.STAGE_RUN}: active SHA-256 is not the arm64 file SHA-256."
        )

    stage_chroot = _read_text_file(root / pi_tool.STAGE_CHROOT).splitlines()
    heading = f'echo "== 2. Tempest Dashboard {version} =="'
    if _exact_line_count(stage_chroot, heading) != 1:
        raise SmokeError(
            f"{pi_tool.STAGE_CHROOT}: missing active step heading for {version}."
        )
    mv_line = (
        f'mv "${{IMGHOME}}/tempest-dashboard-{version}-linux-arm64" '
        '"${IMGHOME}/tempest-dashboard"'
    )
    if _exact_line_count(stage_chroot, mv_line) != 1:
        raise SmokeError(
            f"{pi_tool.STAGE_CHROOT}: missing active folder rename for {version}."
        )
    meta_re = re.compile(r'^\s*echo "tempest_dashboard=([^"]+)"$')
    meta_values = []
    for line in stage_chroot:
        match = meta_re.fullmatch(line)
        if match:
            meta_values.append(match.group(1))
    if meta_values != [version]:
        raise SmokeError(
            f"{pi_tool.STAGE_CHROOT}: active tempest_dashboard metadata is "
            f"{meta_values or 'missing'}, expected {version}."
        )

    start_here = _read_text_file(root / pi_tool.START_HERE).splitlines()
    start_line = (
        f"1. Tempest Dashboard {version} - https://github.com/blainejt/TempestDashboard"
    )
    if _exact_line_count(start_here, start_line) != 1:
        raise SmokeError(
            f"{pi_tool.START_HERE}: missing active guide line for {version}."
        )

    verify_script = _read_text_file(root / pi_tool.VERIFY_ROOTFS).splitlines()
    escaped = version.replace(".", r"\.")
    verify_line = (
        f"grep -q '^tempest_dashboard={escaped}$' \"${{METAFILE}}\""
    )
    if _exact_line_count(verify_script, verify_line) != 1:
        raise SmokeError(
            f"{pi_tool.VERIFY_ROOTFS}: missing active version check for {version}."
        )

    readme_text = _read_text_file(root / pi_tool.IMAGE_README)
    readme_text = re.sub(r"<!--[\s\S]*?-->", "", readme_text)
    readme_lines = readme_text.splitlines()
    guide_lines = (
        f"- **Tempest Dashboard {version}** - the Flutter dashboard from this project.",
        f"   downloads Tempest Dashboard {version} and checks its SHA-256 value.",
        f"- Tempest Dashboard {version}, arm64 release, installed in",
    )
    for line in guide_lines:
        if _exact_line_count(readme_lines, line) != 1:
            raise SmokeError(
                f"{pi_tool.IMAGE_README}: missing active guide text for {version}."
            )
    contents_index = readme_lines.index(guide_lines[2])
    if (
        contents_index + 1 >= len(readme_lines)
        or readme_lines[contents_index + 1] != "  `/home/pi/tempest-dashboard`."
    ):
        raise SmokeError(
            f"{pi_tool.IMAGE_README}: the image contents block is incomplete."
        )
    print(f"Pi files OK: version={version}, arm64 SHA-256={sha256}.")


# FB Changed (20261226): GitHub API access. JSON reads use the token; asset
# downloads use the public GitHub download URL without sending the token to a
# second host, so a redirect cannot leak it.
class GitHubClient:
    """Small GitHub API client for the release smoke checks."""

    def __init__(
        self,
        repo: Optional[str] = None,
        token: Optional[str] = None,
        timeout: int = 30,
    ) -> None:
        repo_text = (
            repo if repo is not None else os.environ.get("GITHUB_REPOSITORY", "")
        ).strip()
        if not GITHUB_REPO_RE.fullmatch(repo_text):
            raise SmokeError(
                "Set the repository to owner/name with --repo or GITHUB_REPOSITORY."
            )
        self.repo = repo_text
        if token is None:
            token = (
                os.environ.get("GH_TOKEN", "").strip()
                or os.environ.get("GITHUB_TOKEN", "").strip()
            )
        self.token = token.strip()
        self.timeout = timeout

    def _headers(self, accept: str, auth: bool = True) -> Dict[str, str]:
        headers = {
            "Accept": accept,
            "X-GitHub-Api-Version": "2022-11-28",
            "User-Agent": "tempest-dashboard-release-smoke",
        }
        if auth and self.token:
            headers["Authorization"] = f"Bearer {self.token}"
        return headers

    def _get_json(self, path: str) -> Any:
        url = f"https://api.github.com/repos/{self.repo}{path}"
        request = urllib.request.Request(
            url, headers=self._headers("application/vnd.github+json")
        )
        try:
            with urllib.request.urlopen(request, timeout=self.timeout) as response:
                raw = response.read()
        except urllib.error.HTTPError as exc:
            raise SmokeError(
                f"GitHub API request failed ({exc.code}) for {path}."
            ) from exc
        except (urllib.error.URLError, OSError) as exc:
            raise SmokeError(f"Cannot read the GitHub API at {path}: {exc}") from exc
        try:
            return json.loads(raw.decode("utf-8"))
        except (UnicodeError, ValueError) as exc:
            raise SmokeError(
                f"The GitHub API answer for {path} is not valid JSON: {exc}"
            ) from exc

    def get_release(self, tag: str) -> Dict[str, Any]:
        tag = tag.strip()
        if not tag:
            raise SmokeError("Pass a release tag.")
        quoted = urllib.parse.quote(tag, safe="")
        data = self._get_json(f"/releases/tags/{quoted}")
        if not isinstance(data, dict):
            raise SmokeError(f"The GitHub release {tag} answer is not an object.")
        return data

    def get_file_text(self, ref: str, path: str) -> str:
        ref = ref.strip()
        path = path.strip().lstrip("/")
        if (
            not ref
            or not path
            or ".." in path.split("/")
            or path.startswith("/")
        ):
            raise SmokeError("The repository file ref or path is not valid.")
        quoted_path = "/".join(
            urllib.parse.quote(part, safe="") for part in path.split("/")
        )
        quoted_ref = urllib.parse.quote(ref, safe="")
        data = self._get_json(f"/contents/{quoted_path}?ref={quoted_ref}")
        if not isinstance(data, dict):
            raise SmokeError(f"The repository file {path} answer is not an object.")
        if data.get("type") not in (None, "file"):
            raise SmokeError(f"{ref}:{path} is not a file.")
        content = data.get("content")
        encoding = data.get("encoding")
        if encoding != "base64" or not isinstance(content, str):
            raise SmokeError(f"{ref}:{path} has no base64 file content.")
        try:
            raw = base64.b64decode(content.encode("ascii"))
            return raw.decode("utf-8")
        except (ValueError, binascii.Error, UnicodeError) as exc:
            raise SmokeError(f"Cannot decode {ref}:{path}: {exc}") from exc

    def download_asset(self, asset: Dict[str, Any], destination: Path) -> int:
        if not isinstance(asset, dict):
            raise SmokeError("The release asset answer is not an object.")
        name = asset.get("name")
        url = asset.get("browser_download_url")
        expected = asset.get("size")
        if not isinstance(name, str) or not name or Path(name).name != name:
            raise SmokeError("The release asset has an unsafe name.")
        if not isinstance(url, str):
            raise SmokeError(f"{name}: the release asset has no download URL.")
        parsed = urllib.parse.urlsplit(url)
        if parsed.scheme != "https" or parsed.netloc.lower() != "github.com":
            raise SmokeError(
                f"{name}: the release asset URL is not a GitHub download URL."
            )
        if not isinstance(expected, int) or expected <= 0:
            raise SmokeError(f"{name}: the release asset has no valid size.")
        request = urllib.request.Request(
            url, headers=self._headers("application/octet-stream", auth=False)
        )
        total = 0
        try:
            with urllib.request.urlopen(request, timeout=300) as response, destination.open(
                "wb"
            ) as handle:
                while True:
                    chunk = response.read(DOWNLOAD_CHUNK)
                    if not chunk:
                        break
                    total += len(chunk)
                    handle.write(chunk)
        except urllib.error.HTTPError as exc:
            try:
                destination.unlink()
            except OSError:
                pass
            raise SmokeError(f"{name}: download failed ({exc.code}).") from exc
        except (urllib.error.URLError, OSError) as exc:
            try:
                destination.unlink()
            except OSError:
                pass
            raise SmokeError(f"{name}: download failed: {exc}") from exc
        if total != expected:
            try:
                destination.unlink()
            except OSError:
                pass
            raise SmokeError(
                f"{name}: downloaded {total} bytes, expected {expected} bytes."
            )
        return total


# FB Changed (20261226): Pages release value checks. The version label and Pi
# image date must agree with the tag rules, and each release stage checks the
# values that the just-finished job must publish.
def parse_release_values_text(text: str, source: str) -> Dict[str, str]:
    values: Dict[str, str] = {}
    for line in text.splitlines():
        match = pages_tool.VALUE_RE.fullmatch(line)
        if match:
            key = match.group(1)
            if key in values:
                raise SmokeError(f"{source}: duplicate active value {key}.")
            values[key] = match.group(2)
    return values


def fetch_pages_values(client: Any, branch: str = "github_pages") -> Dict[str, str]:
    branch = branch.strip()
    if not branch:
        raise SmokeError("The GitHub Pages branch name is empty.")
    text = client.get_file_text(branch, "_data/release.yml")
    return parse_release_values_text(text, f"{branch}: _data/release.yml")


def check_pages_values(
    values: Dict[str, str],
    source: str,
    expected_version: Optional[str] = None,
    expected_pi_image_tag: Optional[str] = None,
) -> None:
    if not isinstance(values, dict):
        raise SmokeError(f"{source}: release values are not a mapping.")
    missing = [key for key in pages_tool.RELEASE_KEYS if not values.get(key)]
    if missing:
        raise SmokeError(
            f"{source}: missing release values: {', '.join(missing)}."
        )
    version = values["version"]
    label = values["version_label"]
    pi_tag = values["pi_image_tag"]
    pi_date = values["pi_image_date"]
    if not VERSION_RE.fullmatch(version):
        raise SmokeError(f"{source}: version '{version}' is not valid.")
    try:
        _, expected_label = pages_tool.parse_version_tag(f"v{version}")
    except pages_tool.UpdateError as exc:
        raise SmokeError(f"{source}: version is not valid: {exc}") from exc
    if label != expected_label:
        raise SmokeError(
            f"{source}: version_label is '{label}', expected '{expected_label}' "
            f"for version {version}."
        )
    try:
        _, expected_date = pages_tool.parse_pi_tag(pi_tag)
    except pages_tool.UpdateError as exc:
        raise SmokeError(f"{source}: Pi image tag is not valid: {exc}") from exc
    if pi_date != expected_date:
        raise SmokeError(
            f"{source}: pi_image_date is '{pi_date}', expected '{expected_date}' "
            f"for {pi_tag}."
        )
    if expected_version is not None:
        want_version = _check_version(expected_version)
        if version != want_version:
            raise SmokeError(
                f"{source}: version is {version}, expected {want_version}."
            )
    if expected_pi_image_tag is not None:
        want_tag = expected_pi_image_tag.strip()
        try:
            pages_tool.parse_pi_tag(want_tag)
        except pages_tool.UpdateError as exc:
            raise SmokeError(f"The expected Pi image tag is not valid: {exc}") from exc
        if pi_tag != want_tag:
            raise SmokeError(
                f"{source}: pi_image_tag is {pi_tag}, expected {want_tag}."
            )
    print(
        f"{source} OK: version={version}, version_label={label}, "
        f"pi_image_tag={pi_tag}, pi_image_date={pi_date}."
    )


def _release_assets_by_name(
    release: Dict[str, Any], source: str
) -> Dict[str, Dict[str, Any]]:
    assets = release.get("assets")
    if not isinstance(assets, list):
        raise SmokeError(f"{source}: the release has no asset list.")
    result: Dict[str, Dict[str, Any]] = {}
    for asset in assets:
        if not isinstance(asset, dict):
            raise SmokeError(f"{source}: an asset entry is not an object.")
        name = asset.get("name")
        if not isinstance(name, str) or not name:
            raise SmokeError(f"{source}: an asset has no name.")
        if name in result:
            raise SmokeError(f"{source}: duplicate asset {name}.")
        result[name] = asset
    return result


def _check_asset_meta(asset: Dict[str, Any], source: str) -> None:
    name = asset.get("name")
    if asset.get("state") != "uploaded":
        raise SmokeError(f"{source} {name}: state is not uploaded.")
    size = asset.get("size")
    if not isinstance(size, int) or size <= 0:
        raise SmokeError(f"{source} {name}: size is missing or zero.")


def _sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    try:
        with path.open("rb") as handle:
            while True:
                chunk = handle.read(DOWNLOAD_CHUNK)
                if not chunk:
                    break
                digest.update(chunk)
    except OSError as exc:
        raise SmokeError(f"Cannot hash {path}: {exc}") from exc
    return digest.hexdigest()


# FB Changed (20261226): check a published app release. It validates the four
# published files, downloads and inspects each archive, then checks the Pi
# installer files and the live GitHub Pages release values.
def verify_app_release(
    client: Any,
    tag: str,
    repo_root: Optional[Path] = None,
    pages_branch: str = "github_pages",
) -> Dict[str, str]:
    tag = tag.strip()
    try:
        version, label = pages_tool.parse_version_tag(tag)
    except pages_tool.UpdateError as exc:
        raise SmokeError(f"The release tag is not valid: {exc}") from exc
    release = client.get_release(tag)
    if release.get("tag_name") != tag:
        raise SmokeError(f"The release tag_name is not {tag}.")
    if release.get("draft") is not False:
        raise SmokeError(f"The release {tag} is a draft.")
    if release.get("prerelease") is not False:
        raise SmokeError(f"The release {tag} is a pre-release.")
    expected_title = f"Tempest Dashboard {label[1:]}"
    if release.get("name") != expected_title:
        raise SmokeError(
            f"The release title is '{release.get('name')}', expected '{expected_title}'."
        )
    assets = _release_assets_by_name(release, f"release {tag}")
    temp = tempfile.TemporaryDirectory(prefix="smoke_app_release_")
    try:
        temp_dir = Path(temp.name)
        arm64_sha256 = ""
        for kind, _ in APP_ARCHIVES:
            name = _asset_name(version, kind)
            asset = assets.get(name)
            if asset is None:
                raise SmokeError(f"Release {tag}: missing asset {name}.")
            _check_asset_meta(asset, f"Release {tag}:")
            destination = temp_dir / name
            client.download_asset(asset, destination)
            check_archive(destination, version, kind)
            if kind == "linux-arm64":
                arm64_sha256 = _sha256_file(destination)
        if repo_root is not None:
            check_pi_files(repo_root, version, arm64_sha256)
        pages_values = fetch_pages_values(client, pages_branch)
        check_pages_values(
            pages_values,
            f"{pages_branch}: _data/release.yml",
            expected_version=version,
        )
        # FB Changed (20261226): the Pi image tag shown in the Pages values must
        # belong to a published Pi image pre-release, not just look valid.
        pi_tag = pages_values["pi_image_tag"]
        pi_release = client.get_release(pi_tag)
        if pi_release.get("tag_name") != pi_tag:
            raise SmokeError(
                f"The GitHub Pages Pi image tag {pi_tag} does not match its release."
            )
        if pi_release.get("draft") is not False:
            raise SmokeError(f"The GitHub Pages Pi image release {pi_tag} is a draft.")
        if pi_release.get("prerelease") is not True:
            raise SmokeError(
                f"The GitHub Pages Pi image release {pi_tag} is not a pre-release."
            )
    finally:
        temp.cleanup()
    print(
        f"Published app release OK: {tag}, 4 files, archive contents, "
        f"Pi files and Pages values."
    )
    return {
        "version": version,
        "label": label,
        "arm64_sha256": arm64_sha256,
    }


# FB Changed (20261226): Pi image release checks. It validates the small text
# files and the manifest, then matches each whole or split image file to its
# declared size and SHA-256 entry without downloading the multi-GB images.
def _parse_key_value_lines(text: str, source: str) -> Dict[str, str]:
    values: Dict[str, str] = {}
    for raw in text.splitlines():
        line = raw.strip()
        if not line:
            continue
        if "=" not in line:
            raise SmokeError(f"{source}: expected a key=value line, got '{line}'.")
        key, value = line.split("=", 1)
        key = key.strip()
        value = value.strip()
        if not key or not value:
            raise SmokeError(f"{source}: incomplete key=value line '{line}'.")
        if key in values:
            raise SmokeError(f"{source}: duplicate key {key}.")
        values[key] = value
    return values


def _parse_sha256sums(text: str, source: str) -> Dict[str, str]:
    result: Dict[str, str] = {}
    for raw in text.splitlines():
        line = raw.strip()
        if not line:
            continue
        match = re.fullmatch(r"([0-9a-f]{64})\s+\*?(\S+)", line)
        if not match:
            raise SmokeError(f"{source}: bad checksum line: {raw.strip()}.")
        digest, name = match.group(1), match.group(2)
        if Path(name).name != name or "/" in name or "\\" in name:
            raise SmokeError(f"{source}: unsafe checksum file name {name}.")
        if name in result:
            raise SmokeError(f"{source}: duplicate checksum for {name}.")
        result[name] = digest
    if not result:
        raise SmokeError(f"{source}: no checksum entries.")
    return result


def _split_suffix(index: int) -> str:
    # FB Changed (20261226): the SD image workflow runs split with -d -a 2, so
    # the parts are .part-00, .part-01 and so on.
    if index < 0 or index >= 100:
        raise SmokeError("Too many split image parts were found.")
    return f"{index:02d}"


def _verify_pi_variant(
    variant: str,
    assets: Dict[str, Dict[str, Any]],
    image_info_text: str,
    info_text: str,
    expected_version: str,
    checksums: Dict[str, str],
    tag: str,
) -> List[str]:
    source = f"Release {tag}: image-info-{variant}.txt"
    image_meta = _parse_key_value_lines(image_info_text, source)
    expected_dashboard = image_meta.get("tempest_dashboard")
    if expected_dashboard != expected_version:
        raise SmokeError(
            f"{source}: tempest_dashboard is '{expected_dashboard}', "
            f"expected '{expected_version}'."
        )
    if not image_meta.get("wfpiconsole", "").startswith("v"):
        raise SmokeError(f"{source}: wfpiconsole version is missing.")
    if image_meta.get("base") != variant:
        raise SmokeError(
            f"{source}: base is '{image_meta.get('base')}', expected '{variant}'."
        )

    source = f"Release {tag}: info-{variant}.txt"
    info = _parse_key_value_lines(info_text, source)
    split = info.get("split")
    expected_name = f"tempest-console-{variant}-arm64.img.xz"
    image_names: List[str] = []
    if split == "no":
        asset_name = info.get("asset")
        size_text = info.get("size")
        if asset_name != expected_name:
            raise SmokeError(
                f"{source}: asset is '{asset_name}', expected '{expected_name}'."
            )
        try:
            size = int(size_text or "")
        except ValueError as exc:
            raise SmokeError(f"{source}: size is not a whole number.") from exc
        if size <= 0:
            raise SmokeError(f"{source}: size must be above zero.")
        asset = assets.get(expected_name)
        if asset is None:
            raise SmokeError(f"Release {tag}: missing image file {expected_name}.")
        _check_asset_meta(asset, f"Release {tag}:")
        if asset.get("size") != size:
            raise SmokeError(
                f"{source}: image file size is {asset.get('size')}, expected {size}."
            )
        image_names = [expected_name]
    elif split == "yes":
        asset_base = info.get("asset_base")
        size_text = info.get("original_size")
        if asset_base != expected_name:
            raise SmokeError(
                f"{source}: asset_base is '{asset_base}', expected '{expected_name}'."
            )
        try:
            original_size = int(size_text or "")
        except ValueError as exc:
            raise SmokeError(
                f"{source}: original_size is not a whole number."
            ) from exc
        if original_size <= 0:
            raise SmokeError(f"{source}: original_size must be above zero.")
        prefix = expected_name + ".part-"
        parts: List[Tuple[str, Dict[str, Any]]] = []
        for name, asset in assets.items():
            if not name.startswith(prefix):
                continue
            suffix = name[len(prefix) :]
            if not re.fullmatch(r"[0-9]{2}", suffix):
                raise SmokeError(f"{source}: unexpected split part name {name}.")
            _check_asset_meta(asset, f"Release {tag}:")
            parts.append((suffix, asset))
        if len(parts) < 2:
            raise SmokeError(f"{source}: split image has too few parts.")
        parts.sort(key=lambda item: item[0])
        suffixes = [suffix for suffix, _ in parts]
        expected_suffixes = [_split_suffix(index) for index in range(len(parts))]
        if suffixes != expected_suffixes:
            raise SmokeError(
                f"{source}: split image parts are not numbered from 00 in order."
            )
        total_size = sum(asset["size"] for _, asset in parts)
        if total_size != original_size:
            raise SmokeError(
                f"{source}: split image parts total {total_size} bytes, "
                f"expected {original_size} bytes."
            )
        image_names = [expected_name + ".part-" + suffix for suffix, _ in parts]
    else:
        raise SmokeError(f"{source}: split must be 'yes' or 'no'.")
    for name in image_names:
        if name not in checksums:
            raise SmokeError(f"{source}: SHA256SUMS.txt has no line for {name}.")
    return image_names


def verify_pi_release(
    client: Any,
    tag: str,
    version: str,
    pages_branch: str = "github_pages",
    seed_file: Optional[Path] = None,
) -> Dict[str, Any]:
    tag = tag.strip()
    version = _check_version(version)
    try:
        _, pi_date = pages_tool.parse_pi_tag(tag)
    except pages_tool.UpdateError as exc:
        raise SmokeError(f"The Pi image release tag is not valid: {exc}") from exc
    release = client.get_release(tag)
    if release.get("tag_name") != tag:
        raise SmokeError(f"The release tag_name is not {tag}.")
    if release.get("draft") is not False:
        raise SmokeError(f"The Pi image release {tag} is a draft.")
    if release.get("prerelease") is not True:
        raise SmokeError(f"The Pi image release {tag} is not a pre-release.")
    expected_title = (
        f"Raspberry Pi OS 64-bit SD images - {tag[len('pi-image-release-'):]}"
    )
    if release.get("name") != expected_title:
        raise SmokeError(
            f"The Pi image release title is '{release.get('name')}', "
            f"expected '{expected_title}'."
        )
    assets = _release_assets_by_name(release, f"release {tag}")
    text_names = [
        f"image-info-{variant}.txt" for variant in PI_VARIANTS
    ] + [f"info-{variant}.txt" for variant in PI_VARIANTS] + ["SHA256SUMS.txt"]
    temp = tempfile.TemporaryDirectory(prefix="smoke_pi_release_")
    try:
        temp_dir = Path(temp.name)
        texts: Dict[str, str] = {}
        for name in text_names:
            asset = assets.get(name)
            if asset is None:
                raise SmokeError(f"Release {tag}: missing {name}.")
            _check_asset_meta(asset, f"Release {tag}:")
            destination = temp_dir / name
            client.download_asset(asset, destination)
            try:
                text = destination.read_text(encoding="utf-8")
            except (OSError, UnicodeError) as exc:
                raise SmokeError(
                    f"Release {tag}: cannot read {name}: {exc}"
                ) from exc
            if not text.strip():
                raise SmokeError(f"Release {tag}: {name} is empty.")
            texts[name] = text
        checksums = _parse_sha256sums(
            texts["SHA256SUMS.txt"], f"Release {tag}: SHA256SUMS.txt"
        )
        expected_images: List[str] = []
        for variant in PI_VARIANTS:
            expected_images.extend(
                _verify_pi_variant(
                    variant,
                    assets,
                    texts[f"image-info-{variant}.txt"],
                    texts[f"info-{variant}.txt"],
                    version,
                    checksums,
                    tag,
                )
            )
        expected_set = set(expected_images)
        missing_checksums = sorted(expected_set - set(checksums))
        if missing_checksums:
            raise SmokeError(
                f"Release {tag}: SHA256SUMS.txt has no line for: "
                + ", ".join(missing_checksums)
                + "."
            )
        extra_checksums = sorted(set(checksums) - expected_set)
        if extra_checksums:
            raise SmokeError(
                f"Release {tag}: SHA256SUMS.txt lists unexpected files: "
                + ", ".join(extra_checksums)
                + "."
            )
        pages_values = fetch_pages_values(client, pages_branch)
        check_pages_values(
            pages_values,
            f"{pages_branch}: _data/release.yml",
            expected_pi_image_tag=tag,
        )
        if seed_file is not None:
            try:
                seed_values = pages_tool.read_release_values(seed_file)
            except pages_tool.UpdateError as exc:
                raise SmokeError(f"Cannot read {seed_file}: {exc}") from exc
            check_pages_values(
                seed_values,
                str(seed_file),
                expected_pi_image_tag=tag,
            )
    finally:
        temp.cleanup()
    print(
        f"Published Pi image release OK: {tag}, images="
        + ", ".join(sorted(expected_set))
        + "."
    )
    return {
        "tag": tag,
        "date": pi_date,
        "images": sorted(expected_set),
    }


# FB Changed (20261226): the command line gives the release workflows one clear
# entry point for each smoke check stage.
def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(
        description=(
            "Check app archives, published app and Pi image release files, "
            "Pi installer files and GitHub Pages release values."
        )
    )
    subparsers = parser.add_subparsers(dest="command")
    archives = subparsers.add_parser(
        "archives", help="Check the four built release archives."
    )
    archives.add_argument("--dist", type=Path, required=True)
    archives.add_argument("--version", required=True)

    app_release = subparsers.add_parser(
        "app-release", help="Check a published app release and the Pages data."
    )
    app_release.add_argument("--repo", default="")
    app_release.add_argument("--tag", required=True)
    app_release.add_argument("--repo-root", type=Path, default=None)
    app_release.add_argument("--pages-branch", default="github_pages")

    pi_release = subparsers.add_parser(
        "pi-release", help="Check a published Pi image release and the Pages data."
    )
    pi_release.add_argument("--repo", default="")
    pi_release.add_argument("--tag", required=True)
    pi_release.add_argument("--version", required=True)
    pi_release.add_argument("--pages-branch", default="github_pages")
    pi_release.add_argument("--seed-file", type=Path, default=None)

    args = parser.parse_args(argv)
    try:
        if args.command == "archives":
            check_archives(args.dist, args.version)
        elif args.command == "app-release":
            client = GitHubClient(repo=args.repo or None)
            verify_app_release(
                client,
                args.tag,
                repo_root=args.repo_root,
                pages_branch=args.pages_branch,
            )
        elif args.command == "pi-release":
            client = GitHubClient(repo=args.repo or None)
            verify_pi_release(
                client,
                args.tag,
                args.version,
                pages_branch=args.pages_branch,
                seed_file=args.seed_file,
            )
        else:
            raise SmokeError(
                "Pass a command: archives, app-release or pi-release."
            )
    except SmokeError as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1
    except Exception as exc:
        print(f"Unexpected error: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
