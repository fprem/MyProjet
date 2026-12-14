from aidetect.files import collect_files


def test_collects_code_text_and_images_with_their_kind(sample_project):
    files = {f.path: f.kind for f in collect_files(sample_project)}

    assert files == {
        "src/app.py": "code",
        "README.md": "text",
        "logo.png": "image",
    }


def test_skips_git_dependencies_lockfiles_and_binaries(sample_project):
    paths = [f.path for f in collect_files(sample_project)]

    assert not any(p.startswith(".git/") for p in paths)
    assert not any(p.startswith("node_modules/") for p in paths)
    assert "package-lock.json" not in paths
    assert "data.bin" not in paths


def test_skips_files_larger_than_the_limit(sample_project):
    (sample_project / "big.py").write_text("x = 1\n" * 1000)

    paths = [f.path for f in collect_files(sample_project, max_bytes=100)]

    assert "big.py" not in paths
    assert "src/app.py" in paths


def test_results_are_sorted_by_path(sample_project):
    paths = [f.path for f in collect_files(sample_project)]

    assert paths == sorted(paths)
