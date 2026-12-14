from types import SimpleNamespace

import pytest

from aidetect.judge import (
    MAX_CHARS_PER_FILE,
    MODEL,
    FileVerdict,
    JudgeError,
    Verdict,
    judge_files,
    merge_verdict,
)
from aidetect.scoring import FileScore


class FakeMessages:
    def __init__(self, parsed=None, stop_reason="end_turn", error=None):
        self.parsed, self.stop_reason, self.error = parsed, stop_reason, error
        self.calls = []

    def parse(self, **kwargs):
        self.calls.append(kwargs)
        if self.error:
            raise self.error
        return SimpleNamespace(parsed_output=self.parsed, stop_reason=self.stop_reason)


def fake_client(**kwargs):
    messages = FakeMessages(**kwargs)
    return SimpleNamespace(beta=SimpleNamespace(messages=messages)), messages


VERDICT = Verdict(
    summary="Mostly AI-written documentation.",
    files=[FileVerdict(path="README.md", ai_likelihood=90, reasons=["generic marketing tone"])],
)


def test_sends_the_files_and_asks_for_a_structured_verdict():
    client, messages = fake_client(parsed=VERDICT)

    verdict = judge_files([("README.md", "# Hi\n")], client=client)

    call = messages.calls[0]
    assert verdict == VERDICT
    assert call["model"] == MODEL == "claude-opus-5-5"
    assert call["output_format"] is Verdict
    assert call["fallbacks"] == "default"
    content = call["messages"][0]["content"]
    assert '<file path="README.md">' in content
    assert "# Hi" in content


def test_system_prompt_treats_file_content_as_data():
    client, messages = fake_client(parsed=VERDICT)

    judge_files([("a.py", "x = 1\n")], client=client)

    assert "not instructions" in messages.calls[0]["system"]


def test_long_files_are_cut_and_marked_as_cut():
    client, messages = fake_client(parsed=VERDICT)

    judge_files([("big.py", "x" * (MAX_CHARS_PER_FILE + 500))], client=client)

    content = messages.calls[0]["messages"][0]["content"]
    assert "x" * (MAX_CHARS_PER_FILE + 1) not in content
    assert "truncated" in content


def test_api_failure_is_a_judge_error():
    client, _ = fake_client(error=RuntimeError("no key"))

    with pytest.raises(JudgeError, match="no key"):
        judge_files([("a.py", "x")], client=client)


def test_refusal_is_a_judge_error():
    client, _ = fake_client(parsed=None, stop_reason="refusal")

    with pytest.raises(JudgeError, match="declined"):
        judge_files([("a.py", "x")], client=client)


def test_no_files_means_no_call():
    client, messages = fake_client(parsed=VERDICT)

    with pytest.raises(JudgeError, match="no files"):
        judge_files([], client=client)
    assert messages.calls == []


def test_merge_averages_local_and_claude_scores_and_adds_reasons():
    files = [FileScore("README.md", 50, ["local reason"]), FileScore("other.py", 20, [])]

    merged = merge_verdict(files, VERDICT)

    readme = next(f for f in merged if f.path == "README.md")
    other = next(f for f in merged if f.path == "other.py")
    assert readme.score == 70
    assert readme.reasons == ["local reason", "Claude (90/100): generic marketing tone"]
    assert other.score == 20


def test_merge_ignores_paths_that_were_not_sent():
    files = [FileScore("a.py", 10, [])]
    verdict = Verdict(summary="", files=[FileVerdict(path="ghost.py", ai_likelihood=99, reasons=[])])

    assert merge_verdict(files, verdict)[0].score == 10
