import QtQuick
import QtTest
import "../../study/Session.js" as S

TestCase {
  name: "Session"

  function card(id, tags, state) { return { id: id, front: "Front <b>" + id + "</b>", tags: tags || [], state: state || "review" } }

  function test_summary_counts_unique_cards_repeats_and_lapses() {
    var r = S.empty()
    r = S.shown(r, 1000)
    r = S.rated(r, card("a"), 1, 3, false, 2000)
    r = S.rated(r, card("b"), 3, 3, false, 3000)
    r = S.rated(r, card("a"), 3, 0, true, 61000)
    var s = S.summary(r)
    compare(s.cards, 2)
    compare(s.repeats, 1)
    compare(s.reviews, 3)
    compare(s.lapses, ["Front a"])
    compare(s.overrides, 1)
    compare(Math.round(s.accuracy * 100), 67)
    compare(s.minutes, 1)
  }

  function test_new_cards_count_once_and_only_when_new_before_the_rating() {
    var r = S.empty()
    r = S.rated(r, card("a", [], "new"), 1, 0, false, 1)
    r = S.rated(r, card("b", [], "review"), 3, 0, false, 2)
    r = S.rated(r, card("a", [], "learning"), 3, 0, true, 3)
    r = S.rated(r, card("c", [], "new"), 3, 0, false, 4)
    compare(S.summary(r).newCards, 2, "a and c; a's repeat is not counted again")
    compare(S.summary(S.unrated(r, 0)).newCards, 1, "an undone rating takes its new card back")
  }

  function test_a_past_session_reads_as_a_record() {
    var r = S.fromPast({ startTime: "2026-11-17T06:00:00.000Z", reviews: [
      { cardId: "a", front: "<b>A</b>", tags: ["web"], rating: 1, reviewedAt: "2026-11-17T06:01:00.000Z" },
      { cardId: "b", front: "B", tags: [], rating: 3, reviewedAt: "2026-11-17T06:02:00.000Z" },
      { cardId: "a", front: "<b>A</b>", tags: ["web"], rating: 3, reviewedAt: "2026-11-17T06:05:00.000Z" }
    ] })
    var s = S.summary(r)
    compare(s.cards, 2)
    compare(s.repeats, 1, "a's second rating")
    compare(s.lapses, ["A"])
    compare(s.minutes, 5, "from the session's start to its last rating")
    compare(S.studiedCards(r), [{ id: "a", tags: ["web"], lapsed: true }, { id: "b", tags: [], lapsed: false }])
    compare(S.ratedCards(r), [{ id: "a", front: "A", ratings: [1, 3] }, { id: "b", front: "B", ratings: [3] }])
  }

  // A lapse is an Again on a card in review: a new or learning card's Again is
  // learning it, a relearning card's the lapse it is still relearning.
  function test_only_an_again_on_a_review_card_is_a_lapse() {
    var r = S.empty()
    r = S.rated(r, card("n", ["web"], "new"), 1, 0, false, 1)
    r = S.rated(r, card("n", ["web"], "learning"), 1, 0, true, 2)
    r = S.rated(r, card("l", [], "relearning"), 1, 0, false, 3)
    r = S.rated(r, card("r", [], "review"), 1, 0, false, 4)
    compare(S.summary(r).lapses, ["Front r"])
    compare(S.studiedCards(r).map(function(c) { return c.lapsed }), [false, false, true])
    verify(!S.lapsed(r, "n"))
    verify(S.lapsed(r, "r"))
    compare(S.logEntry(r, null).lapses, ["Front r"])
  }

  // A past session's review carries its state from the server; one from before
  // the server kept it counts, as the server counts it.
  function test_a_past_review_lapses_by_its_state() {
    var r = S.fromPast({ startTime: "2026-11-17T06:00:00.000Z", reviews: [
      { cardId: "a", front: "A", tags: [], rating: 1, state: "new", reviewedAt: "2026-11-17T06:01:00.000Z" },
      { cardId: "b", front: "B", tags: [], rating: 1, state: "review", reviewedAt: "2026-11-17T06:02:00.000Z" },
      { cardId: "c", front: "C", tags: [], rating: 1, state: null, reviewedAt: "2026-11-17T06:03:00.000Z" }
    ] })
    compare(S.summary(r).lapses, ["B", "C"])
  }

  // The summary keeps a front whole (the view elides it); the log shortens it.
  function test_a_long_front_is_whole_in_the_summary_and_short_in_the_log() {
    var long = "x".repeat(80)
    var r = S.rated(S.empty(), { id: "a", front: long, tags: [], state: "review" }, 1, 0, false, 1)
    compare(S.summary(r).lapses, [long])
    compare(S.logEntry(r, null).lapses[0].length, 60)
  }

  function test_records_are_never_edited_in_place() {
    var a = S.empty()
    var b = S.rated(a, card("x"), 3, 3, false, 5)
    compare(a.reviews.length, 0)
    compare(b.reviews.length, 1)
    compare(S.shown(b, 9).firstShownMs, 9)
    compare(S.shown(S.shown(b, 9), 20).firstShownMs, 9)
  }

  function test_unrated_takes_the_last_rating_back() {
    var one = S.rated(S.shown(S.empty(), 0), card("a"), 3, 3, false, 100)
    var two = S.rated(S.leech(one, card("a"), 6, "kept"), card("b"), 1, 0, false, 200)
    var back = S.unrated(two, 0)
    compare(back.reviews.length, 1)
    compare(back.reviews[0].cardId, "a")
    compare(back.lastRatedMs, 100, "the rating before it is the last again")
    compare(back.leeches, [], "a leech dealt with since comes up again")
    compare(two.reviews.length, 2, "the record it was given is untouched")
    compare(S.unrated(S.unrated(two, 0), 0).reviews, [])
    compare(S.unrated(S.unrated(two, 0), 0).lastRatedMs, 0)
    compare(S.unrated(two, 1).leeches.length, 1, "lines from before the rating stay")
  }

  function test_studied_cards_marks_lapsed_once() {
    var r = S.rated(S.rated(S.empty(), card("a", ["web"]), 1, 0, false, 1), card("a", ["web"]), 3, 0, true, 2)
    compare(S.studiedCards(r), [{ id: "a", tags: ["web"], lapsed: true }])
  }

  function test_log_entry() {
    var r = S.explored(S.leech(S.rated(S.shown(S.empty(), 0), card("a"), 3, 3, false, 1), card("a"), 6, "kept"), "web/x")
    var e = S.logEntry(r, { verdict: "calibrated", marginal: false, true_retention: 0.85 })
    compare(e.cardsReviewed, 1)
    compare(e.calibration, "calibrated (true retention 85%)")
    compare(e.leeches, ["\"Front a\" (6 lapses) → kept"])
    compare(e.wikiExplored, ["web/x"])
  }
}
