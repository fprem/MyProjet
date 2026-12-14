"""Turn the command-line target (a folder or a GitHub URL) into a folder."""

from __future__ import annotations

import re
import subprocess
import tempfile
from collections.abc import Iterator
from contextlib import contextmanager
from pathlib import Path

_GITHUB = re.compile(
    r"^(?:https?://)?(?:www\.)?github\.com[/:]"
    r"(?P<owner>[\w.-]+)/(?P<repo>[\w.-]+?)(?:\.git)?(?:/.*)?$"
)
_GITHUB_SSH = re.compile(r"^git@github\.com:(?P<owner>[\w.-]+)/(?P<repo>[\w.-]+?)(?:\.git)?$")


class TargetError(Exception):
    """The target cannot be read."""


def github_clone_url(target: str) -> str | None:
    match = _GITHUB_SSH.match(target) or _GITHUB.match(target)
    if not match:
        return None
    return f"https://github.com/{match['owner']}/{match['repo']}.git"


def clone_repo(url: str, dest: Path) -> None:
    # Full history is kept on purpose: the git history is one of the signals.
    # Blobs of old commits are fetched on demand, which keeps the clone small.
    result = subprocess.run(
        ["git", "clone", "--quiet", "--filter=blob:none", url, str(dest)],
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        raise TargetError(f"Could not clone {url}: {result.stderr.strip()}")


@contextmanager
def open_target(target: str) -> Iterator[Path]:
    local = Path(target).expanduser()
    if target and local.is_dir():
        yield local
        return
    url = github_clone_url(target)
    if url is None:
        raise TargetError(f"{target!r} is not a folder or a GitHub URL")
    with tempfile.TemporaryDirectory(prefix="aidetect-") as tmp:
        dest = Path(tmp) / "repo"
        clone_repo(url, dest)
        yield dest
