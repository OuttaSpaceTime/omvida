pragma ComponentBehavior: Bound
import QtQuick

import "Exercise.js" as Exercise
import qs.core

// One try at a code card (agentic-spaced-repetition's exercises.ts, after Execute Program):
// what is typed in its blanks, the last result of running it, and the three ways
// the card ends up: a pass, a give-up, or neither yet. A logic object, as
// Navigator is: it holds no phases and no window. The session hands it the card
// and whether that card is being answered, and hears `settled` when the card is
// over; what that does to the phases (a second Shift+Enter writes the rating) is
// the session's, so undo, catching up and the log need nothing of code cards.
//
// A hint (Ctrl+H, once a check has failed, as giving up) is a nudge the deck
// server asks Claude for (agentic-spaced-repetition's exercise-hints.ts): it sees
// the code as typed and the hints before, so each goes a step further. Hints stay
// up while typing, unlike a check's result, as they are about the card and not
// the code of a moment ago. With one shown, a pass rates Hard: the server's rule,
// told by `hinted` on each check, since it keeps nothing per card between calls.
//
// It needs no reveal and no grade. It runs only on a check, never while typing:
// the developer asked for that, and some runs are slow (Postgres,
// a page in Chromium) or would answer the card (a prediction). A pass waits for one more
// Shift+Enter, with no step of choosing a rating. What a pass rates, and that a
// wrong try costs nothing, are the deck server's: `rating` comes with the result.
//
// It was StudySession's own, about a hundred lines and fifteen properties among
// the phases, which every other card kind had to read past.
QtObject {
  id: root

  required property JsonLineClient deck
  required property JsonLineClient wikiService
  property var card: null
  // Nothing comes of a reply that arrives once the card is no longer being answered.
  property bool answering: false

  readonly property bool active: card !== null && !!card.exercise
  property var answers: []        // one string per blank or prediction
  property var result: null       // the last run's result, shown as it stands
  property var html: ({})         // the code, highlighted, by segment
  property var inked: []          // per blank, { text, html }: the answer last highlighted
  property string explain: ""
  property string target: ""      // what the solution draws (a page's card), a PNG in base64
  property int checks: 0          // failed checks on this card
  property var hints: []          // the hints shown on this card, oldest first
  property bool hinting: false    // one is on its way
  property bool gaveUp: false
  property int rating: 0          // what a pass or a give-up rates, once moved on from
  property bool blockFocused: false // a multi-line blank has the keyboard
  property int seq: 0
  property int hintSeq: 0         // as `seq`, for hints: typing must not drop one
  readonly property bool canGiveUp: active && answering && checks >= Config.codeGiveUpAfter
  readonly property bool canHint: active && answering && !hinting && checks >= Config.codeHintAfter
  // Whatever was typed, for what doesn't care which blank.
  readonly property string typed: answers.join("\n")

  signal checked(string status)
  signal answersSet()   // the answers changed other than by typing: the blanks show them
  signal settled()      // a pass or a give-up: the card is over, until Shift+Enter moves on
  signal toastRequested(string text)

  function reset() {
    root.seq++
    root.answers = []
    root.result = null
    root.html = ({})
    root.inked = []
    root.explain = ""
    root.target = ""
    root.checks = 0
    root.hintSeq++
    root.hints = []
    root.hinting = false
    root.gaveUp = false
    root.rating = 0
    root.blockFocused = false
  }

  // The answers' colours, again whenever they change, typed or not. Later than the
  // change, so several in one turn are one request. Nothing waits for it: a blank
  // carries the last colours over until it comes (Exercise.recolour).
  onAnswersChanged: Qt.callLater(root.ink)
  function ink() {
    if (!root.active || root.answers.length === 0) return
    var ex = root.card.exercise
    var answers = root.answers
    var runs = Exercise.answerRuns(ex.parts, answers)
    // A page is asked about in JavaScript, and so predicted in it.
    var lang = ex.kind === "predict" && ex.lang === "html" ? "javascript" : ex.lang
    var id = root.card.id
    wikiService.call("highlight", { segments: runs.segments, lang: lang }, function(err, html) {
      if (err || !root.card || root.card.id !== id) return
      root.inked = answers.map(function(text, i) { return { text: text, html: html[runs.at[i]] } })
    })
  }

  function setUp() {
    var ex = root.card.exercise
    root.answers = Exercise.startAnswers(ex.parts, ex.answers)
    root.answersSet()
    var id = root.card.id
    wikiService.call("highlight", { segments: Exercise.segments(ex.parts), lang: ex.lang }, function(err, html) {
      // Without it the code is plain, which is no reason to say anything.
      if (!err && root.card && root.card.id === id) root.html = html
    })
    // On its own rather than with the card: it takes a browser's start.
    if (ex.pictured) deck.call("exerciseTarget", { cardId: id }, function(err, res) {
      if (!err && root.card && root.card.id === id) root.target = res.picture || ""
    })
  }

  // The try as the discuss prompt tells it (Launch.codeTryText): what is in the
  // blanks, the last check's verdict, whether it was given up, the hints shown.
  // Here, beside the state it reads, so the session asks for it whole.
  function account() {
    return { answers: root.answers, verdict: Exercise.verdict(root.result), gaveUp: root.gaveUp, hints: root.hints }
  }

  // What the undo of a rating needs to bring this card back as it was.
  function snapshot() {
    return { answers: root.answers, result: root.result, explain: root.explain, gaveUp: root.gaveUp, hints: root.hints }
  }

  function restore(saved) {
    root.result = saved.result
    root.explain = saved.explain
    root.answers = saved.answers
    root.gaveUp = saved.gaveUp
    root.hints = saved.hints || []
    root.answersSet()
  }

  function setAnswer(index, text) {
    if (!root.answering || root.answers[index] === text) return
    var next = root.answers.slice()
    next[index] = text
    root.answers = next
    // What a check said was about the code before this change: it goes, and the
    // next check says it again. So does a check still on its way (`seq`), or its
    // answer would land on code that is no longer there.
    root.seq++
    root.result = null
  }

  // A call about the card up, replacing the one before: its answer counts only
  // while it is the latest and the card is still being answered.
  function request(method, params, then) {
    var mine = ++root.seq
    deck.call(method, Object.assign({ cardId: root.card.id }, params), function(err, res) {
      if (mine !== root.seq || !root.answering) return
      if (err) { root.toastRequested(err); return }
      then(res)
    })
  }

  function settle(rating, explain) {
    root.rating = rating
    root.explain = explain
    root.settled()
  }

  // A try, whatever comes of it. A wrong one and an error count only towards
  // being offered the way out.
  function check() {
    if (!root.answering || !root.active) return
    request("runExercise", { answers: Exercise.sentAnswers(root.card.exercise.parts, root.answers), hinted: root.hints.length > 0 }, function(res) {
      root.result = res
      if (res.status !== "pass") root.checks++
      root.checked(res.status)
      if (res.rating !== null) root.settle(res.rating, res.explain || "")
    })
  }

  // One more hint, on the code as it stands. Its own sequence, not `seq`: typing
  // while it comes is what a hint is for, and a check meanwhile is no reason to
  // drop it either. A new card (reset) or the card no longer answered drops it.
  function hint() {
    if (!root.canHint) return
    var mine = ++root.hintSeq
    var id = root.card.id
    root.hinting = true
    deck.call("hintExercise", { cardId: id, answers: Exercise.sentAnswers(root.card.exercise.parts, root.answers), previous: root.hints }, function(err, res) {
      if (mine !== root.hintSeq || !root.card || root.card.id !== id) return
      root.hinting = false
      if (!root.answering) return
      if (err) { root.toastRequested(err); return }
      root.hints = root.hints.concat([res.hint])
    })
  }

  // The solution, with the reason, up until the next key: reading it is the
  // point of having given up. Rated then, not now, as a card still on screen
  // can be noted or discussed first.
  function giveUp() {
    if (!root.canGiveUp) return
    request("revealExercise", {}, function(res) {
      root.gaveUp = true
      root.result = res.result
      root.answers = Exercise.shownAnswers(root.card.exercise.parts, res.answers)
      root.answersSet()
      root.settle(res.rating, res.explain)
    })
  }
}
