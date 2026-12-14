"""Combine the signals into a score per file and per project (0 to 100)."""

from __future__ import annotations

from dataclasses import dataclass, field

from aidetect.heuristics import TextScore
from aidetect.history import History

HISTORY_WEIGHT = 0.7  # in a file score, when AI commits touched the file


@dataclass
class FileScore:
    path: str
    score: int
    reasons: list[str] = field(default_factory=list)


@dataclass
class ProjectScore:
    score: int
    reasons: list[str]
    files: list[FileScore]  # most suspicious first


def score_file(path: str, text: TextScore, history: History | None) -> FileScore:
    value = text.score
    reasons = list(text.reasons)
    ai, total = history.files.get(path, (0, 0)) if history else (0, 0)
    if ai:
        share = ai / total
        value = max(value, HISTORY_WEIGHT * share + (1 - HISTORY_WEIGHT) * text.score)
        reasons.insert(0, f"changed in {ai} of {total} commits with AI markers")
    return FileScore(path, round(value * 100), reasons)


def score_project(files: list[FileScore], history: History | None) -> ProjectScore:
    ranked = sorted(files, key=lambda f: (-f.score, f.path))
    file_mean = sum(f.score for f in files) / len(files) / 100 if files else 0.0
    reasons = []
    if history and history.total_commits:
        share = history.ai_commits / history.total_commits
        value = (share + file_mean) / 2 if files else share
        reasons.append(f"{history.ai_commits} of {history.total_commits} commits carry AI markers")
        reasons += [f"  e.g. {r}" for r in history.reasons]
    else:
        value = file_mean
        reasons.append("no git history, so only the file contents count")
    if files:
        reasons.append(f"average file score {round(file_mean * 100)}/100 over {len(files)} files")
    return ProjectScore(round(value * 100), reasons, ranked)
