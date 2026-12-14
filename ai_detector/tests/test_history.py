from aidetect.history import ai_marker, read_history


def test_plain_commit_has_no_marker():
    assert ai_marker("Fix typo", "Ada <ada@example.com>") is None


def test_co_authored_by_claude_is_a_marker():
    marker = ai_marker(
        "Fix\n\nCo-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>",
        "Ada <ada@example.com>",
    )
    assert "Claude" in marker


def test_generated_with_footer_is_a_marker():
    assert ai_marker("Fix\n\n🤖 Generated with [Claude Code](https://claude.com)", "Ada <a@b.c>")


def test_bot_author_is_a_marker():
    marker = ai_marker("Fix", "Copilot <198982749+Copilot@users.noreply.github.com>")
    assert "Copilot" in marker


def test_merge_of_an_ai_branch_is_a_marker():
    assert ai_marker("Merge pull request #3 from me/copilot/fix-bug", "Ada <a@b.c>")
    assert ai_marker("Merge pull request #4 from me/claude/thread-x", "Ada <a@b.c>")


def test_folder_without_git_has_no_history(tmp_path):
    assert read_history(tmp_path) is None


def test_history_counts_ai_commits(mixed_history):
    history = read_history(mixed_history)

    assert history.total_commits == 3
    assert history.ai_commits == 2


def test_history_tells_which_commits_touched_each_file(mixed_history):
    history = read_history(mixed_history)

    assert history.files["human.py"] == (0, 1)
    assert history.files["claude.py"] == (1, 1)
    assert history.files["shared.py"] == (1, 2)
    assert history.files["bot.py"] == (1, 1)


def test_history_keeps_example_reasons(mixed_history):
    history = read_history(mixed_history)

    assert any("Claude" in r for r in history.reasons)
    assert any("Copilot" in r for r in history.reasons)
