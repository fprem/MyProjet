from aidetect.cli import main


def test_lists_how_many_files_of_each_kind(sample_project, capsys):
    code = main([str(sample_project), "--no-claude"])

    out = capsys.readouterr().out
    assert code == 0
    assert "3 files to analyse" in out
    assert "code: 1" in out
    assert "text: 1" in out
    assert "image: 1" in out


def test_bad_target_exits_with_2_and_says_why(tmp_path, capsys):
    code = main([str(tmp_path / "missing")])

    err = capsys.readouterr().err
    assert code == 2
    assert "not a folder or a GitHub URL" in err


def test_prints_a_project_score_and_the_most_suspicious_files(mixed_history, capsys):
    code = main([str(mixed_history), "--no-claude"])

    out = capsys.readouterr().out
    assert code == 0
    assert "AI score:" in out
    assert "/100" in out
    assert "claude.py" in out
    assert "2 of 3 commits" in out


def test_claude_review_is_merged_when_it_works(mixed_history, capsys, monkeypatch):
    from aidetect.judge import FileVerdict, Verdict

    sent = []

    def fake_judge(samples, client=None):
        sent.extend(path for path, _ in samples)
        return Verdict(
            summary="Looks machine-written.",
            files=[FileVerdict(path="human.py", ai_likelihood=100, reasons=["too tidy"])],
        )

    monkeypatch.setattr("aidetect.cli.judge_files", fake_judge)

    code = main([str(mixed_history), "--sample", "2"])

    out = capsys.readouterr().out
    assert code == 0
    assert len(sent) == 2
    assert "Claude: Looks machine-written." in out


def test_claude_failure_falls_back_to_local_signals(mixed_history, capsys, monkeypatch):
    from aidetect.judge import JudgeError

    def failing_judge(samples, client=None):
        raise JudgeError("Claude review failed: no API key")

    monkeypatch.setattr("aidetect.cli.judge_files", failing_judge)

    code = main([str(mixed_history)])

    out = capsys.readouterr().out
    assert code == 0
    assert "Claude review skipped: Claude review failed: no API key" in out
    assert "AI score:" in out


def test_json_format(mixed_history, capsys):
    import json

    code = main([str(mixed_history), "--no-claude", "--format", "json"])

    data = json.loads(capsys.readouterr().out)
    assert code == 0
    assert 0 <= data["score"] <= 100


def test_output_file(mixed_history, tmp_path, capsys):
    out_file = tmp_path / "report.md"

    code = main([str(mixed_history), "--no-claude", "--format", "markdown", "--output", str(out_file)])

    assert code == 0
    assert out_file.read_text().startswith("# AI detection report:")
    assert str(out_file) in capsys.readouterr().out
