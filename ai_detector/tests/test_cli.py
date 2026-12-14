from aidetect.cli import main


def test_lists_how_many_files_of_each_kind(sample_project, capsys):
    code = main([str(sample_project)])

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
