#!/usr/bin/env python3
# FB Changed (20261230): added this branch sync helper. It updates the local
# main and github_pages branches from origin with a plain git pull, then
# returns to the branch that was checked out before. It refuses to work in a
# dirty tree or a detached HEAD state, and any git or validation error stops
# the sync with a clear message. The checks use only the Python standard
# library.

"""Sync local main and github_pages branches from origin safely."""

from __future__ import annotations

import argparse
import re
import subprocess
import sys
from pathlib import Path

# FB Changed (20261230): a safe git branch name for checkout and pull.
BRANCH_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._/-]*$")


class SyncError(Exception):
    """Raised when the branches cannot be read or updated."""


def _valid_branch_name(branch: str) -> bool:
    """Return True when a branch name is safe to pass to git.

    FB Changed (20261230): added this check before any git branch command.
    """
    if not BRANCH_RE.fullmatch(branch):
        return False
    if branch.endswith(("/", ".")) or branch.endswith(".lock"):
        return False
    if ".." in branch or "@{" in branch or "//" in branch:
        return False
    return not any(part in ("", ".", "..") or part.startswith(".") for part in branch.split("/"))


def _git(repo: Path, args: list[str], check: bool = True) -> subprocess.CompletedProcess[str]:
    """Run git in the repository folder and capture its output.

    FB Changed (20261230): one place for the git calls, with captured errors
    and no shell, so a branch name cannot inject a command.
    """
    try:
        result = subprocess.run(
            ["git", *args],
            cwd=str(repo),
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
    except OSError as exc:
        raise SyncError(f"Cannot run git: {exc}") from exc
    if check and result.returncode != 0:
        detail = (result.stderr or result.stdout or "").strip()
        raise SyncError(f"git {' '.join(args)} failed: {detail}")
    return result


def _current_branch(repo: Path) -> str:
    """Return the checked out branch name.

    FB Changed (20261230): a detached HEAD cannot be restored after the sync,
    so it is refused with a clear message.
    """
    result = _git(repo, ["rev-parse", "--abbrev-ref", "HEAD"])
    branch = result.stdout.strip()
    if branch == "HEAD" or not branch:
        raise SyncError(
            "The repository is in detached HEAD state. Check out a branch first."
        )
    return branch


def _branch_exists(repo: Path, branch: str) -> bool:
    """Return True when the local branch exists.

    FB Changed (20261230): added this check before switching branches.
    """
    result = _git(
        repo,
        ["show-ref", "--verify", "--quiet", f"refs/heads/{branch}"],
        check=False,
    )
    if result.returncode == 0:
        return True
    if result.returncode == 1:
        return False
    detail = (result.stderr or result.stdout or "").strip()
    raise SyncError(f"Cannot read local branches: {detail}")


def _require_clean_tree(repo: Path) -> None:
    """Stop when the working tree has uncommitted changes.

    FB Changed (20261230): a pull or checkout with local changes can fail or
    mix changes into another branch, so the sync refuses a dirty tree.
    """
    result = _git(repo, ["status", "--porcelain"])
    if result.stdout.strip():
        raise SyncError(
            "The working tree has uncommitted changes. Commit or stash them "
            "before syncing the branches."
        )


def sync_branches(
    repo: Path, main: str = "main", pages: str = "github_pages"
) -> list[str]:
    """Pull main and pages from origin, then return to the first branch.

    FB Changed (20261230): updated both branches with plain
    `git pull origin <branch>` calls. The original branch is restored in a
    finally block, also when a pull fails.
    """
    repo = Path(repo)
    if not repo.is_dir():
        raise SyncError(f"The repository folder does not exist: {repo}")
    for label, branch in (("main", main), ("pages", pages)):
        if not _valid_branch_name(branch):
            raise SyncError(f"The {label} branch name '{branch}' is not valid.")
    if main == pages:
        raise SyncError("The main and pages branch names must be different.")
    _require_clean_tree(repo)
    original = _current_branch(repo)
    for branch in (main, pages):
        if not _branch_exists(repo, branch):
            raise SyncError(f"The local branch '{branch}' does not exist.")
    synced: list[str] = []
    try:
        for branch in (main, pages):
            if _current_branch(repo) != branch:
                _git(repo, ["checkout", branch])
                print(f"Switched to branch '{branch}'.")
            print(f"Pulling '{branch}' from origin...")
            _git(repo, ["pull", "origin", branch])
            synced.append(branch)
            print(f"Synced '{branch}' with origin/{branch}.")
    finally:
        active_error = sys.exc_info()[0]
        try:
            current = _current_branch(repo)
        except SyncError:
            current = ""
        if current and current != original:
            try:
                _git(repo, ["checkout", original])
                print(f"Returned to branch '{original}'.")
            except SyncError as exc:
                if active_error is None:
                    raise
                print(
                    f"Warning: could not return to branch '{original}': {exc}",
                    file=sys.stderr,
                )
    return synced


def main(argv: list[str] | None = None) -> int:
    """Parse arguments and run the branch sync with clear error handling.

    FB Changed (20261230): added the command line entry point.
    """
    parser = argparse.ArgumentParser(
        description=(
            "Pull the local main and github_pages branches from origin, then "
            "return to the original branch."
        )
    )
    parser.add_argument(
        "--repo",
        type=Path,
        default=Path.cwd(),
        help="Folder of the git repository. Default: the current folder.",
    )
    parser.add_argument(
        "--main", default="main", help="Name of the main branch. Default: main."
    )
    parser.add_argument(
        "--pages",
        default="github_pages",
        help="Name of the GitHub Pages branch. Default: github_pages.",
    )
    args = parser.parse_args(argv)
    try:
        synced = sync_branches(args.repo, args.main, args.pages)
    except SyncError as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1
    except Exception as exc:
        print(f"Error: the branch sync failed: {exc}", file=sys.stderr)
        return 1
    print("Synced: " + ", ".join(synced) + ".")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
