import pytest

from aidetect.source import TargetError, clone_repo, github_clone_url, open_target


@pytest.mark.parametrize(
    "target",
    [
        "https://github.com/fprem/MyProjet",
        "https://github.com/fprem/MyProjet.git",
        "https://github.com/fprem/MyProjet/",
        "https://github.com/fprem/MyProjet/tree/main/src",
        "github.com/fprem/MyProjet",
        "git@github.com:fprem/MyProjet.git",
    ],
)
def test_reads_github_urls(target):
    assert github_clone_url(target) == "https://github.com/fprem/MyProjet.git"


@pytest.mark.parametrize(
    "target",
    ["https://gitlab.com/a/b", "https://github.com/onlyowner", "not a url", ""],
)
def test_other_targets_are_not_github_urls(target):
    assert github_clone_url(target) is None


def test_local_folder_is_used_as_it_is(sample_project):
    with open_target(str(sample_project)) as root:
        assert root == sample_project


def test_unknown_target_is_an_error(tmp_path):
    with pytest.raises(TargetError, match="not a folder or a GitHub URL"):
        with open_target(str(tmp_path / "missing")):
            pass


def test_clone_keeps_the_history(sample_project, tmp_path):
    dest = tmp_path / "clone"

    clone_repo(str(sample_project), dest)

    assert (dest / "src" / "app.py").exists()
    assert (dest / ".git").is_dir()


def test_clone_failure_is_a_target_error(tmp_path):
    with pytest.raises(TargetError, match="Could not clone"):
        clone_repo(str(tmp_path / "nowhere"), tmp_path / "clone")


def test_github_target_is_cloned_to_a_temporary_folder(monkeypatch, sample_project):
    calls = []

    def fake_clone(url, dest):
        calls.append(url)
        clone_repo(str(sample_project), dest)

    monkeypatch.setattr("aidetect.source.clone_repo", fake_clone)

    with open_target("https://github.com/fprem/MyProjet") as root:
        assert (root / "README.md").exists()
        kept = root

    assert calls == ["https://github.com/fprem/MyProjet.git"]
    assert not kept.exists()
