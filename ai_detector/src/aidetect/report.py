"""Render the result as terminal text, Markdown or JSON."""

from __future__ import annotations

import json
from dataclasses import dataclass

from aidetect.scoring import FileScore, ProjectScore

KINDS = ("code", "text", "image")


@dataclass
class Report:
    target: str
    files_by_kind: dict[str, int]
    project: ProjectScore
    claude_note: str
    top: int = 10

    def listed(self) -> list[FileScore]:
        return [f for f in self.project.files if f.score > 0][: self.top]


def to_json(report: Report) -> str:
    return json.dumps(
        {
            "target": report.target,
            "score": report.project.score,
            "reasons": report.project.reasons,
            "claude": report.claude_note,
            "files_by_kind": report.files_by_kind,
            "files": [{"path": f.path, "score": f.score, "reasons": f.reasons} for f in report.project.files],
        },
        indent=2,
        ensure_ascii=False,
    ) + "\n"


def _cell(text: str) -> str:
    return text.replace("|", "\\|").replace("\n", " ")


def to_markdown(report: Report) -> str:
    total = sum(report.files_by_kind.values())
    counts = ", ".join(f"{report.files_by_kind.get(k, 0)} {k}" for k in KINDS)
    lines = [
        f"# AI detection report: {report.target}",
        "",
        f"**AI score: {report.project.score}/100** (an estimate, not proof)",
        "",
        f"{total} files analysed ({counts}).",
        "",
        "## Why",
        "",
        *[f"- {r.strip()}" for r in report.project.reasons],
        f"- {report.claude_note}",
    ]
    listed = report.listed()
    if listed:
        lines += ["", "## Most suspicious files", "", "| Score | File | Reasons |", "|---:|---|---|"]
        lines += [f"| {f.score} | `{f.path}` | {_cell('; '.join(f.reasons))} |" for f in listed]
    return "\n".join(lines) + "\n"


def to_text(report: Report) -> str:
    lines = [f"{sum(report.files_by_kind.values())} files to analyse"]
    lines += [f"  {k}: {report.files_by_kind.get(k, 0)}" for k in KINDS]
    lines += ["", f"AI score: {report.project.score}/100 (an estimate, not proof)"]
    lines += [f"  {r}" for r in report.project.reasons]
    lines.append(f"  {report.claude_note}")
    listed = report.listed()
    if listed:
        lines += ["", "Most suspicious files:"]
        for f in listed:
            lines.append(f"  {f.score:3d}  {f.path}")
            lines += [f"         - {r}" for r in f.reasons]
    return "\n".join(lines) + "\n"


RENDERERS = {"text": to_text, "markdown": to_markdown, "json": to_json}
