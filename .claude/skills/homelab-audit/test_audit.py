"""Tests for audit.py: each builds a throwaway repo and checks that the output names places and shapes, never values."""
import importlib.util
import os
import subprocess
from pathlib import Path

spec = importlib.util.spec_from_file_location("audit", Path(__file__).with_name("audit.py"))
audit = importlib.util.module_from_spec(spec)
spec.loader.exec_module(audit)

NAME, EMAIL = "Ada Lighthouse", "ada@example.org"


def git(repo, *args, date=None):
    env = {**os.environ, "GIT_AUTHOR_NAME": NAME, "GIT_AUTHOR_EMAIL": EMAIL,
           "GIT_COMMITTER_NAME": NAME, "GIT_COMMITTER_EMAIL": EMAIL,
           "GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_NOSYSTEM": "1"}
    if date:
        env["GIT_AUTHOR_DATE"] = env["GIT_COMMITTER_DATE"] = date
    subprocess.run(["git", "-C", str(repo), *args], check=True, env=env, capture_output=True)


def make_repo(tmp_path, commits):
    """commits: list of (message, {path: text, or None to delete}, date or None)."""
    repo = tmp_path / "mirror"
    repo.mkdir()
    git(repo, "init", "-q", "-b", "main")
    for message, files, date in commits:
        for path, text in files.items():
            f = repo / path
            if text is None:
                f.unlink()
            else:
                f.parent.mkdir(parents=True, exist_ok=True)
                f.write_text(text)
        git(repo, "add", "-A")
        git(repo, "commit", "-q", "-m", message, date=date)
    return repo


def test_redact_keeps_kind_and_place():
    assert audit.redact("MAP 1a2b3c4d docs/host.md: harbourmaster") == "MAP 1a2b3c4d docs/host.md: <value withheld>"
    assert audit.redact("IDENTITY 1a2b3c4d: " + EMAIL) == "IDENTITY 1a2b3c4d: <value withheld>"
    assert audit.redact("TIMEZONE 1a2b3c4d: -0700") == "TIMEZONE 1a2b3c4d: <value withheld>"
    for kept in ("GITLEAKS 1a2b3c4d docs/host.md: generic-api-key", "Leak check: clean.",
                 "UP TO DATE: nothing to publish.", "FIRST PUBLISH: 44 commits; the checkout doesn't exist yet."):
        assert audit.redact(kept) == kept


def test_meta_gives_shapes_and_offsets_not_identities(tmp_path, capsys):
    repo = make_repo(tmp_path, [("First", {"a.md": "one\n"}, "2026-10-30T10:00:00-07:00"),
                                ("Second", {"a.md": "two\n"}, "2026-11-02T10:00:00-08:00")])
    audit.meta(repo, "Someone Else", "someone@example.com")
    out = capsys.readouterr().out
    assert NAME not in out and EMAIL not in out
    assert "2 words, capitalised" in out and "all equal identity.txt's name: False" in out
    assert "2026-11-02: -0700 -> -0800" in out


def test_prepare_keeps_only_what_the_final_tree_lost(tmp_path, capsys):
    repo = make_repo(tmp_path, [
        ("Add pages", {"docs/a.md": "kept line\nold line\n", "docs/b.md": "gone page\n"}, None),
        ("Edit one, delete one", {"docs/a.md": "kept line\nnew line\n", "docs/b.md": None}, None),
    ])
    read = tmp_path / "read"
    audit.prepare(read, repo)
    tree, delta, messages = ((read / name).read_text() for name in ("tree.txt", "delta.txt", "messages.txt"))
    assert "=====FILE docs/a.md\n    1|kept line\n    2|new line\n" in tree
    assert "-old line" in delta and "+gone page" in delta and "docs/b.md] file deleted" in delta
    assert "kept line" not in delta and "new line" not in delta
    assert "Edit one, delete one" in messages and NAME not in messages
    assert "pass 3 reads tree.txt" in capsys.readouterr().out


def test_where_names_places_not_matches(tmp_path, capsys):
    repo = make_repo(tmp_path, [
        ("Add host page", {"docs/host.md": "Login: harbourmaster\n"}, None),
        ("Scrub host page", {"docs/host.md": "Login: alice\nAsk harbourmaster's twin\n"}, None),
    ])
    categories = tmp_path / "categories.tsv"
    categories.write_text("login name\tharbour\\w+\n")
    audit.where(categories, repo)
    out = capsys.readouterr().out
    assert "login name: 3 lines in 2 commits" in out and "final tree: docs/host.md:2" in out
    assert "harbourmaster" not in out


def test_map_marks_stand_ins_and_withholds_real_sides(tmp_path, capsys):
    repo = make_repo(tmp_path, [("Add page", {"docs/page.md": "Ask bob at cloud.example.com\n"}, None)])
    map_file = tmp_path / "map.txt"
    map_file.write_text("# real ==> stand-in\nharbourmaster==>bob\nharbour.example.net==>cloud.example.com\n")
    rules = audit.load_rules(map_file)
    audit.map_at(["docs/page.md:1"], rules, repo)
    audit.map_terms(["bob"], rules)
    out = capsys.readouterr().out
    assert "Ask ⟦bob⟧ at ⟦cloud.example.com⟧" in out and "stand-ins from rules [2, 3]" in out
    assert "'bob': stand-in side of rules [2]; real side of rules none" in out
    assert "harbour" not in out


def test_map_marks_back_reference_and_short_stand_ins(tmp_path, capsys):
    repo = make_repo(tmp_path, [("Add page", {"docs/page.md": "Server 198.51.100.10, grep '198\\.51\\.100\\.7', song 良宵, a b c\n"}, None)])
    map_file = tmp_path / "map.txt"
    map_file.write_text("regex:\\b10\\.1\\.1\\.(\\d{1,3})\\b==>198.51.100.\\1\n"
                        "regex:10\\\\\\.1\\\\\\.1\\\\\\.(\\d{1,3})==>198\\\\.51\\\\.100\\\\.\\1\n"
                        "harbourtune==>良宵\n"
                        "harbourmaster==>b\n")
    audit.map_at(["docs/page.md:1"], audit.load_rules(map_file), repo)
    out = capsys.readouterr().out
    assert "Server ⟦198.51.100.10⟧," in out and "'⟦198\\.51\\.100\\.7⟧'" in out
    assert "song ⟦良宵⟧" in out
    assert "a ⟦b⟧? c" in out  # a short ASCII stand-in only as a whole word, and only as a maybe
    assert "stand-ins from rules [1, 2, 3]" in out and "maybe from rules [4]" in out


def test_diff_gives_what_changed_since_the_audited_build(tmp_path, capsys):
    repo = make_repo(tmp_path, [("Audited", {"docs/a.md": "old line\nsame line\n"}, "2026-10-30T10:00:00+00:00")])
    hidden = tmp_path / "hidden.md"
    hidden.write_text("### 1. The domain\n")
    audit.mark(repo, hidden, record=tmp_path / "audited.txt")
    git(repo, "commit", "-q", "--amend", "-m", "Audited, message reworded", date="2026-10-30T10:00:00+00:00")
    (repo / "docs/a.md").write_text("new line\nsame line\n")
    git(repo, "add", "-A")
    git(repo, "commit", "-q", "-m", "Later", date="2026-11-01T10:00:00+00:00")
    read = tmp_path / "read"
    assert audit.diff(read, repo, hidden, record=tmp_path / "audited.txt") == 0
    changes, messages = (read / "diff.txt").read_text(), (read / "messages.txt").read_text()
    assert "+new line" in changes and "-old line" in changes and "+same line" not in changes
    assert "Later" in messages and "Audited, message reworded" in messages
    assert "2 commit messages" in capsys.readouterr().out


def test_diff_without_an_audited_build_asks_for_a_full_audit(tmp_path, capsys):
    repo = make_repo(tmp_path, [("First", {"a.md": "one\n"}, None)])
    assert audit.diff(tmp_path / "read", repo, tmp_path / "hidden.md", record=tmp_path / "audited.txt") == 1
    assert "full audit" in capsys.readouterr().out


def test_diff_names_a_hidden_list_category_added_since_the_audit(tmp_path, capsys):
    repo = make_repo(tmp_path, [("First", {"a.md": "one\n"}, None)])
    hidden = tmp_path / "hidden.md"
    hidden.write_text("# Hidden list\n\n### 1. The domain\n\ntext\n")
    audit.mark(repo, hidden, record=tmp_path / "audited.txt")
    hidden.write_text("# Hidden list\n\n### 1. The domain\n\n### 2. Pets' names\n")
    assert audit.diff(tmp_path / "read", repo, hidden, record=tmp_path / "audited.txt") == 0
    out = capsys.readouterr().out
    assert "NEW CATEGORY: 2. Pets' names" in out and "1. The domain" not in out.split("NEW CATEGORY")[-1]


def test_mark_records_the_commit_in_the_playbook_and_keeps_other_targets(tmp_path):
    repo = make_repo(tmp_path, [("First", {"a.md": "one\n"}, None)])
    hidden, record = tmp_path / "hidden.md", tmp_path / "audited.txt"
    hidden.write_text("### 1. The domain\n### 2. Ports\n")
    record.write_text("# header kept\n\n[beacon]\ncommit:   " + "a" * 40 + "\nmarked:   2026-12-01\ncategory: 1. The domain\n")
    audit.mark(repo, hidden, record=record)
    text = record.read_text()
    head = subprocess.run(["git", "-C", str(repo), "rev-parse", "main"], capture_output=True, text=True).stdout.strip()
    assert text.startswith("# header kept\n") and "[beacon]\ncommit:   " + "a" * 40 in text
    assert audit.load_audited(record)["mirror"] == (head, ["1. The domain", "2. Ports"])
    assert not subprocess.run(["git", "-C", str(repo), "for-each-ref", "refs/audited"],
                              capture_output=True, text=True).stdout  # nothing kept in the repo itself
    audit.mark(repo, hidden, record=record)
    assert record.read_text().count("[mirror]") == 1


def test_diff_from_a_fresh_clone_uses_the_recorded_mark(tmp_path):
    repo = make_repo(tmp_path, [("Audited", {"a.md": "one\n"}, "2026-10-30T10:00:00+00:00")])
    hidden, record = tmp_path / "hidden.md", tmp_path / "audited.txt"
    hidden.write_text("### 1. The domain\n")
    audit.mark(repo, hidden, record=record)
    (repo / "a.md").write_text("one\ntwo\n")
    git(repo, "commit", "-q", "-am", "Later", date="2026-11-01T10:00:00+00:00")
    clone = tmp_path / "clone"
    subprocess.run(["git", "clone", "-q", str(repo), str(clone)], check=True)
    assert audit.diff(tmp_path / "read", clone, hidden, record=record) == 0
    assert "+two" in (tmp_path / "read" / "diff.txt").read_text()


def test_diff_says_so_when_the_audited_commit_isnt_in_the_repo(tmp_path, capsys):
    repo = make_repo(tmp_path, [("First", {"a.md": "one\n"}, None)])
    hidden, record = tmp_path / "hidden.md", tmp_path / "audited.txt"
    hidden.write_text("### 1. The domain\n")
    record.write_text("[mirror]\ncommit:   " + "b" * 40 + "\nmarked:   2026-12-01\ncategory: 1. The domain\n")
    assert audit.diff(tmp_path / "read", repo, hidden, record=record) == 1
    out = capsys.readouterr().out
    assert "bbbbbbb" in out and "isn't in" in out and "full audit" not in out


def test_diff_holds_a_line_that_new_commits_added_then_removed(tmp_path):
    repo = make_repo(tmp_path, [("Audited", {"a.md": "one\n"}, "2026-10-30T10:00:00+00:00")])
    hidden = tmp_path / "hidden.md"
    hidden.write_text("### 1. The domain\n")
    audit.mark(repo, hidden, record=tmp_path / "audited.txt")
    for text, when in (("one\nfleeting line\n", "2026-11-01T10:00:00+00:00"), ("one\n", "2026-11-02T10:00:00+00:00")):
        (repo / "a.md").write_text(text)
        git(repo, "commit", "-q", "-am", "Edit", date=when)
    audit.diff(tmp_path / "read", repo, hidden, record=tmp_path / "audited.txt")
    assert "+fleeting line" in (tmp_path / "read" / "diff.txt").read_text()


# ---- a project target (ADR 0006) ---------------------------------------------------------

REMOTE = "https://github.com/ada/beacon.git"


def make_project(tmp_path, commits, remote=REMOTE, accept=()):
    """A side project's clone (commits as for make_repo, dated -0800 as a laptop's would be), its projects.txt
    entry, and the rule files its check reads. Returns (project, rules)."""
    (tmp_path / "p").mkdir()
    repo = make_repo(tmp_path / "p", [(m, f, d or "2026-12-01T10:00:00-08:00") for m, f, d in commits])
    if remote:
        git(repo, "remote", "add", "github", remote)
    projects = tmp_path / "projects.txt"
    projects.write_text(f"# test\n[beacon]\nclone: {repo}\nremote: {REMOTE}\ntest: true\npublished: none\n"
                        + "".join(f"accept: {place}\n" for place in accept))
    (tmp_path / "map.txt").write_text("harbourmaster==>homelab\n")
    (tmp_path / "forbidden.txt").write_text("regex:\\bbone\\b\n")
    rules = {"map_file": tmp_path / "map.txt", "emails": EMAIL, "forbidden": tmp_path / "forbidden.txt"}
    return audit.load_projects(projects)["beacon"], rules


def test_a_clean_project_passes_with_its_own_time_zone(tmp_path, capsys):
    project, rules = make_project(tmp_path, [("Add server", {"src/a.ts": "export const port = 8080\n"}, None)])
    assert audit.check_project(project, **rules) == 0
    out = capsys.readouterr().out
    assert "Leak check: clean." in out and "-0800" not in out


import pytest  # noqa: E402


@pytest.mark.parametrize("planted, value, kind", [
    ({"src/a.ts": "const host = '100.101" ".102.103'\n"}, "100.101" ".102.103", "IP"),
    ({"docs/a.md": "Runs on harbourmaster.\n"}, "harbourmaster", "MAP"),
    ({"src/note.ts": "a bone in the text\n"}, "bone", "FORBIDDEN"),
])
def test_a_planted_value_blocks_and_stays_withheld(tmp_path, capsys, planted, value, kind):
    project, rules = make_project(tmp_path, [("Add", {"README.md": "beacon\n"}, None), ("Planted", planted, None)])
    assert audit.check_project(project, **rules) == 1
    out = capsys.readouterr().out
    assert f"{kind} " in out and value not in out and "Leak check: clean." not in out


def test_the_wrong_author_email_blocks(tmp_path, capsys):
    project, rules = make_project(tmp_path, [("Add", {"README.md": "beacon\n"}, None)])
    env = {**os.environ, "GIT_AUTHOR_NAME": NAME, "GIT_AUTHOR_EMAIL": "ada" "@harbour.net", "GIT_COMMITTER_NAME": NAME,
           "GIT_COMMITTER_EMAIL": EMAIL, "GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_NOSYSTEM": "1"}
    (project.clone / "b.md").write_text("two\n")
    subprocess.run(["git", "-C", str(project.clone), "add", "-A"], check=True, env=env)
    subprocess.run(["git", "-C", str(project.clone), "commit", "-qm", "Second"], check=True, env=env)
    assert audit.check_project(project, **rules) == 1
    out = capsys.readouterr().out
    assert "IDENTITY " in out and "harbour.net" not in out


@pytest.mark.parametrize("remote", ["https://github.com/someone/beacon.git", None])
def test_a_github_remote_that_is_wrong_or_missing_blocks(tmp_path, capsys, remote):
    project, rules = make_project(tmp_path, [("Add", {"README.md": "beacon\n"}, None)], remote=remote)
    assert audit.check_project(project, **rules) == 1
    out = capsys.readouterr().out
    assert "REMOTE github: " + ("differs from projects.txt" if remote else "missing") in out


def test_an_accepted_place_passes_and_the_same_term_elsewhere_blocks(tmp_path, capsys):
    commits = [("Add frame", {"src/note.ts": "a bone in the text\n"}, None)]
    project, rules = make_project(tmp_path, commits)
    first = audit.git(project.clone, "rev-parse", "--short=8", "main").strip()
    project = project._replace(accept=[f"FORBIDDEN {first} src/note.ts"])
    assert audit.check_project(project, **rules) == 0
    assert f"accepted: FORBIDDEN {first} src/note.ts" in capsys.readouterr().out

    (project.clone / "src/other.ts").write_text("another bone\n")
    git(project.clone, "add", "-A")
    git(project.clone, "commit", "-qm", "Elsewhere", date="2026-12-02T10:00:00-08:00")
    assert audit.check_project(project, **rules) == 1
    out = capsys.readouterr().out
    assert "src/other.ts: <value withheld>" in out and "bone" not in out


def test_a_value_in_an_annotated_tag_blocks(tmp_path, capsys):
    project, rules = make_project(tmp_path, [("Add", {"README.md": "beacon\n"}, None)])
    git(project.clone, "tag", "-a", "v0.1.0", "-m", "First release, tested on harbourmaster",
        date="2026-12-01T11:00:00-08:00")
    assert audit.check_project(project, **rules) == 1
    out = capsys.readouterr().out
    assert "MAP v0.1.0 tag message: <value withheld>" in out and "harbourmaster" not in out


def test_an_annotated_tag_by_another_identity_blocks(tmp_path, capsys):
    project, rules = make_project(tmp_path, [("Add", {"README.md": "beacon\n"}, None)])
    env = {**os.environ, "GIT_COMMITTER_NAME": NAME, "GIT_COMMITTER_EMAIL": "ada" "@harbour.net",
           "GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_NOSYSTEM": "1"}
    subprocess.run(["git", "-C", str(project.clone), "tag", "-a", "v0.1.0", "-m", "First release"], check=True, env=env)
    assert audit.check_project(project, **rules) == 1
    out = capsys.readouterr().out
    assert "IDENTITY v0.1.0 tag" in out and "harbour.net" not in out
