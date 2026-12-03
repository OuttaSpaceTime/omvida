"""The wiki service against tests/fixtures/study: index, links, rendering, ranking, logs."""

import html
import json
import re
from datetime import datetime
from pathlib import Path

import pytest
from omvida_backend import logs, rank, render, search, wiki
from omvida_backend.server import Service, respond

FIXTURE = Path(__file__).resolve().parents[1] / "fixtures" / "study"


@pytest.fixture
def svc():
    return Service(FIXTURE)


@pytest.fixture
def idx(svc):
    return svc.index({})


def page(idx, path):
    return next(p for p in idx["pages"] if p["path"] == path)


# ---- index ------------------------------------------------------------------------
def test_every_page_is_a_page_and_a_graph_node_with_its_tags(idx):
    assert [p["path"] for p in idx["pages"]] == [
        "security/csrf", "security/same-origin-policy", "web/cookies", "web/http-caching"]
    nodes = {n["id"]: n for n in idx["graph"]["nodes"]}
    assert list(nodes) == [p["path"] for p in idx["pages"]]
    # The tags are what the graph clusters on, now that no index page links a topic together.
    assert nodes["security/csrf"]["tags"] == ["security", "web"]


def test_links_resolve_both_ways_without_code_or_embeds(idx):
    caching = page(idx, "web/http-caching")
    # [[missing/page]] is broken, [[not-a-link]] sits in inline code.
    assert caching["outbound"] == ["security/csrf"]
    csrf = page(idx, "security/csrf")
    # [[csrf]] from same-origin-policy resolves by unique slug.
    assert csrf["inbound"] == ["security/same-origin-policy", "web/http-caching"]


def test_sections_skip_fenced_code(idx):
    assert page(idx, "web/http-caching")["sections"] == ["Freshness", "Validation"]


def test_page_meta_reads_frontmatter(idx):
    p = page(idx, "web/http-caching")
    assert p["title"] == "HTTP Caching"
    assert p["flashcardIds"] == ["fixturecard0001", "fixturecard0002"]
    assert p["created"] == "2026-05-02"
    assert p["aliases"] == ["cache-control"]
    assert p["explorables"] == []


def test_page_meta_reads_explorables(idx):
    assert page(idx, "security/csrf")["explorables"] == ["file:///etc/passwd", "https://claude.ai/artifact/fixture-csrf"]


def test_tree_puts_folders_and_pages_in_order(idx):
    tree = idx["tree"]
    assert [f["name"] for f in tree["folders"]] == ["security", "web"]
    assert [p["title"] for p in tree["folders"][0]["pages"]] == ["CSRF", "Same-Origin Policy"]
    assert (tree["count"], tree["folders"][0]["count"], tree["folders"][1]["count"]) == (4, 2, 2)


def test_stamp_changes_when_a_page_changes(tmp_path):
    (tmp_path / "a.md").write_text("---\ntitle: A\n---\nhi\n")
    before = wiki.stamp(tmp_path)
    (tmp_path / "a.md").write_text("---\ntitle: A\n---\nhello\n")
    assert wiki.stamp(tmp_path) != before


def test_page_path_cannot_escape_the_wiki(svc):
    assert svc.page({"path": "../AGENTS"}) is None
    assert wiki.safe_page_file(FIXTURE / "wiki", "../../etc/passwd") is None


# ---- rendering ------------------------------------------------------------------
def blocks(svc, path):
    return svc.page({"path": path})["blocks"]


def test_leading_h1_is_dropped_and_headings_get_anchors(svc):
    b = blocks(svc, "web/http-caching")
    assert b[0]["kind"] == "rich"
    heads = [x for x in b if x["kind"] == "heading"]
    assert [(h["text"], h["anchor"], h["level"]) for h in heads] == [
        ("Freshness", "freshness", 2),
        ("Validation", "validation", 2),
    ]


def test_wikilinks_render_as_links_broken_spans_and_literal_embeds(svc):
    first = blocks(svc, "web/http-caching")[0]["html"]
    assert '<a href="wiki:security/csrf">CSRF</a>' in first
    assert '<span class="broken">missing/page</span>' in first
    assert "<code>[[not-a-link]]</code>" in first
    last = blocks(svc, "web/http-caching")[-1]["html"]
    assert '<a href="anchor:freshness">#Freshness</a>' in last
    assert "![[diagram.png]]" in last


def test_link_with_heading_carries_the_anchor(svc):
    first = blocks(svc, "security/csrf")[0]["html"]
    assert '<a href="wiki:web/http-caching#freshness">web/http-caching#Freshness</a>' in first


def test_code_blocks_are_highlighted_with_theme_classes(svc):
    code = next(b for b in blocks(svc, "security/csrf") if b["kind"] == "code")
    assert code["lang"] == "python"
    assert code["text"].startswith("def check(token, session):")
    assert '<span class="kw">def</span>' in code["html"]
    assert '<span class="fn">check</span>' in code["html"]


def test_unknown_language_is_escaped_plain_text():
    assert render.highlight("a < b", "nosuchlang") == "a &lt; b"


def test_callouts_tables_and_task_lists(svc):
    b = blocks(svc, "web/http-caching")
    callout = next(x for x in b if x["kind"] == "callout")
    assert callout["label"] == "Heuristic"
    assert callout["html"].startswith("<p>Validate with ETag")
    table = next(x for x in b if x["html"].startswith("<table"))
    assert table["html"].startswith('<table border="1"')
    tasks = next(x for x in b if "task-list" in x["html"])
    assert "☑ read RFC 9111" in tasks["html"] and "☐ write a card" in tasks["html"]


def test_slugify_matches_the_viewer():
    assert render.slugify_heading("Why SameSite=Lax Doesn't Work") == "why-samesitelax-doesnt-work"


# ---- ranking --------------------------------------------------------------------
def test_related_prefers_lapsed_cards_then_coverage(idx):
    studied = [
        {"id": "fixturecard0001", "tags": ["http"], "lapsed": False},
        {"id": "fixturecard0002", "tags": ["http"], "lapsed": False},
        {"id": "fixturecard0003", "tags": ["security"], "lapsed": True},
    ]
    out = rank.related_pages(idx["pages"], studied)
    assert [(r["path"], r["cards"], r["lapsed"]) for r in out] == [
        ("security/csrf", 1, 1),
        ("web/http-caching", 2, 0),
    ]


def test_related_falls_back_to_tags_only_when_no_card_matches(idx):
    out = rank.related_pages(idx["pages"], [{"id": "other", "tags": ["Security"], "lapsed": False}])
    assert {r["path"] for r in out} == {"security/csrf", "security/same-origin-policy"}
    assert all(r["via"] == "tags" for r in out)


def test_a_card_touches_the_pages_that_list_it_and_no_others(idx):
    assert rank.pages_of_card(idx["pages"], "fixturecard0001") == [{"path": "web/http-caching", "title": "HTTP Caching"}]
    assert rank.pages_of_card(idx["pages"], "not-on-any-page") == []


# ---- the pages study touched --------------------------------------------------------
def test_study_pages_come_back_from_the_file_as_saved(tmp_path):
    svc = Service(FIXTURE, state_dir=tmp_path / "new" / "dir")
    assert svc.study_pages({}) == []
    saved = [{"path": "security/csrf", "title": "CSRF", "lapsed": ["fixturecard0003"]},
             {"path": "web/http-caching", "title": "HTTP Caching", "lapsed": []}]
    assert svc.save_study_pages({"pages": saved}) == {"saved": 2}
    assert Service(FIXTURE, state_dir=tmp_path / "new" / "dir").study_pages({}) == saved
    assert [p.name for p in (tmp_path / "new" / "dir").iterdir()] == ["study-pages.json"]


def test_study_pages_follow_the_wiki_gone_pages_out_and_titles_current(tmp_path):
    svc = Service(FIXTURE, state_dir=tmp_path)
    svc.save_study_pages({"pages": [{"path": "gone/page", "title": "Gone", "lapsed": []},
                                    {"path": "security/csrf", "title": "Old title", "lapsed": []}]})
    assert svc.study_pages({}) == [{"path": "security/csrf", "title": "CSRF", "lapsed": []}]


@pytest.mark.parametrize("content", ["not json {", '{"not": "a list"}', '["not an entry", 3]', '[{"path": []}, {"path": "gone", "lapsed": null}]'])
def test_a_broken_study_pages_file_reads_as_empty_and_is_replaced(tmp_path, content):
    (tmp_path / "study-pages.json").write_text(content)
    svc = Service(FIXTURE, state_dir=tmp_path)
    assert svc.study_pages({}) == []
    svc.save_study_pages({"pages": [{"path": "security/csrf", "title": "CSRF", "lapsed": []}]})
    assert [p["path"] for p in svc.study_pages({})] == ["security/csrf"]


def test_a_study_pages_entry_with_a_bad_lapsed_keeps_its_page(tmp_path):
    (tmp_path / "study-pages.json").write_text('[{"path": "security/csrf", "lapsed": null}]')
    assert Service(FIXTURE, state_dir=tmp_path).study_pages({}) == [{"path": "security/csrf", "title": "CSRF", "lapsed": []}]


def test_study_pages_are_spoken_over_the_protocol(tmp_path):
    handlers = Service(FIXTURE, state_dir=tmp_path).handlers()
    assert json.loads(respond(handlers, {"id": 1, "method": "studyPages"}))["result"] == []
    assert json.loads(respond(handlers, {"id": 2, "method": "pagesOfCard", "params": {"cardId": "fixturecard0003"}}))["result"][0]["path"] == "security/csrf"
    assert json.loads(respond(handlers, {"id": 3, "method": "saveStudyPages", "params": {"pages": []}}))["result"] == {"saved": 0}


def test_recent_ranks_by_last_review_then_coverage(idx):
    studied = [
        {"id": "fixturecard0001", "at": "2026-10-01"},
        {"id": "fixturecard0002", "at": "2026-10-01"},
        {"id": "fixturecard0003", "at": "2026-10-02"},
    ]
    out = rank.recently_studied_pages(idx["pages"], studied)
    assert [(r["path"], r["cards"]) for r in out] == [("security/csrf", 1), ("web/http-caching", 2)]


# ---- search ---------------------------------------------------------------------
def test_parse_qmd_skips_progress_lines_and_maps_paths():
    out = 'Expanding query...\n[{"file": "qmd://wiki/security/csrf.md", "title": "CSRF", "score": 0.9, "line": 4, "snippet": "@@ -3,4 @@ (2 before)\\n\\nThe naive   version"}]'
    assert search.parse_qmd(out) == [
        {"path": "security/csrf", "title": "CSRF", "score": 0.9, "line": 4, "snippet": "The naive version"}
    ]
    assert search.parse_qmd("no results") == []


def test_search_modes_pick_the_qmd_command():
    assert search.qmd_argv("x", "fast", 5)[:2] == ["qmd", "search"]
    deep = search.qmd_argv("x", "deep", 5)
    assert deep[:3] == ["qmd", "query", "--no-rerank"]


# ---- logs -----------------------------------------------------------------------
def test_session_log_starts_a_day_and_numbers_after_other_sessions(tmp_path):
    now = datetime(2026, 10, 6, 21, 5)
    first = logs.append_session(tmp_path, {"cardsReviewed": 3, "accuracy": 2 / 3, "lapses": ["csrf"]}, now)
    path = tmp_path / "logs" / "10" / "2026-10-06.md"
    assert first == {"path": str(path), "session": 1}
    with path.open("a") as fh:
        fh.write("\n## Session 2 — Walkthrough (21:30)\n- stuff\n")
    second = logs.append_session(tmp_path, {"cardsReviewed": 12, "repeats": 2, "duration": "11 min"}, now)
    assert second["session"] == 3
    text = path.read_text()
    assert text.startswith("# 2026-10-06\n\n## Session 1 — Study (21:05)\n- **Cards reviewed:** 3\n- **Accuracy:** 67%\n- **Lapses:** csrf\n")
    assert "## Session 3 — Study (21:05)\n- **Cards reviewed:** 12 (+2 intra-day repeats)" in text
    assert "- **Duration:** 11 min" in text
    assert "\n\n## Session 3" in text


# ---- protocol -------------------------------------------------------------------
def test_respond_returns_results_and_errors_with_the_id(svc):
    h = svc.handlers()
    assert json.loads(respond(h, {"id": 3, "method": "stamp"}))["id"] == 3
    assert "unknown method" in json.loads(respond(h, {"id": 4, "method": "nope"}))["error"]["message"]
    assert "unknown method" in json.loads(respond(h, ["not", "a", "request"]))["error"]["message"]


def test_markdown_renders_an_answer_with_resolved_wikilinks(svc):
    out = svc.markdown({"text": "# Answer\n\nOrigins: see [[csrf]] and [[nope]]."})
    assert out["blocks"][0]["kind"] == "rich"  # a leading H1 is dropped, as on pages
    assert '<a href="wiki:security/csrf">csrf</a>' in out["blocks"][0]["html"]
    assert '<span class="broken">nope</span>' in out["blocks"][0]["html"]


def test_highlight_keeps_each_run_of_code_apart(svc):
    res = json.loads(respond(svc.handlers(), {"id": 1, "method": "highlight", "params": {
        "segments": ["def double(n)", " <tag> "], "lang": "ruby"}}))["result"]
    assert len(res) == 2
    assert "class=" in res[0] and "double" in res[0]
    assert "&lt;" in res[1], "escaped, as it goes into rich text"


def test_highlight_reads_a_page_whole_so_its_css_is_css(svc):
    out = svc.highlight({"lang": "html", "segments": [
        "<style>", "  .row { display: ", "; }", "  /* one", "  two */", "</style>", "<p>hi</p>\n<b>x</b>"]})
    assert len(out) == 7
    assert '<span class="kw">display</span>' in out[1]
    assert out[3].endswith('<span class="cm">/* one</span>') and out[4] == '<span class="cm">  two */</span>'
    assert out[6].count("\n") == 1 and "hi" in out[6]


def test_highlight_keeps_the_text_exactly(svc):
    # A code card's blank draws it over what is typed, letter on letter.
    for lang in ("ruby", "python", "javascript", "typescript", "postgres", "html"):
        for code in ("", "  ", "\n\n  a = 1", "a\n  ", "a\n\n", "'x' < \"y\" &"):
            out = svc.highlight({"segments": [code], "lang": lang})[0]
            assert html.unescape(re.sub(r"</?span[^>]*>", "", out)) == code, (lang, code)


def test_highlight_of_an_unknown_language_is_only_escaped(svc):
    assert svc.highlight({"segments": ["a < b"], "lang": "nosuchlang"}) == ["a &lt; b"]


def test_highlight_takes_its_language_from_the_first_tag_pygments_knows(svc):
    out = svc.highlight({"segments": ["def double(n)"], "tags": ["dry", "ruby", "sql"]})
    assert '<span class="kw">def</span>' in out[0]
    assert svc.highlight({"segments": ["a < b"], "tags": ["dry", "web"]}) == ["a &lt; b"]
    # A language the block names itself wins over the tags, even an unknown one.
    assert svc.highlight({"segments": ["def f"], "lang": "nosuchlang", "tags": ["ruby"]}) == ["def f"]
