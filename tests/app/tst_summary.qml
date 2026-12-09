import QtQuick

// The summary's lapsed cards: a row each, opening its walkthrough. A file of
// its own: it rewrites which cards are due.
OmvidaTest {
  name: "summary"

  // The CSRF card is in review; the origin card is new.
  readonly property string reviewCard: "fixturecard0003"
  readonly property string newCard: "fixturecard0004"

  function init() {
    if (study.phase !== "idle" && study.phase !== "done") study.endNow()
  }

  // An Again on each: the review card's is a lapse, the new card's is part of
  // learning it, so only the first gets a row.
  function test_only_the_review_cards_again_is_a_lapse_row_that_opens_its_walkthrough() {
    sqlWrite("UPDATE Card SET due = '2099-01-01T00:00:00.000+00:00'")
    sqlWrite("UPDATE Card SET due = '2020-01-01T00:00:00.000+00:00' WHERE id IN ('" + reviewCard + "','" + newCard + "')")
    startSession()
    var seen = {}
    for (let i = 0; i < 2; i++) {
      tryVerify(function() { return study.phase === "answering" }, 8000)
      verify(!seen[study.card.id], "two different cards first")
      seen[study.card.id] = true
      rate(1)
      tryVerify(function() { return study.phase !== "submitting" && study.phase !== "loading" }, 8000)
      if (study.phase === "answering") tryVerify(function() { return item("answerField").activeFocus }, 3000)
    }
    study.endNow()
    tryCompare(study, "phase", "done", 5000)

    var front = sql("SELECT front FROM Card WHERE id = '" + reviewCard + "'")[0][0]
    compare(study.summaryData.lapses, [front.replace(/<[^>]*>/g, "")])
    verify(item("summaryLapses").visible)
    verify(findNamed(target, "lapse:1") === null, "no row for the new card")
    var before = kittyCalls().length
    click("lapse:0")
    tryVerify(function() { return kittyCalls().length === before + 1 }, 3000)
    compare(kittyCalls()[before].slice(-1)[0], "/study-walkthrough " + study.summaryData.lapses[0])
  }
}
