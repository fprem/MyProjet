"""Run every local signal over a project folder."""

from __future__ import annotations

from pathlib import Path

from aidetect.files import ProjectFile, collect_files
from aidetect.heuristics import score_text
from aidetect.history import read_history
from aidetect.scoring import ProjectScore, score_file, score_project


def analyse(root: Path) -> tuple[list[ProjectFile], ProjectScore]:
    files = collect_files(root)
    history = read_history(root)
    scores = []
    for f in files:
        if f.kind == "image":  # images are not scored yet (phase 5)
            continue
        content = (root / f.path).read_text(encoding="utf-8", errors="replace")
        scores.append(score_file(f.path, score_text(content, f.kind), history))
    return files, score_project(scores, history)
