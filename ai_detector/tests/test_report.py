import json

from aidetect.report import Report, to_json, to_markdown, to_text
from aidetect.scoring import FileScore, ProjectScore

REPORT = Report(
    target="https://github.com/acme/app",
    files_by_kind={"code": 2, "text": 1, "image": 0},
    project=ProjectScore(
        score=64,
        reasons=["3 of 4 commits carry AI markers"],
        files=[FileScore("README.md", 90, ["emoji | headings"]), FileScore("a.py", 0, [])],
    ),
    claude_note="Claude: Mostly AI. (2 files reviewed)",
    top=10,
)


def test_json_has_score_reasons_and_every_file():
    data = json.loads(to_json(REPORT))

    assert data["target"] == "https://github.com/acme/app"
    assert data["score"] == 64
    assert data["reasons"] == ["3 of 4 commits carry AI markers"]
    assert data["claude"] == "Claude: Mostly AI. (2 files reviewed)"
    assert data["files_by_kind"] == {"code": 2, "text": 1, "image": 0}
    assert data["files"] == [
        {"path": "README.md", "score": 90, "reasons": ["emoji | headings"]},
        {"path": "a.py", "score": 0, "reasons": []},
    ]


def test_markdown_has_title_score_and_a_table_of_suspicious_files():
    md = to_markdown(REPORT)

    assert md.startswith("# AI detection report: https://github.com/acme/app")
    assert "**AI score: 64/100**" in md
    assert "- 3 of 4 commits carry AI markers" in md
    assert "| 90 | `README.md` | emoji \\| headings |" in md
    assert "`a.py`" not in md  # files with score 0 are left out


def test_text_keeps_the_terminal_layout():
    text = to_text(REPORT)

    assert "3 files to analyse" in text
    assert "AI score: 64/100 (an estimate, not proof)" in text
    assert "   90  README.md" in text


def test_top_limits_the_listed_files():
    report = Report(**{**REPORT.__dict__, "top": 0})

    assert "README.md" not in to_markdown(report)
    assert len(json.loads(to_json(report))["files"]) == 2  # JSON keeps all
