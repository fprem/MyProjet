from aidetect.heuristics import TextScore
from aidetect.history import History
from aidetect.scoring import score_file, score_project


def test_file_without_history_uses_the_text_score():
    result = score_file("a.md", TextScore(0.5, ["x"]), None)

    assert result.score == 50
    assert result.reasons == ["x"]


def test_file_written_only_in_ai_commits_scores_high():
    history = History(total_commits=2, ai_commits=1, files={"a.py": (1, 1)}, reasons=[])

    result = score_file("a.py", TextScore(0.0, []), history)

    assert result.score >= 60
    assert any("1 of 1 commits" in r for r in result.reasons)


def test_file_never_touched_by_ai_commits_gets_no_history_reason():
    history = History(total_commits=2, ai_commits=1, files={"a.py": (0, 2)}, reasons=[])

    result = score_file("a.py", TextScore(0.1, []), history)

    assert result.score < 20
    assert not any("commits" in r for r in result.reasons)


def test_project_score_mixes_history_and_files():
    history = History(total_commits=4, ai_commits=2, files={}, reasons=["r"])
    files = [score_file("a.md", TextScore(1.0, []), None), score_file("b.md", TextScore(0.0, []), None)]

    project = score_project(files, history)

    assert project.score == 50
    assert any("2 of 4 commits" in r for r in project.reasons)


def test_project_without_history_uses_files_only():
    files = [score_file("a.md", TextScore(0.8, []), None)]

    assert score_project(files, None).score == 80


def test_most_suspicious_files_come_first():
    files = [score_file(n, TextScore(s, []), None) for n, s in [("a", 0.1), ("b", 0.9), ("c", 0.5)]]

    project = score_project(files, None)

    assert [f.path for f in project.files] == ["b", "c", "a"]
