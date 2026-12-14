"""Run every local signal over a project folder."""

from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path

from aidetect.files import ProjectFile, collect_files
from aidetect.heuristics import score_text
from aidetect.history import History, read_history
from aidetect.scoring import FileScore, score_file


@dataclass
class Analysis:
    files: list[ProjectFile]
    history: History | None
    scores: list[FileScore]  # one per scored (non-image) file


def read(root: Path, path: str) -> str:
    return (root / path).read_text(encoding="utf-8", errors="replace")


def analyse(root: Path) -> Analysis:
    files = collect_files(root)
    history = read_history(root)
    scores = [
        score_file(f.path, score_text(read(root, f.path), f.kind), history)
        for f in files
        if f.kind != "image"  # images are not scored yet (phase 5)
    ]
    return Analysis(files, history, scores)


def most_suspicious(scores: list[FileScore], n: int) -> list[FileScore]:
    return sorted(scores, key=lambda f: (-f.score, f.path))[:n]
