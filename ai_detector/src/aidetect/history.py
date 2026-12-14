"""Signals from the git history: commits that carry the marks of an AI tool."""

from __future__ import annotations

import re
import subprocess
from dataclasses import dataclass, field
from pathlib import Path

AI_TOOLS = (
    "claude", "copilot", "codex", "chatgpt", "gpt-", "cursor", "devin", "aider",
    "gemini", "jules", "windsurf", "codeium", "openhands", "sweep-ai", "amazon q",
)
_TOOL = "|".join(re.escape(t) for t in AI_TOOLS)

_CO_AUTHOR = re.compile(r"^co-authored-by:\s*(?P<who>[^\n]+)$", re.I | re.M)
_FOOTER = re.compile(
    r"(🤖\s*generated|generated (?:with|by|using) \[?(?:" + _TOOL + r"))", re.I
)
_MERGED_BRANCH = re.compile(
    r"^merge (?:pull request #\d+ from|branch) '?(?P<branch>[\w.-]+/(?:"
    + _TOOL + r")[\w./-]*|(?:" + _TOOL + r")/[\w./-]+)", re.I
)
_AUTHOR_TOOL = re.compile(r"(" + _TOOL + r"|noreply@anthropic\.com)", re.I)


def ai_marker(message: str, author: str) -> str | None:
    """Return why this commit looks AI-made, or None."""
    for match in _CO_AUTHOR.finditer(message):
        who = match["who"].strip()
        if _AUTHOR_TOOL.search(who):
            return f"co-authored by {who.split('<')[0].strip()}"
    footer = _FOOTER.search(message)
    if footer:
        return f"footer '{footer.group(0).strip()}'"
    if _AUTHOR_TOOL.search(author):
        return f"author {author.split('<')[0].strip()}"
    merged = _MERGED_BRANCH.search(message)
    if merged:
        return f"merge of branch {merged['branch']}"
    return None


@dataclass
class History:
    total_commits: int
    ai_commits: int
    # path -> (commits with an AI marker that touched it, all commits that touched it)
    files: dict[str, tuple[int, int]] = field(default_factory=dict)
    reasons: list[str] = field(default_factory=list)


_RECORD, _UNIT = "\x1e", "\x1f"


def read_history(root: Path, max_examples: int = 3) -> History | None:
    """Read the history of the repository at root, or None if it has none."""
    result = subprocess.run(
        ["git", "-C", str(root), "-c", "core.quotepath=off", "log", "--relative",
         f"--format={_RECORD}%h{_UNIT}%an <%ae>{_UNIT}%B{_UNIT}", "--name-only", "--", "."],
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        return None

    history = History(total_commits=0, ai_commits=0)
    for record in result.stdout.split(_RECORD)[1:]:
        sha, author, message, names = record.split(_UNIT)
        marker = ai_marker(message, author)
        history.total_commits += 1
        if marker:
            history.ai_commits += 1
            if len(history.reasons) < max_examples:
                history.reasons.append(f"{sha}: {marker}")
        for name in filter(None, (n.strip() for n in names.splitlines())):
            ai, total = history.files.get(name, (0, 0))
            history.files[name] = (ai + bool(marker), total + 1)
    return history if history.total_commits else None
