import subprocess
from pathlib import Path

import pytest


def git(repo: Path, *args: str) -> None:
    subprocess.run(
        ["git", "-C", str(repo), *args],
        check=True,
        capture_output=True,
        env={
            "GIT_AUTHOR_NAME": "Ada",
            "GIT_AUTHOR_EMAIL": "ada@example.com",
            "GIT_COMMITTER_NAME": "Ada",
            "GIT_COMMITTER_EMAIL": "ada@example.com",
            "HOME": str(repo),
            "PATH": "/usr/bin:/bin:/usr/local/bin",
        },
    )


@pytest.fixture
def sample_project(tmp_path: Path) -> Path:
    """A small git repository with code, text, an image and noise to skip."""
    repo = tmp_path / "project"
    (repo / "src").mkdir(parents=True)
    (repo / "src" / "app.py").write_text("def add(a, b):\n    return a + b\n")
    (repo / "README.md").write_text("# Sample\n\nA sample project.\n")
    (repo / "logo.png").write_bytes(b"\x89PNG\r\n\x1a\n" + b"\x00" * 16)
    (repo / "node_modules" / "lib").mkdir(parents=True)
    (repo / "node_modules" / "lib" / "index.js").write_text("module.exports = 1\n")
    (repo / "package-lock.json").write_text("{}\n")
    (repo / "data.bin").write_bytes(b"\x00\x01\x02\xff" * 10)
    git(repo, "init", "-q", "-b", "main")
    git(repo, "add", ".")
    git(repo, "commit", "-q", "-m", "First commit")
    return repo


def commit(repo: Path, files: dict[str, str], message: str,
           author: str = "Ada <ada@example.com>") -> None:
    for name, content in files.items():
        path = repo / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content)
    git(repo, "add", ".")
    git(repo, "commit", "-q", "--author", author, "-m", message)


@pytest.fixture
def mixed_history(tmp_path: Path) -> Path:
    """Two files written by a person, one by Claude Code, one by a Copilot bot."""
    repo = tmp_path / "mixed"
    repo.mkdir()
    git(repo, "init", "-q", "-b", "main")
    commit(repo, {"human.py": "x = 1\n", "shared.py": "a = 1\n"}, "Start")
    commit(
        repo,
        {"claude.py": "y = 2\n", "shared.py": "a = 2\n"},
        "Add claude module\n\nCo-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>",
    )
    commit(
        repo,
        {"bot.py": "z = 3\n"},
        "Add bot module",
        author="Copilot <198982749+Copilot@users.noreply.github.com>",
    )
    return repo
