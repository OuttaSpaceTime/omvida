import QtQuick

// Code cards in a session: running what is typed, checking it, passing, giving
// up, and the undo and the keys around them. The session is only code cards
// (seed_deck.py --code): a prediction, a fill, a block to write, a page. The runner and
// the rules are the deck server's real ones, in its real sandbox.
OmvidaTest {
  name: "code"

  function init() {
    if (study.phase !== "idle" && study.phase !== "done") study.endNow()
    compare(run(["python3", repo + "/tests/fixtures/seed_deck.py", deckDb, "--code"]).code, 0, "seeded")
    sqlWrite("DELETE FROM Review WHERE id NOT LIKE 'fixturereview%'")
  }

  // A session, on the card of this kind: the others are skipped past.
  function onCard(kind, lang) {
    startSession()
    tryVerify(function() { return study.isCode }, 5000, "a code card is up")
    while (study.card.exercise.kind !== kind || study.card.exercise.lang !== (lang || "ruby")) {
      let at = study.card.id
      study.skip()
      tryVerify(function() { return study.phase === "answering" && study.card.id !== at }, 5000)
    }
    tryVerify(function() { return item("codeBlank:0").activeFocus }, 3000, "the first blank has the keyboard")
  }

  function verdict() { return item("codeVerdict").text }

  function test_a_code_card_shows_the_brief_and_blanks_and_not_the_answer() {
    onCard("fill")
    compare(item("codeBrief").html, "Keep the even numbers, squared.")
    compare(item("statusMode").text, "CODE")
    compare(item("codeBlank:0").text, "")
    compare(findNamed(target, "answerField"), null, "no ordinary answer box")
    verify(JSON.stringify(study.card.exercise).indexOf('"map"') === -1, "the solution isn't in what the app was sent")
    compare(item("codeExpected:0").text, "[4]", "the goal is on show from the start")
    compare(item("codeActual:0").text, "–")
  }

  // ---- nothing runs while typing --------------------------------------------------
  function test_typing_runs_nothing() {
    onCard("fill")
    type("select")
    wait(900)   // far past any pause a run could have hung on
    compare(study.code.result, null, "no run")
    compare(item("codeActual:0").text, "–")
    compare(findNamed(target, "codeVerdict"), null, "nothing said")
    compare(study.phase, "answering")
    compare(reviews().length, 0)
  }

  // What a check said was about the old code: typing takes it off, and the next
  // check says it again.
  function test_typing_clears_what_a_check_said() {
    onCard("fill")
    type("nope")
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryVerify(function() { return item("codeActual:0").text.indexOf("NoMethodError") !== -1 }, 5000, "the check shows the error")
    verify(item("codeActual:0").text.indexOf("main.rb:2") !== -1, "with the line: " + item("codeActual:0").text)
    verify(item("codeCard").shaking)
    type("x")
    compare(study.code.result, null)
    compare(item("codeActual:0").text, "–")
    wait(600)
    compare(study.code.result, null, "and nothing brought it back")
  }

  // A check still running when the code changes was about the old code: its
  // answer is dropped, not shown over the new one.
  function test_typing_drops_a_check_still_running() {
    onCard("fill")
    type("map")
    key(Qt.Key_Return, Qt.ShiftModifier)
    type("x")   // before the deck server answers
    wait(900)
    compare(study.code.result, null, "the old check's answer never shows")
    compare(study.code.checks, 0)
    compare(study.phase, "answering")
  }

  // A syntax error is said by a check, like any other.
  function test_a_syntax_error_is_said_by_a_check() {
    onCard("fill")
    type("map {")
    compare(findNamed(target, "codeError"), null)
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryVerify(function() { return item("codeError").text !== "" }, 5000, "the check says it")
    verify(item("codeError").text.indexOf("main.rb") !== -1, item("codeError").text)
    verify(item("codeCard").shaking)
    type("{")
    tryVerify(function() { return findNamed(target, "codeError") === null }, 5000, "the old error goes")
    compare(study.code.result, null)
  }

  // ---- a check -------------------------------------------------------------------
  // Passed: the result and the why stay up, unrated, until Shift+Enter again.
  function pass() {
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryCompare(study, "phase", "revealed", 5000)
    compare(study.code.rating, 3)
  }
  function moveOn() {
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryVerify(function() { return reviews().length === 1 }, 5000)
  }

  function test_a_pass_waits_for_a_second_shift_enter_then_rates_good_and_moves_on() {
    onCard("fill")
    var cardId = study.card.id
    type("map")
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryVerify(function() { return item("codeCard").flashing }, 5000, "the pass flashes")
    compare(verdict(), "✓ matches")
    tryCompare(item("codeExplain"), "visible", true, 2000)
    wait(1800)   // past anything that used to move on by itself
    compare(study.phase, "revealed", "it stays up")
    compare(study.card.id, cardId)
    compare(reviews().length, 0, "not rated yet")
    compare(findNamed(target, "rate:3"), null, "no rating to choose")
    verify(item("codeBlank:0").readOnly)
    key(Qt.Key_Return)
    compare(study.phase, "revealed", "a plain Enter doesn't move on")
    moveOn()
    compare(reviews()[0], [cardId, 3], "rated Good with no step of choosing")
    tryVerify(function() { return study.phase === "answering" && study.card.id !== cardId || study.phase === "done" }, 8000, "and on to the next")
  }

  function test_esc_on_a_pass_still_writes_it() {
    onCard("fill")
    var cardId = study.card.id
    type("map")
    pass()
    key(Qt.Key_Escape)
    tryCompare(study, "phase", "done", 5000)
    compare(reviews().length, 1)
    compare(reviews()[0], [cardId, 3])
  }

  function test_enter_in_an_inline_blank_checks_as_well() {
    onCard("fill")
    type("map")
    key(Qt.Key_Return)
    tryCompare(study, "phase", "revealed", 5000)
    compare(study.code.rating, 3)
  }

  function test_a_wrong_check_shakes_and_costs_nothing() {
    onCard("fill")
    var cardId = study.card.id
    type("select")
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryVerify(function() { return item("codeCard").shaking }, 5000, "the check shakes")
    compare(verdict(), "1 of 2 match")
    compare(study.phase, "answering", "the card stays")
    compare(reviews().length, 0)
    // As many as it takes, then Good all the same.
    item("codeBlank:0").selectAll()
    type("map")
    pass()
    moveOn()
    compare(reviews()[0], [cardId, 3], "tries don't lower the rating")
  }

  function test_an_error_checked_shakes_and_stays_on_screen() {
    onCard("fill")
    type("nope")
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryVerify(function() { return item("codeCard").shaking }, 5000)
    verify(item("codeActual:0").text.indexOf("NoMethodError") !== -1)
    wait(600)
    verify(item("codeActual:0").text.indexOf("NoMethodError") !== -1, "an error stays")
    compare(reviews().length, 0)
  }

  function test_an_empty_check_counts_as_a_try_and_says_so_without_a_shake() {
    onCard("fill")
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryVerify(function() { return study.code.canGiveUp }, 5000, "the way out opens")
    compare(verdict(), "fill in the blanks")
    verify(!item("codeCard").shaking)
  }

  function test_code_can_be_typed_with_shift_digits() {
    onCard("fill")
    type("!\"$")
    compare(item("codeBlank:0").text, "!\"$")
    compare(study.picked, 0)
    compare(study.phase, "answering")
  }

  // ---- a page ----------------------------------------------------------------------
  function test_a_page_is_drawn_on_a_check_beside_its_target() {
    onCard("fill", "html")
    tryVerify(function() { return item("codeTarget").status === Image.Ready }, 10000, "the target is up before any check")
    compare(item("codePicture").source.toString(), "", "nothing of yours yet")
    compare(study.code.checks, 0)
    type("justify-content: center")
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryVerify(function() { return item("codePicture").status === Image.Ready }, 10000, "a wrong try is drawn")
    compare(verdict(), "doesn't match")
    verify(item("codePicture").source.toString() !== item("codeTarget").source.toString())
    item("codeBlank:0").selectAll()
    type("gap: 200px")
    compare(item("codePicture").source.toString(), "", "typing takes the old one off")
    pass()
    compare(item("codePicture").source.toString(), item("codeTarget").source.toString(), "other CSS, the same page")
  }

  function test_other_code_has_no_pictures() {
    onCard("fill")
    compare(findNamed(target, "codePicture"), null)
    compare(findNamed(target, "codeTarget"), null)
  }

  // ---- a prediction --------------------------------------------------------------
  function test_a_prediction_shows_no_output_until_it_is_right() {
    onCard("predict")
    type("[2, 4]")
    wait(700)
    compare(study.code.result, null, "typing runs nothing: the code would answer it")
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryVerify(function() { return item("codeCard").shaking }, 5000)
    compare(verdict(), "doesn't match")
    compare(item("codeActual:0").text, "–", "the real value stays hidden")
    compare(item("codeExpected:0").text, "[2, 4]", "beside what you said")
    compare(findNamed(target, "codeOutput"), null, "and what it printed")
  }

  function test_a_prediction_passes_on_any_expression_of_the_value() {
    onCard("predict")
    var cardId = study.card.id
    type("[3 - 2, 2]")
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryVerify(function() { return item("codeCard").flashing }, 5000)
    compare(item("codeActual:0").text, "[1, 2]")
    compare(item("codeOutput").text, "ran")
    moveOn()
    compare(reviews()[0], [cardId, 3])
  }

  // The words besides a value are the deck server's, for the card's language:
  // Ruby has no type check, so no "type error". A fill has none at all.
  function test_a_prediction_says_it_may_answer_error_and_a_value_isnt_one() {
    onCard("predict")
    compare(item("codeOutcomes").text, "a value, or error")
    type("error")
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryVerify(function() { return item("codeCard").shaking }, 5000)
    compare(verdict(), "doesn't match", "it gives a value, so error is wrong")
    compare(item("codeActual:0").text, "–", "and says nothing of what it gives")
  }

  function test_a_fill_has_no_outcomes_line() {
    onCard("fill")
    compare(findNamed(target, "codeOutcomes"), null)
  }

  function test_a_prediction_that_does_not_parse_says_so_and_isnt_wrong() {
    onCard("predict")
    type("[1,")
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryVerify(function() { return verdict() === "error" }, 5000)
    verify(item("codeActual:0").text.indexOf("goal 1") !== -1, item("codeActual:0").text)
  }

  // ---- a block to write ----------------------------------------------------------
  function test_a_block_takes_newlines_and_checks_on_shift_enter() {
    onCard("compose")
    verify(study.code.blockFocused, "the block has the keyboard")
    compare(item("codeBlank:0").text, "  ", "a method's body starts indented")
    type("x = n")
    key(Qt.Key_Return)
    compare(item("codeBlank:0").text, "  x = n\n  ", "Enter is a newline, keeping the indentation")
    type("x * 2")
    key(Qt.Key_Return)
    pass()
    moveOn()
    compare(reviews()[0][1], 3)
  }

  // The bug: `new_list` with no Enter after it ran into `end` as `new_listend`.
  function test_a_block_with_no_newline_after_its_last_line_still_runs() {
    onCard("compose")
    type("n * 2")
    compare(item("codeBlank:0").text, "  n * 2")
    pass()
    compare(verdict(), "✓ matches")
  }

  function test_a_block_indents_as_an_editor_does() {
    onCard("compose")
    var blank = item("codeBlank:0")
    type("[1].each do |x|")
    key(Qt.Key_Return)
    compare(blank.text, "  [1].each do |x|\n    ", "one further after a do")
    type("x")
    key(Qt.Key_Return)
    compare(blank.text, "  [1].each do |x|\n    x\n    ")
    type("end")
    key(Qt.Key_Return)
    compare(blank.text, "  [1].each do |x|\n    x\n  end\n  ", "end comes back out")
    key(Qt.Key_Backspace)
    compare(blank.text, "  [1].each do |x|\n    x\n  end\n", "an indent goes whole")
    key(Qt.Key_Tab)
    compare(blank.text, "  [1].each do |x|\n    x\n  end\n  ", "Tab puts it back")
    verify(blank.activeFocus, "and stays in the block")
    key(Qt.Key_Backtab, Qt.ShiftModifier)
    compare(blank.text, "  [1].each do |x|\n    x\n  end\n", "Shift+Tab takes it off")
    type("nx")
    compare(blank.text.slice(-2), "nx", "the cursor stayed at the end of it all")
  }

  function test_the_key_list_of_a_block_says_what_its_keys_do() {
    onCard("compose")
    key(Qt.Key_Question, Qt.AltModifier)
    compare(item("keyHelp:check").keys, "shift+enter")
    compare(item("keyHelp:new line, indented").keys, "enter")
    compare(item("keyHelp:indent").keys, "tab")
    compare(item("keyHelp:outdent").keys, "shift+tab")
    item("keyHelp:give up")
    item("keyHelp:discuss")
    item("keyHelp:note")
    item("keyHelp:check quality")
    item("keyHelp:skip")
    item("keyHelp:end")
    item("keyHelp:delete")
    compare(findNamed(target, "keyHelp:reveal"), null, "not an ordinary card's")
    key(Qt.Key_Escape)
    tryVerify(function() { return findNamed(target, "keyHelp:check") === null }, 3000)
  }

  function test_the_key_list_says_how_to_move_on_from_a_pass() {
    onCard("fill")
    type("map")
    pass()
    key(Qt.Key_Question, Qt.AltModifier)
    compare(item("keyHelp:next").keys, "shift+enter")
    compare(findNamed(target, "keyHelp:check"), null, "nothing left to check")
    key(Qt.Key_Escape)
    tryVerify(function() { return findNamed(target, "keyHelp:next") === null }, 3000)
    compare(study.phase, "revealed", "Esc closed the list, not the session")
  }

  // ---- giving up -----------------------------------------------------------------
  function test_giving_up_needs_a_try_shows_the_solution_and_rates_again() {
    onCard("fill")
    var cardId = study.card.id
    key(Qt.Key_G, Qt.ControlModifier)
    compare(study.phase, "answering", "not before a check has failed")
    type("select")
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryVerify(function() { return study.code.canGiveUp }, 5000)
    key(Qt.Key_G, Qt.ControlModifier)
    tryCompare(study, "phase", "revealed", 5000)
    compare(item("codeBlank:0").text, "map", "the solution in the blank")
    verify(item("codeBlank:0").readOnly)
    compare(verdict(), "the solution", "no tick for having given up")
    compare(item("codeActual:0").text, "[4]", "run, and seen to work")
    verify(item("codeExplain").visible, "with the reason")
    compare(reviews().length, 0, "the card stays up to be read")
    compare(findNamed(target, "rate:1"), null, "no rating to choose")
    key(Qt.Key_Question, Qt.AltModifier)
    compare(item("keyHelp:next, rated again").keys, "shift+enter", "the key list names what it writes")
    key(Qt.Key_Escape)
    tryVerify(function() { return findNamed(target, "keyHelp:next, rated again") === null }, 3000)
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryVerify(function() { return reviews().length === 1 }, 5000)
    compare(reviews()[0], [cardId, 1], "rated Again")
  }

  // ---- hints ---------------------------------------------------------------------
  function hints() { return jsonLines(outDir + "/hints.jsonl") }

  function test_a_hint_needs_a_try_and_each_goes_a_step_further() {
    onCard("fill")
    var before = hints().length
    key(Qt.Key_H, Qt.ControlModifier)
    wait(500)
    compare(hints().length, before, "not before a check has failed")
    compare(findNamed(target, "codeHints"), null)
    compare(item("codeBlank:0").text, "", "and Ctrl+H typed nothing")
    type("select")
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryVerify(function() { return study.code.canHint }, 5000)
    key(Qt.Key_H, Qt.ControlModifier)
    tryCompare(item("codeHint:0"), "text", "Fixture hint 1.", 5000)
    var prompt = hints()[before][0]
    verify(prompt.indexOf("blank 1: select") !== -1, "the code as typed went with it")
    verify(prompt.indexOf("<earlier_hints>") === -1)
    type("x")
    verify(item("codeHint:0").visible, "typing keeps the hint, as it isn't about the code of a moment ago")
    key(Qt.Key_H, Qt.ControlModifier)
    tryCompare(item("codeHint:1"), "text", "Fixture hint 2.", 5000)
    verify(hints()[before + 1][0].indexOf("1. Fixture hint 1.") !== -1, "the hint before went with the next")
    compare(study.phase, "answering")
    compare(reviews().length, 0, "a hint writes nothing")
  }

  function test_a_pass_after_a_hint_rates_hard() {
    onCard("fill")
    var cardId = study.card.id
    type("select")
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryVerify(function() { return study.code.canHint }, 5000)
    key(Qt.Key_H, Qt.ControlModifier)
    tryVerify(function() { return study.code.hints.length === 1 }, 5000)
    // The blank still holds "select": swap it for the answer.
    for (let i = 0; i < 6; i++) key(Qt.Key_Backspace)
    type("map")
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryCompare(study, "phase", "revealed", 5000)
    compare(study.code.rating, 2, "the deck server's rating for it")
    key(Qt.Key_Question, Qt.AltModifier)
    compare(item("keyHelp:next, rated hard").keys, "shift+enter", "the key list says what it writes")
    key(Qt.Key_Escape)
    tryVerify(function() { return findNamed(target, "keyHelp:check") === null && findNamed(target, "keyHelp:next, rated hard") === null }, 3000)
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryVerify(function() { return reviews().length === 1 }, 5000)
    compare(reviews()[0], [cardId, 2], "rated Hard")
  }

  function test_a_hint_button_comes_once_a_check_failed() {
    onCard("fill")
    compare(findNamed(target, "codeHintButton"), null, "not before a try")
    type("select")
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryCompare(item("codeHintButton"), "label", "hint", 5000)
    click("codeHintButton")
    tryCompare(item("codeHint:0"), "text", "Fixture hint 1.", 5000)
    tryCompare(item("codeHintButton"), "label", "another hint", 3000)
    click("codeHintButton")
    tryCompare(item("codeHint:1"), "text", "Fixture hint 2.", 5000)
    for (let i = 0; i < 6; i++) key(Qt.Key_Backspace)
    type("map")
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryCompare(study, "phase", "revealed", 5000)
    compare(findNamed(target, "codeHintButton"), null, "gone once it passed")
    verify(item("codeHint:1").visible, "the hints stay with the answer")
  }

  function test_the_key_list_offers_a_hint_once_a_check_failed() {
    onCard("fill")
    key(Qt.Key_Question, Qt.AltModifier)
    compare(item("keyHelp:hint").keys, "ctrl+H")
    key(Qt.Key_Escape)
    tryVerify(function() { return findNamed(target, "keyHelp:hint") === null && item("codeBlank:0").activeFocus }, 3000)
    type("select")
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryVerify(function() { return study.code.canHint }, 5000)
    key(Qt.Key_Question, Qt.AltModifier)
    click("keyHelp:hint")
    tryVerify(function() { return study.code.hints.length === 1 }, 5000)
  }

  // ---- discussing the answer -----------------------------------------------------
  // Under the why, once it is over: Ctrl+D's discuss, with what ran.
  function test_the_answer_has_a_discuss_button_that_opens_claude_with_the_try() {
    onCard("fill")
    compare(findNamed(target, "codeDiscuss"), null, "not before the answer")
    type("select")
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryVerify(function() { return study.code.canHint }, 5000)
    key(Qt.Key_H, Qt.ControlModifier)
    tryVerify(function() { return study.code.hints.length === 1 }, 5000)
    key(Qt.Key_G, Qt.ControlModifier)
    tryCompare(study, "phase", "revealed", 5000)
    var before = kittyCalls().length
    click("codeDiscuss")
    tryVerify(function() { return kittyCalls().length === before + 1 }, 3000)
    var argv = kittyCalls()[before]
    var prompt = argv[argv.indexOf("claude") + 1]
    verify(prompt.indexOf("This is a code card (fill, ruby)") !== -1, prompt)
    verify(prompt.indexOf("I gave up, and the app showed the solution:\nBlank 1: map") !== -1, prompt)
    verify(prompt.indexOf("Hints the app gave me:\n1. Fixture hint 1.") !== -1, prompt)
    verify(prompt.indexOf("My answer:") === -1, "the blanks instead of the answer run together")
    compare(study.phase, "revealed", "the card stays up")
    compare(reviews().length, 0)
  }

  // ---- around it -----------------------------------------------------------------
  function test_undo_brings_a_passed_card_back_with_its_answer_and_the_keycaps() {
    onCard("fill")
    var cardId = study.card.id
    type("map")
    pass()
    moveOn()
    key(Qt.Key_Z, Qt.ControlModifier)
    tryVerify(function() { return study.phase === "revealed" && study.card && study.card.id === cardId }, 8000)
    tryVerify(function() { return reviews().length === 0 }, 5000)
    compare(item("codeBlank:0").text, "map")
    verify(item("rate:3").visible, "the keycaps, to correct it by hand")
    verify(item("rate:3").marked)
    compare(item("codeVerdict").text, "✓ matches")
    var four = item("rate:4")
    key(Qt.Key_4, Qt.ShiftModifier)
    verify(four.marked, "another rating can be picked")
  }

  function test_the_key_list_is_a_code_cards() {
    onCard("fill")
    key(Qt.Key_Question, Qt.AltModifier)
    compare(item("keyHelp:check").keys, "enter, shift+enter", "either checks in an inline blank")
    item("keyHelp:give up")
    compare(findNamed(target, "keyHelp:indent"), null, "indenting is a block's")
    key(Qt.Key_Escape)
    tryVerify(function() { return findNamed(target, "keyHelp:check") === null && item("codeBlank:0").activeFocus }, 3000)
    type("sel")
    key(Qt.Key_Question, Qt.AltModifier)
    item("keyHelp:undo typing")
    key(Qt.Key_Escape)
  }

  function test_skip_leaves_no_rating_and_clears_the_card() {
    onCard("fill")
    var cardId = study.card.id
    type("select")
    key(Qt.Key_S, Qt.ControlModifier)
    tryVerify(function() { return study.phase === "answering" && study.card.id !== cardId }, 5000)
    compare(reviews().length, 0)
    compare(study.code.result, null)
  }

  // ---- what else can happen to a card up ---------------------------------------
  // The give-up comes back as one: the solution, not a pass of the developer's.
  function test_undo_brings_a_give_up_back_as_a_give_up() {
    onCard("fill")
    type("select")
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryVerify(function() { return study.code.canGiveUp }, 5000)
    key(Qt.Key_G, Qt.ControlModifier)
    tryCompare(study, "phase", "revealed", 5000)
    var cardId = study.card.id
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryVerify(function() { return reviews().length === 1 }, 5000)
    key(Qt.Key_Z, Qt.ControlModifier)
    tryVerify(function() { return study.phase === "revealed" && study.card && study.card.id === cardId }, 8000)
    verify(study.code.gaveUp)
    compare(verdict(), "the solution")
    verify(item("rate:1").marked, "Again, as given, to correct by hand")
  }

  function exerciseWithTwoBlanks() {
    return JSON.stringify({
      kind: "fill", lang: "ruby", brief: "Two blanks.",
      source: "a = {{c1::1}}\nb = {{c1::2}}",
      cases: [{ expr: "a + b", goal: "3" }],
      explain: "Addition."
    })
  }
  function rewrite(id, exercise) {
    sqlWrite("UPDATE Card SET exercise = '" + exercise + "', updatedAt = strftime('%Y-%m-%dT%H:%M:%f+00:00', 'now') WHERE id = '" + id + "'")
  }

  // Ctrl+Q fixing the card while it is being typed in, say.
  function test_a_card_changed_mid_answer_starts_over_with_the_keyboard() {
    onCard("fill")
    type("select")
    rewrite(study.card.id, exerciseWithTwoBlanks())
    tryCompare(item("codeBrief"), "html", "Two blanks.", 15000)
    compare(item("codeBlank:0").text, "")
    compare(study.code.answers, ["", ""])
    tryVerify(function() { return item("codeBlank:0").activeFocus }, 3000, "the keyboard came back")
    type("1")
    tryCompare(item("codeBlank:0"), "text", "1", 3000)
    compare(study.code.answers, ["1", ""])
  }

  function test_the_key_list_closing_hands_the_keyboard_back_to_the_same_blank() {
    onCard("fill")
    rewrite(study.card.id, exerciseWithTwoBlanks())
    tryCompare(item("codeBrief"), "html", "Two blanks.", 15000)
    tryVerify(function() { return item("codeBlank:0").activeFocus }, 3000)
    key(Qt.Key_Tab)
    tryVerify(function() { return item("codeBlank:1").activeFocus }, 3000)
    key(Qt.Key_Question, Qt.AltModifier)
    item("keyHelp:check")
    key(Qt.Key_Escape)
    tryVerify(function() { return item("codeBlank:1").activeFocus }, 3000, "not back at the first")
  }

  // A long answer wraps inside the listing, and takes the code after it along.
  function test_a_long_answer_stays_inside_the_listing() {
    onCard("fill")
    var long = ""
    for (let i = 0; i < 200; i++) long += "x"
    study.code.answers = [long]
    study.code.answersSet()
    var blank = item("codeBlank:0")
    var listing = item("codeListing")
    tryVerify(function() { return blank.lineCount > 1 }, 3000, "it wraps")
    tryVerify(function() { return blank.mapToItem(listing, blank.width, 0).x <= listing.width }, 3000,
              "right edge " + blank.mapToItem(listing, blank.width, 0).x + " of " + listing.width)
  }

  // ---- several blanks, one of them a block --------------------------------------
  function mixedExercise() {
    return JSON.stringify({
      kind: "fill", lang: "ruby", brief: "An inline blank and a block.",
      source: "a = {{c1::1}}\ndef f\n{{c1::  2\n}}end",
      cases: [{ expr: "a + f", goal: "3" }],
      explain: "Both."
    })
  }

  function test_tab_and_ctrl_tab_move_between_blanks_and_the_key_list_says_which() {
    onCard("fill")
    rewrite(study.card.id, mixedExercise())
    tryCompare(item("codeBrief"), "html", "An inline blank and a block.", 15000)
    tryVerify(function() { return item("codeBlank:0").activeFocus }, 3000)
    key(Qt.Key_Question, Qt.AltModifier)
    compare(item("keyHelp:next blank").keys, "tab", "Tab moves on from an inline blank")
    key(Qt.Key_Escape)
    tryVerify(function() { return item("codeBlank:0").activeFocus }, 3000)
    key(Qt.Key_Tab)
    tryVerify(function() { return item("codeBlank:1").activeFocus }, 3000, "to the block")
    verify(study.code.blockFocused)
    var before = item("codeBlank:1").text
    key(Qt.Key_Tab)
    verify(item("codeBlank:1").text.length > before.length, "Tab indents in a block")
    verify(item("codeBlank:1").activeFocus, "and stays in it")
    key(Qt.Key_Question, Qt.AltModifier)
    compare(item("keyHelp:next blank").keys, "ctrl+tab", "a block takes Tab for itself")
    key(Qt.Key_Escape)
    tryVerify(function() { return item("codeBlank:1").activeFocus }, 3000)
    key(Qt.Key_Tab, Qt.ControlModifier)
    tryVerify(function() { return item("codeBlank:0").activeFocus }, 3000, "Ctrl+Tab wraps round to the first")
    verify(!study.code.blockFocused)
  }

  // ---- colour, and a block after its indentation ----------------------------------
  // The coloured text lies over the typed one, so every letter has to be in its place.
  function verifyInkCovers(blank, ink) {
    compare(ink.getText(0, ink.length).replace(/\u2029/g, "\n"), blank.text)   // rich text's newline
    for (let i = 0; i <= blank.length; i++) {
      let a = blank.positionToRectangle(i)
      let b = ink.positionToRectangle(i)
      verify(Math.abs(a.x - ink.x - b.x) < 1 && Math.abs(a.y - ink.y - b.y) < 1,
             "letter " + i + ": " + a.x + "," + a.y + " and " + b.x + "," + b.y)
    }
  }

  function indentedExercise(lang, source, expr) {
    return JSON.stringify({ kind: "compose", lang: lang, brief: "Indented.", source: source,
                            cases: [{ expr: expr, goal: "[2, 4]" }], explain: "So." })
  }

  function test_what_is_typed_is_coloured_in_place() {
    onCard("compose")
    var blank = item("codeBlank:0")
    var ink = item("codeInk:0")
    key(Qt.Key_Return)
    type("if n == 1 # one")
    verifyInkCovers(blank, ink)
    key(Qt.Key_Return)
    key(Qt.Key_Return)
    type("\"<b>  & #{n}\"")
    key(Qt.Key_Return)
    verifyInkCovers(blank, ink)
    tryVerify(function() { return study.code.inked[0].text === blank.text }, 3000, "the last key's colours came")
    verify(study.code.inked[0].html.indexOf("<span class=\"kw\">if</span>") !== -1, study.code.inked[0].html)
    verifyInkCovers(blank, ink)
    var long = "  x = "
    for (let i = 0; i < 60; i++) long += "word" + i + " + "
    blank.setAnswer("a\n\n")
    verifyInkCovers(blank, ink)
    blank.setAnswer("\n\n" + long)
    tryVerify(function() { return blank.lineCount > 4 }, 3000, "it wraps")
    verifyInkCovers(blank, ink)
  }

  function test_css_in_a_pages_blank_is_css() {
    onCard("fill", "html")
    type("display: flex")
    tryVerify(function() { var i = study.code.inked[0]; return i && i.text === "display: flex" && i.html.indexOf("class=\"kw\">display<") !== -1 }, 3000)
    verifyInkCovers(item("codeBlank:0"), item("codeInk:0"))
  }

  function test_giving_up_shows_a_block_indented_and_coloured() {
    onCard("compose")
    rewrite(study.card.id, indentedExercise("ruby", "def f(l)\n  {{c1::l.map do |x|\n    x * 2\n  end}}\nend", "f([1, 2])"))
    tryCompare(item("codeBrief"), "html", "Indented.", 15000)
    compare(item("codeBlank:0").text, "  ")
    tryVerify(function() { return item("codeBlank:0").activeFocus }, 3000)
    type("nil")
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryVerify(function() { return study.code.canGiveUp }, 5000)
    key(Qt.Key_G, Qt.ControlModifier)
    tryCompare(study, "phase", "revealed", 5000)
    compare(item("codeBlank:0").text, "  l.map do |x|\n    x * 2\n  end")
    compare(item("codeBlank:0").mapToItem(item("codeListing"), item("codeBlank:0").leftPadding, 0).x, item("codeListing").children[0].x,
            "in the code's own columns")
    tryVerify(function() { return study.code.inked[0].html.indexOf("<span class=\"kw\">do</span>") !== -1 }, 3000)
    verifyInkCovers(item("codeBlank:0"), item("codeInk:0"))
  }

  // The first line went out indented twice, which Python refuses.
  function test_an_indented_block_runs_as_it_looks_in_python() {
    onCard("compose")
    rewrite(study.card.id, indentedExercise("python", "def f(l):\n  {{c1::m = [x * 2 for x in l]\n  return m}}", "f([1, 2])"))
    tryCompare(item("codeBrief"), "html", "Indented.", 15000)
    tryVerify(function() { return item("codeBlank:0").activeFocus }, 3000)
    type("m = [x * 2 for x in l]")
    key(Qt.Key_Return)
    type("return m")
    compare(item("codeBlank:0").text, "  m = [x * 2 for x in l]\n  return m")
    pass()
  }

  function test_a_block_moved_out_runs_in_python_too() {
    onCard("compose")
    rewrite(study.card.id, indentedExercise("python", "def f(l):\n    {{c1::m = [x * 2 for x in l]\n    return m}}", "f([1, 2])"))
    tryCompare(item("codeBrief"), "html", "Indented.", 15000)
    tryVerify(function() { return item("codeBlank:0").activeFocus }, 3000)
    key(Qt.Key_Backspace)
    type("m = [x * 2 for x in l]")
    key(Qt.Key_Return)
    type("return m")
    compare(item("codeBlank:0").text, "  m = [x * 2 for x in l]\n  return m")
    pass()
  }

  // Enter checked nothing and made no newline: the attempt had forgotten the block.
  function test_a_block_card_updated_in_its_words_still_takes_newlines() {
    onCard("compose")
    var ex = JSON.parse(sql("SELECT exercise FROM Card WHERE id = '" + study.card.id + "'")[0][0])
    ex.brief = "Twice a number."
    rewrite(study.card.id, JSON.stringify(ex))
    tryCompare(item("codeBrief"), "html", "Twice a number.", 15000)
    tryVerify(function() { return item("codeBlank:0").activeFocus }, 3000)
    verify(study.code.blockFocused)
    type("a")
    key(Qt.Key_Return)
    type("b")
    compare(item("codeBlank:0").text, "  a\n  b")
  }
}
