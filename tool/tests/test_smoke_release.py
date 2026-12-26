#!/usr/bin/env python3
# FB Changed (20261226): added tests for the release smoke checks. The tests
# build small app archives from the real Moon picture and map data, check
# missing and corrupted files, check the Pi installer and image files, check the
# published app and Pi image release rules with a fake GitHub client, and check
# the GitHub Pages release value rules. They use only the standard library.

"""Tests for tool/smoke_release.py."""

import base64
import contextlib
import hashlib
import io
import json
import os
import shutil
import sys
import tarfile
import tempfile
import unittest
import urllib.error
import zipfile
from pathlib import Path
from unittest import mock

TOOL_DIR = Path(__file__).resolve().parents[1]
REPO_ROOT = TOOL_DIR.parent
if str(TOOL_DIR) not in sys.path:
    sys.path.insert(0, str(TOOL_DIR))

import smoke_release as smoke
import update_github_pages as pages_tool
import update_pi_release as pi_tool

VERSION = "1.2.3"
PI_TAG = "pi-image-release-2026-12-25-0.7.5"
PI_DATE = "2026-12-25"


def _quiet(function, *args, **kwargs):
    with contextlib.redirect_stdout(io.StringIO()):
        return function(*args, **kwargs)


def _asset_data(relative):
    return (REPO_ROOT / relative).read_bytes()


def _changed_asset_data(relative):
    if relative.endswith(".jpg"):
        return b"not a jpeg picture"
    if relative.endswith(".png"):
        return b"not a png picture"
    return json.dumps({"type": "NotFeatureCollection", "features": []}).encode("utf-8")


def _make_zip(path, entries):
    with zipfile.ZipFile(str(path), "w", zipfile.ZIP_DEFLATED) as archive:
        for name, data in entries:
            archive.writestr(name, data)


def _make_tar_gz(path, entries):
    with tarfile.open(str(path), "w:gz") as archive:
        for name, data, mode in entries:
            info = tarfile.TarInfo(name)
            info.size = len(data)
            info.mode = mode
            archive.addfile(info, io.BytesIO(data))


def _rewrite_zip_entry(path, target_name, data):
    with zipfile.ZipFile(str(path), "r") as archive:
        entries = [
            (info.filename, data if info.filename == target_name else archive.read(info))
            for info in archive.infolist()
            if not info.is_dir()
        ]
    _make_zip(path, entries)


def _rewrite_tar_entry(path, target_suffix, data):
    entries = []
    with tarfile.open(str(path), "r:gz") as archive:
        for member in archive.getmembers():
            if not member.isfile():
                continue
            handle = archive.extractfile(member)
            current = handle.read() if handle is not None else b""
            if handle is not None:
                handle.close()
            if member.name.endswith(target_suffix):
                current = data
            entries.append((member.name, current, member.mode))
    _make_tar_gz(path, entries)


def _make_windows_zip(path, version, skip=(), bad_asset=None):
    root = f"tempest-dashboard-{version}-windows-x64/"
    entries = [
        (root + "tempest_dashboard.exe", b"MZ test app"),
        (root + "flutter_windows.dll", b"test dll"),
        (root + "data/app.so", b"test app code"),
    ]
    for relative in smoke.REQUIRED_ASSETS:
        if relative in skip:
            continue
        data = (
            _changed_asset_data(relative)
            if relative == bad_asset
            else _asset_data(relative)
        )
        entries.append((root + "data/flutter_assets/" + relative, data))
    _make_zip(path, entries)


def _make_linux_tar_gz(path, version, kind, skip=(), bad_asset=None, executable=True):
    root = f"tempest-dashboard-{version}-{kind}/"
    entries = [
        (root + "tempest_dashboard", b"#!/bin/sh\n", 0o755 if executable else 0o644),
        (root + "lib/libflutter_linux_gtk.so", b"test flutter library", 0o644),
        (root + "lib/libapp.so", b"test app library", 0o644),
    ]
    for relative in smoke.REQUIRED_ASSETS:
        if relative in skip:
            continue
        data = (
            _changed_asset_data(relative)
            if relative == bad_asset
            else _asset_data(relative)
        )
        entries.append(
            (root + "data/flutter_assets/" + relative, data, 0o644)
        )
    _make_tar_gz(path, entries)


def _make_apk(path, skip=(), bad_asset=None, include_libapp=True):
    entries = [("AndroidManifest.xml", b"test manifest")]
    if include_libapp:
        entries.append(("lib/arm64-v8a/libapp.so", b"test app library"))
    for relative in smoke.REQUIRED_ASSETS:
        if relative in skip:
            continue
        data = (
            _changed_asset_data(relative)
            if relative == bad_asset
            else _asset_data(relative)
        )
        entries.append(("assets/flutter_assets/" + relative, data))
    _make_zip(path, entries)


def _make_dist(dist_dir, version):
    dist_dir.mkdir(parents=True, exist_ok=True)
    _make_windows_zip(
        dist_dir / smoke._asset_name(version, "windows"), version
    )
    _make_linux_tar_gz(
        dist_dir / smoke._asset_name(version, "linux-x64"), version, "linux-x64"
    )
    _make_linux_tar_gz(
        dist_dir / smoke._asset_name(version, "linux-arm64"), version, "linux-arm64"
    )
    _make_apk(dist_dir / smoke._asset_name(version, "android"))
    return dist_dir


def _pages_text(version, pi_tag=None, pi_date=None, label=None):
    if label is None:
        label = pages_tool.parse_version_tag(f"v{version}")[1]
    if pi_tag is None:
        pi_tag = f"pi-image-release-2026-12-25-{version}"
    if pi_date is None:
        pi_date = "2026-12-25"
    return (
        "# older value kept for history\n"
        '# version: "0.0.1"\n'
        f'version: "{version}"\n'
        f'version_label: "{label}"\n'
        f'pi_image_tag: "{pi_tag}"\n'
        f'pi_image_date: "{pi_date}"\n'
    )


class FakeClient:
    def __init__(self, releases=None, files=None, pages_text=""):
        self.releases = releases or {}
        self.files = files or {}
        self.pages_text = pages_text
        self.downloaded = []
        self.pages_requests = []

    def get_release(self, tag):
        if tag not in self.releases:
            raise smoke.SmokeError(f"Fake release {tag} is missing.")
        return json.loads(json.dumps(self.releases[tag]))

    def download_asset(self, asset, destination):
        name = asset.get("name")
        if name not in self.files:
            raise smoke.SmokeError(f"Fake asset {name} has no test data.")
        data = self.files[name]
        if asset.get("size") != len(data):
            raise smoke.SmokeError(f"{name}: fake size does not match the data.")
        destination.write_bytes(data)
        self.downloaded.append(name)
        return len(data)

    def get_file_text(self, ref, path):
        self.pages_requests.append((ref, path))
        return self.pages_text


class FakeResponse:
    def __init__(self, data):
        self.data = data
        self.position = 0

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc_value, traceback):
        return False

    def read(self, size=-1):
        if size is None or size < 0:
            chunk = self.data[self.position :]
            self.position = len(self.data)
            return chunk
        chunk = self.data[self.position : self.position + size]
        self.position += len(chunk)
        return chunk


class ArchiveCheckTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="smoke_archive_test_")
        self.root = Path(self.temp.name)
        self.dist = self.root / "dist"

    def tearDown(self):
        self.temp.cleanup()

    def test_valid_archives_pass(self):
        _make_dist(self.dist, VERSION)
        _quiet(smoke.check_archives, self.dist, VERSION)

    def test_missing_archive_fails(self):
        _make_dist(self.dist, VERSION)
        (self.dist / smoke._asset_name(VERSION, "android")).unlink()
        with self.assertRaisesRegex(smoke.SmokeError, "archive is missing"):
            _quiet(smoke.check_archives, self.dist, VERSION)

    def test_missing_moon_picture_fails(self):
        _make_dist(self.dist, VERSION)
        _make_windows_zip(
            self.dist / smoke._asset_name(VERSION, "windows"),
            VERSION,
            skip=("assets/moon/moon_near_side.jpg",),
        )
        with self.assertRaisesRegex(smoke.SmokeError, "moon_near_side.jpg"):
            _quiet(smoke.check_archives, self.dist, VERSION)

    def test_missing_map_data_fails(self):
        _make_dist(self.dist, VERSION)
        _make_linux_tar_gz(
            self.dist / smoke._asset_name(VERSION, "linux-x64"),
            VERSION,
            "linux-x64",
            skip=("assets/map/ne_110m_land.geojson",),
        )
        with self.assertRaisesRegex(smoke.SmokeError, "ne_110m_land.geojson"):
            _quiet(smoke.check_archives, self.dist, VERSION)

    def test_bad_moon_picture_fails(self):
        _make_dist(self.dist, VERSION)
        _make_windows_zip(
            self.dist / smoke._asset_name(VERSION, "windows"),
            VERSION,
            bad_asset="assets/moon/moon_near_side.jpg",
        )
        with self.assertRaisesRegex(smoke.SmokeError, "not a valid JPEG"):
            _quiet(smoke.check_archives, self.dist, VERSION)

    def test_bad_map_json_fails(self):
        _make_dist(self.dist, VERSION)
        _make_apk(
            self.dist / smoke._asset_name(VERSION, "android"),
            bad_asset="assets/map/ne_110m_admin_0_boundary_lines_land.geojson",
        )
        with self.assertRaisesRegex(smoke.SmokeError, "FeatureCollection"):
            _quiet(smoke.check_archives, self.dist, VERSION)

    def test_linux_executable_mode_fails(self):
        _make_dist(self.dist, VERSION)
        _make_linux_tar_gz(
            self.dist / smoke._asset_name(VERSION, "linux-arm64"),
            VERSION,
            "linux-arm64",
            executable=False,
        )
        with self.assertRaisesRegex(smoke.SmokeError, "not executable"):
            _quiet(smoke.check_archives, self.dist, VERSION)

    def test_android_without_libapp_fails(self):
        _make_dist(self.dist, VERSION)
        _make_apk(
            self.dist / smoke._asset_name(VERSION, "android"),
            include_libapp=False,
        )
        with self.assertRaisesRegex(smoke.SmokeError, "libapp.so"):
            _quiet(smoke.check_archives, self.dist, VERSION)

    def test_swapped_moon_picture_fails(self):
        _make_dist(self.dist, VERSION)
        path = self.dist / smoke._asset_name(VERSION, "windows")
        _rewrite_zip_entry(
            path,
            f"tempest-dashboard-{VERSION}-windows-x64/data/flutter_assets/"
            "assets/moon/moon_near_side.jpg",
            _asset_data("assets/earth/earth_day.jpg"),
        )
        with self.assertRaisesRegex(
            smoke.SmokeError, "does not match the repository asset"
        ):
            _quiet(smoke.check_archives, self.dist, VERSION)

    def test_swapped_map_data_fails(self):
        _make_dist(self.dist, VERSION)
        path = self.dist / smoke._asset_name(VERSION, "linux-x64")
        _rewrite_tar_entry(
            path,
            "assets/map/ne_110m_land.geojson",
            _asset_data("assets/map/ne_110m_admin_0_boundary_lines_land.geojson"),
        )
        with self.assertRaisesRegex(
            smoke.SmokeError, "does not match the repository asset"
        ):
            _quiet(smoke.check_archives, self.dist, VERSION)

    def test_empty_map_feature_collection_fails(self):
        _make_dist(self.dist, VERSION)
        path = self.dist / smoke._asset_name(VERSION, "android")
        _rewrite_zip_entry(
            path,
            "assets/flutter_assets/assets/map/ne_110m_land.geojson",
            b'{"type":"FeatureCollection","features":[]}',
        )
        with self.assertRaisesRegex(smoke.SmokeError, "map data has no features"):
            _quiet(smoke.check_archives, self.dist, VERSION)


class PiFilesTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="smoke_pi_files_test_")
        self.root = Path(self.temp.name)
        self.files = (
            pi_tool.INSTALL_SCRIPT,
            pi_tool.STAGE_RUN,
            pi_tool.STAGE_CHROOT,
            pi_tool.START_HERE,
            pi_tool.VERIFY_ROOTFS,
            pi_tool.IMAGE_README,
        )
        for relative in self.files:
            source = REPO_ROOT / relative
            target = self.root / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(str(source), str(target))

    def tearDown(self):
        self.temp.cleanup()

    def test_current_repository_pi_files_pass(self):
        version, _, sha256 = pi_tool.read_active_version(REPO_ROOT)
        _quiet(smoke.check_pi_files, REPO_ROOT, version, sha256)

    def test_copied_pi_files_pass(self):
        version, _, sha256 = pi_tool.read_active_version(self.root)
        _quiet(smoke.check_pi_files, self.root, version, sha256)

    def test_wrong_sha_fails(self):
        version, _, _ = pi_tool.read_active_version(self.root)
        with self.assertRaisesRegex(smoke.SmokeError, "SHA-256"):
            _quiet(smoke.check_pi_files, self.root, version, "0" * 64)

    def test_stale_verify_script_fails(self):
        version, _, sha256 = pi_tool.read_active_version(self.root)
        path = self.root / pi_tool.VERIFY_ROOTFS
        text = path.read_text(encoding="utf-8")
        escaped = version.replace(".", r"\.")
        active = f"grep -q '^tempest_dashboard={escaped}$' \"${{METAFILE}}\""
        path.write_text(text.replace(active, "# removed for test"), encoding="utf-8")
        with self.assertRaisesRegex(smoke.SmokeError, "version check"):
            _quiet(smoke.check_pi_files, self.root, version, sha256)

    def test_commented_old_readme_text_does_not_count(self):
        version, _, sha256 = pi_tool.read_active_version(self.root)
        path = self.root / pi_tool.IMAGE_README
        text = path.read_text(encoding="utf-8")
        active = (
            f"- **Tempest Dashboard {version}** - the Flutter dashboard from this project."
        )
        path.write_text(
            text.replace(active, f"<!-- {active} -->"), encoding="utf-8"
        )
        with self.assertRaisesRegex(smoke.SmokeError, "guide text"):
            _quiet(smoke.check_pi_files, self.root, version, sha256)


class PagesValueTests(unittest.TestCase):
    def test_valid_values_pass(self):
        values = {
            "version": "0.7.4",
            "version_label": "v0.7.4 Beta",
            "pi_image_tag": "pi-image-release-2026-12-25-0.7.4",
            "pi_image_date": "2026-12-25",
        }
        _quiet(
            smoke.check_pages_values,
            values,
            "test",
            expected_version="0.7.4",
            expected_pi_image_tag="pi-image-release-2026-12-25-0.7.4",
        )

    def test_parse_ignores_commented_values(self):
        values = smoke.parse_release_values_text(
            _pages_text("0.7.4"), "test"
        )
        self.assertEqual(values["version"], "0.7.4")
        self.assertEqual(values["version_label"], "v0.7.4 Beta")

    def test_duplicate_active_value_fails(self):
        text = _pages_text("0.7.4") + 'version: "0.7.4"\n'
        with self.assertRaisesRegex(smoke.SmokeError, "duplicate active value"):
            smoke.parse_release_values_text(text, "test")

    def test_missing_value_fails(self):
        values = {
            "version": "0.7.4",
            "version_label": "v0.7.4 Beta",
            "pi_image_tag": "pi-image-release-2026-12-25-0.7.4",
            "pi_image_date": "2026-12-25",
        }
        del values["pi_image_date"]
        with self.assertRaisesRegex(smoke.SmokeError, "missing release values"):
            _quiet(smoke.check_pages_values, values, "test")

    def test_wrong_label_fails(self):
        values = {
            "version": "0.7.4",
            "version_label": "v0.7.4 Alpha",
            "pi_image_tag": "pi-image-release-2026-12-25-0.7.4",
            "pi_image_date": "2026-12-25",
        }
        with self.assertRaisesRegex(smoke.SmokeError, "version_label"):
            _quiet(smoke.check_pages_values, values, "test")

    def test_wrong_pi_date_fails(self):
        values = {
            "version": "0.7.4",
            "version_label": "v0.7.4 Beta",
            "pi_image_tag": "pi-image-release-2026-12-25-0.7.4",
            "pi_image_date": "2026-12-24",
        }
        with self.assertRaisesRegex(smoke.SmokeError, "pi_image_date"):
            _quiet(smoke.check_pages_values, values, "test")

    def test_wrong_expected_values_fail(self):
        values = {
            "version": "0.7.4",
            "version_label": "v0.7.4 Beta",
            "pi_image_tag": "pi-image-release-2026-12-25-0.7.4",
            "pi_image_date": "2026-12-25",
        }
        with self.assertRaisesRegex(smoke.SmokeError, "expected 0.7.5"):
            _quiet(
                smoke.check_pages_values,
                values,
                "test",
                expected_version="0.7.5",
            )
        with self.assertRaisesRegex(smoke.SmokeError, "expected"):
            _quiet(
                smoke.check_pages_values,
                values,
                "test",
                expected_pi_image_tag="pi-image-release-2026-12-25-0.7.5",
            )


class GitHubClientTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="smoke_client_test_")
        self.root = Path(self.temp.name)

    def tearDown(self):
        self.temp.cleanup()

    def test_bad_repo_fails(self):
        with mock.patch.dict(os.environ, {"GITHUB_REPOSITORY": "not-a-repo"}):
            with self.assertRaisesRegex(smoke.SmokeError, "owner/name"):
                smoke.GitHubClient()

    def test_get_release_sends_token_and_reads_json(self):
        release = {"tag_name": "v1.2.3", "name": "Test", "assets": []}
        response = FakeResponse(json.dumps(release).encode("utf-8"))
        with mock.patch.object(
            smoke.urllib.request, "urlopen", return_value=response
        ) as urlopen:
            client = smoke.GitHubClient(repo="owner/repo", token="secret-token")
            result = client.get_release("v1.2.3")
        self.assertEqual(result["tag_name"], "v1.2.3")
        request = urlopen.call_args[0][0]
        self.assertTrue(
            request.full_url.endswith("/repos/owner/repo/releases/tags/v1.2.3")
        )
        self.assertEqual(request.get_header("Authorization"), "Bearer secret-token")

    def test_get_file_text_decodes_base64(self):
        payload = {"type": "file", "encoding": "base64", "content": base64.b64encode(b"version: \"0.7.4\"\n").decode("ascii")}
        response = FakeResponse(json.dumps(payload).encode("utf-8"))
        with mock.patch.object(
            smoke.urllib.request, "urlopen", return_value=response
        ) as urlopen:
            client = smoke.GitHubClient(repo="owner/repo")
            text = client.get_file_text("github_pages", "_data/release.yml")
        self.assertEqual(text, "version: \"0.7.4\"\n")
        request = urlopen.call_args[0][0]
        self.assertIn("/contents/_data/release.yml?ref=github_pages", request.full_url)

    def test_download_asset_streams_without_token(self):
        destination = self.root / "file.bin"
        asset = {
            "name": "file.bin",
            "size": 5,
            "browser_download_url": "https://github.com/owner/repo/releases/download/v1/file.bin",
        }
        response = FakeResponse(b"hello")
        with mock.patch.object(
            smoke.urllib.request, "urlopen", return_value=response
        ) as urlopen:
            client = smoke.GitHubClient(repo="owner/repo", token="secret-token")
            size = client.download_asset(asset, destination)
        self.assertEqual(size, 5)
        self.assertEqual(destination.read_bytes(), b"hello")
        request = urlopen.call_args[0][0]
        self.assertIsNone(request.get_header("Authorization"))

    def test_download_asset_size_mismatch_fails(self):
        destination = self.root / "file.bin"
        asset = {
            "name": "file.bin",
            "size": 6,
            "browser_download_url": "https://github.com/owner/repo/releases/download/v1/file.bin",
        }
        response = FakeResponse(b"hello")
        with mock.patch.object(
            smoke.urllib.request, "urlopen", return_value=response
        ):
            client = smoke.GitHubClient(repo="owner/repo")
            with self.assertRaisesRegex(smoke.SmokeError, "downloaded 5 bytes"):
                client.download_asset(asset, destination)
        self.assertFalse(destination.exists())

    def test_download_asset_rejects_non_github_url(self):
        asset = {
            "name": "file.bin",
            "size": 5,
            "browser_download_url": "https://example.com/file.bin",
        }
        client = smoke.GitHubClient(repo="owner/repo")
        with self.assertRaisesRegex(smoke.SmokeError, "not a GitHub"):
            client.download_asset(asset, self.root / "file.bin")

    def test_api_http_error_is_clear(self):
        error = urllib.error.HTTPError(
            "https://api.github.com/repos/owner/repo/releases/tags/v1",
            404,
            "Not Found",
            {},
            None,
        )
        with mock.patch.object(smoke.urllib.request, "urlopen", side_effect=error):
            client = smoke.GitHubClient(repo="owner/repo")
            with self.assertRaisesRegex(smoke.SmokeError, "failed \\(404\\)"):
                client.get_release("v1")


def _copy_pi_files(destination):
    for relative in (
        pi_tool.INSTALL_SCRIPT,
        pi_tool.STAGE_RUN,
        pi_tool.STAGE_CHROOT,
        pi_tool.START_HERE,
        pi_tool.VERIFY_ROOTFS,
        pi_tool.IMAGE_README,
    ):
        target = destination / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(str(REPO_ROOT / relative), str(target))


def _next_version():
    version, _, _ = pi_tool.read_active_version(REPO_ROOT)
    major, minor, patch = [int(part) for part in version.split(".")]
    return f"{major}.{minor}.{patch + 1}"


class AppReleaseTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="smoke_app_release_test_")
        self.root = Path(self.temp.name)
        self.version = _next_version()
        self.tag = f"v{self.version}"
        self.dist = _make_dist(self.root / "dist", self.version)
        self.files = {
            path.name: path.read_bytes()
            for path in self.dist.iterdir()
            if path.is_file()
        }
        self.pi_root = self.root / "repo"
        _copy_pi_files(self.pi_root)
        arm64_name = smoke._asset_name(self.version, "linux-arm64")
        self.arm64_sha = hashlib.sha256(self.files[arm64_name]).hexdigest()
        _quiet(
            pi_tool.update,
            self.pi_root,
            self.version,
            self.arm64_sha,
            "20261226",
        )
        self.label = pages_tool.parse_version_tag(self.tag)[1]
        self.pages = _pages_text(
            self.version,
            pi_tag=f"pi-image-release-2026-12-25-{self.version}",
        )

    def tearDown(self):
        self.temp.cleanup()

    def _client(self, version=None, include=(), drop=()):
        version = version or self.version
        assets = []
        files = {}
        for kind, _ in smoke.APP_ARCHIVES:
            name = smoke._asset_name(version, kind)
            if name in drop:
                continue
            data = self.files[name]
            assets.append(
                {
                    "name": name,
                    "size": len(data),
                    "state": "uploaded",
                    "browser_download_url": (
                        "https://github.com/owner/repo/releases/download/"
                        f"{self.tag}/{name}"
                    ),
                }
            )
            files[name] = data
        release = {
            "tag_name": self.tag,
            "name": f"Tempest Dashboard {self.label[1:]}",
            "draft": False,
            "prerelease": False,
            "assets": assets,
        }
        pi_tag = f"pi-image-release-2026-12-25-{self.version}"
        pi_release = {
            "tag_name": pi_tag,
            "name": f"Raspberry Pi OS 64-bit SD images - 2026-12-25-{self.version}",
            "draft": False,
            "prerelease": True,
            "assets": [],
        }
        return FakeClient({self.tag: release, pi_tag: pi_release}, files, self.pages)

    def test_valid_app_release_passes(self):
        client = self._client()
        result = _quiet(
            smoke.verify_app_release,
            client,
            self.tag,
            repo_root=self.pi_root,
        )
        self.assertEqual(result["version"], self.version)
        self.assertEqual(result["arm64_sha256"], self.arm64_sha)
        self.assertEqual(len(client.downloaded), 4)
        self.assertEqual(
            client.pages_requests, [("github_pages", "_data/release.yml")]
        )

    def test_app_release_without_pi_root_passes(self):
        client = self._client()
        _quiet(smoke.verify_app_release, client, self.tag)

    def test_missing_asset_fails(self):
        client = self._client(
            drop=(smoke._asset_name(self.version, "android"),)
        )
        with self.assertRaisesRegex(smoke.SmokeError, "missing asset"):
            _quiet(
                smoke.verify_app_release,
                client,
                self.tag,
                repo_root=self.pi_root,
            )

    def test_wrong_title_fails(self):
        client = self._client()
        release = client.releases[self.tag]
        release["name"] = "Tempest Dashboard Wrong"
        with self.assertRaisesRegex(smoke.SmokeError, "title"):
            _quiet(smoke.verify_app_release, client, self.tag)

    def test_draft_and_prerelease_fail(self):
        for field, message in (
            ("draft", "draft"),
            ("prerelease", "pre-release"),
        ):
            client = self._client()
            client.releases[self.tag][field] = True
            with self.assertRaisesRegex(smoke.SmokeError, message):
                _quiet(smoke.verify_app_release, client, self.tag)

    def test_invalid_tag_fails(self):
        with self.assertRaisesRegex(smoke.SmokeError, "tag is not valid"):
            _quiet(smoke.verify_app_release, self._client(), "not-a-tag")

    def test_stale_pi_files_fail(self):
        stale_root = self.root / "stale"
        _copy_pi_files(stale_root)
        with self.assertRaisesRegex(smoke.SmokeError, "active version"):
            _quiet(
                smoke.verify_app_release,
                self._client(),
                self.tag,
                repo_root=stale_root,
            )

    def test_pages_version_mismatch_fails(self):
        client = self._client()
        client.pages_text = _pages_text("1.2.2")
        with self.assertRaisesRegex(smoke.SmokeError, "expected"):
            _quiet(smoke.verify_app_release, client, self.tag)

    def test_pages_missing_pi_release_fails(self):
        client = self._client()
        pi_tag = f"pi-image-release-2026-12-25-{self.version}"
        del client.releases[pi_tag]
        with self.assertRaisesRegex(smoke.SmokeError, "is missing"):
            _quiet(smoke.verify_app_release, client, self.tag)

    def test_pages_pi_release_not_prerelease_fails(self):
        client = self._client()
        pi_tag = f"pi-image-release-2026-12-25-{self.version}"
        client.releases[pi_tag]["prerelease"] = False
        with self.assertRaisesRegex(smoke.SmokeError, "not a pre-release"):
            _quiet(smoke.verify_app_release, client, self.tag)

    def test_bad_archive_download_fails(self):
        client = self._client()
        windows = smoke._asset_name(self.version, "windows")
        bad_path = self.root / windows
        _make_windows_zip(
            bad_path,
            self.version,
            skip=("assets/moon/moon_near_side.jpg",),
        )
        client.files[windows] = bad_path.read_bytes()
        for asset in client.releases[self.tag]["assets"]:
            if asset["name"] == windows:
                asset["size"] = len(client.files[windows])
        with self.assertRaisesRegex(smoke.SmokeError, "moon_near_side.jpg"):
            _quiet(smoke.verify_app_release, client, self.tag)


def _pi_release_fixture(
    version="0.7.5",
    split=False,
    tag=PI_TAG,
    omit_checksum=None,
    extra_checksum=None,
    bad_checksum_line=False,
):
    files = {}
    assets = []
    checksum_lines = []

    def add_text(name, text):
        data = text.encode("utf-8")
        files[name] = data
        assets.append(
            {
                "name": name,
                "size": len(data),
                "state": "uploaded",
                "browser_download_url": (
                    f"https://github.com/owner/repo/releases/download/{tag}/{name}"
                ),
            }
        )

    def add_image(name, size):
        digest = hashlib.sha256(name.encode("utf-8")).hexdigest()
        assets.append(
            {
                "name": name,
                "size": size,
                "state": "uploaded",
                "browser_download_url": (
                    f"https://github.com/owner/repo/releases/download/{tag}/{name}"
                ),
            }
        )
        if name != omit_checksum:
            checksum_lines.append(f"{digest}  {name}")

    for variant in smoke.PI_VARIANTS:
        image_name = f"tempest-console-{variant}-arm64.img.xz"
        add_text(
            f"image-info-{variant}.txt",
            f"tempest_dashboard={version}\nwfpiconsole=v26.4.2\nbase={variant}\n",
        )
        if split:
            add_text(
                f"info-{variant}.txt",
                f"split=yes\nasset_base={image_name}\noriginal_size=30\n",
            )
            add_image(image_name + ".part-00", 10)
            add_image(image_name + ".part-01", 20)
        else:
            add_text(
                f"info-{variant}.txt",
                f"split=no\nasset={image_name}\nsize=1234\n",
            )
            add_image(image_name, 1234)
    if extra_checksum:
        checksum_lines.append(extra_checksum)
    checksum_text = "\n".join(checksum_lines) + "\n"
    if bad_checksum_line:
        checksum_text = "not-a-checksum-line\n"
    add_text("SHA256SUMS.txt", checksum_text)
    release = {
        "tag_name": tag,
        "name": (
            "Raspberry Pi OS 64-bit SD images - "
            + tag[len("pi-image-release-") :]
        ),
        "draft": False,
        "prerelease": True,
        "assets": assets,
    }
    pages = _pages_text(
        version,
        pi_tag=tag,
        pi_date=PI_DATE,
    )
    return FakeClient({tag: release}, files, pages)


class PiReleaseTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="smoke_pi_release_test_")
        self.root = Path(self.temp.name)

    def tearDown(self):
        self.temp.cleanup()

    def test_valid_pi_release_passes(self):
        client = _pi_release_fixture()
        result = _quiet(
            smoke.verify_pi_release,
            client,
            PI_TAG,
            "0.7.5",
            pages_branch="github_pages",
        )
        self.assertEqual(result["tag"], PI_TAG)
        self.assertEqual(result["date"], PI_DATE)
        self.assertEqual(
            result["images"],
            [
                "tempest-console-bookworm-arm64.img.xz",
                "tempest-console-trixie-arm64.img.xz",
            ],
        )
        self.assertEqual(
            client.pages_requests, [("github_pages", "_data/release.yml")]
        )

    def test_split_image_release_passes(self):
        client = _pi_release_fixture(split=True)
        result = _quiet(smoke.verify_pi_release, client, PI_TAG, "0.7.5")
        self.assertIn(
            "tempest-console-trixie-arm64.img.xz.part-00", result["images"]
        )
        self.assertIn(
            "tempest-console-bookworm-arm64.img.xz.part-01", result["images"]
        )

    def test_seed_file_checked(self):
        client = _pi_release_fixture()
        seed = self.root / "release.yml"
        seed.write_text(
            _pages_text("0.8.0", pi_tag=PI_TAG, pi_date=PI_DATE),
            encoding="utf-8",
        )
        _quiet(
            smoke.verify_pi_release,
            client,
            PI_TAG,
            "0.7.5",
            seed_file=seed,
        )
        bad_seed = self.root / "bad-release.yml"
        bad_seed.write_text(
            _pages_text(
                "0.8.0",
                pi_tag="pi-image-release-2026-12-25-0.8.0",
                pi_date=PI_DATE,
            ),
            encoding="utf-8",
        )
        with self.assertRaisesRegex(smoke.SmokeError, "expected"):
            _quiet(
                smoke.verify_pi_release,
                client,
                PI_TAG,
                "0.7.5",
                seed_file=bad_seed,
            )

    def test_not_prerelease_fails(self):
        client = _pi_release_fixture()
        client.releases[PI_TAG]["prerelease"] = False
        with self.assertRaisesRegex(smoke.SmokeError, "not a pre-release"):
            _quiet(smoke.verify_pi_release, client, PI_TAG, "0.7.5")

    def test_wrong_image_info_version_fails(self):
        client = _pi_release_fixture(version="0.7.4")
        with self.assertRaisesRegex(smoke.SmokeError, "tempest_dashboard"):
            _quiet(smoke.verify_pi_release, client, PI_TAG, "0.7.5")

    def test_missing_image_file_fails(self):
        client = _pi_release_fixture()
        assets = client.releases[PI_TAG]["assets"]
        client.releases[PI_TAG]["assets"] = [
            asset
            for asset in assets
            if asset["name"]
            != "tempest-console-bookworm-arm64.img.xz"
        ]
        with self.assertRaisesRegex(smoke.SmokeError, "missing image file"):
            _quiet(smoke.verify_pi_release, client, PI_TAG, "0.7.5")

    def test_image_size_mismatch_fails(self):
        client = _pi_release_fixture()
        for asset in client.releases[PI_TAG]["assets"]:
            if asset["name"] == "tempest-console-trixie-arm64.img.xz":
                asset["size"] = 9999
        with self.assertRaisesRegex(smoke.SmokeError, "image file size"):
            _quiet(smoke.verify_pi_release, client, PI_TAG, "0.7.5")

    def test_missing_checksum_entry_fails(self):
        client = _pi_release_fixture(
            omit_checksum="tempest-console-bookworm-arm64.img.xz"
        )
        with self.assertRaisesRegex(smoke.SmokeError, "SHA256SUMS.txt has no line"):
            _quiet(smoke.verify_pi_release, client, PI_TAG, "0.7.5")

    def test_extra_checksum_entry_fails(self):
        client = _pi_release_fixture(
            extra_checksum="a" * 64 + "  extra-file.bin"
        )
        with self.assertRaisesRegex(smoke.SmokeError, "unexpected files"):
            _quiet(smoke.verify_pi_release, client, PI_TAG, "0.7.5")

    def test_bad_checksum_line_fails(self):
        client = _pi_release_fixture(bad_checksum_line=True)
        with self.assertRaisesRegex(smoke.SmokeError, "bad checksum line"):
            _quiet(smoke.verify_pi_release, client, PI_TAG, "0.7.5")

    def test_split_part_order_and_total_fail(self):
        client = _pi_release_fixture(split=True)
        for asset in client.releases[PI_TAG]["assets"]:
            if asset["name"].endswith(".part-01"):
                asset["name"] = asset["name"][:-2] + "02"
                break
        with self.assertRaisesRegex(smoke.SmokeError, "numbered from 00"):
            _quiet(smoke.verify_pi_release, client, PI_TAG, "0.7.5")

        client = _pi_release_fixture(split=True)
        for asset in client.releases[PI_TAG]["assets"]:
            if asset["name"].endswith(".part-01"):
                asset["size"] = 21
                break
        with self.assertRaisesRegex(smoke.SmokeError, "split image parts total"):
            _quiet(smoke.verify_pi_release, client, PI_TAG, "0.7.5")

    def test_pages_pi_tag_mismatch_fails(self):
        client = _pi_release_fixture()
        client.pages_text = _pages_text(
            "0.7.5",
            pi_tag="pi-image-release-2026-12-25-0.7.4",
            pi_date=PI_DATE,
        )
        with self.assertRaisesRegex(smoke.SmokeError, "expected"):
            _quiet(smoke.verify_pi_release, client, PI_TAG, "0.7.5")


class CommandLineTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="smoke_cli_test_")
        self.root = Path(self.temp.name)

    def tearDown(self):
        self.temp.cleanup()

    def test_archives_command_passes(self):
        dist = _make_dist(self.root / "dist", VERSION)
        result = _quiet(
            smoke.main,
            ["archives", "--dist", str(dist), "--version", VERSION],
        )
        self.assertEqual(result, 0)

    def test_missing_command_fails(self):
        with contextlib.redirect_stderr(io.StringIO()):
            result = smoke.main([])
        self.assertEqual(result, 1)


if __name__ == "__main__":
    unittest.main()
