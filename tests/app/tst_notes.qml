import QtQuick

// Card notes: Ctrl+N notes the card in Study and the session goes on; the
// note is kept in the deck (agentic-spaced-repetition's CardNote) and shows on Cards
// (the "noted" filter, "fix it", the stage) and on Home (past sessions,
// "fix all"), which hand the noted cards to one Claude Code session. Also
// that a session's pages are in the wiki's side panel once one is open
// (tst_studypages has the list's rules), and that panel's drag edge. A file of its own: it writes notes and
// sessions to the deck.
OmvidaTest {
  name: "notes"

  function notes() { return sql("SELECT cardId, body FROM CardNote ORDER BY createdAt") }

  function init() {
    if (app.noteOpen) item("noteDialog").close()
    if (study.phase !== "idle" && study.phase !== "done") study.endNow()
    sqlWrite("DELETE FROM CardNote")
    sqlWrite("UPDATE Card SET due = '2020-01-01T00:00:00.000+00:00' WHERE suspended = 0")
    app.store.refreshDeck()
    tryCompare(app.store, "noteCount", 0, 5000)
  }

  // Ctrl+N over a typed answer: the dialog takes the keyboard, Esc in it
  // does not end the session, and saving goes back to the answer as it was.
  function test_ctrl_n_notes_the_card_and_the_session_goes_on() {
    startSession()
    var cardId = study.card.id
    type("half an answer")
    key(Qt.Key_N, Qt.ControlModifier)
    tryVerify(function() { return app.noteOpen }, 3000, "the note dialog opens")
    verify(!app.addMenuOpen, "not the window's Add")
    var editor = item("noteEditor")
    tryVerify(function() { return editor.activeFocus }, 3000)
    // The window's keys stay quiet over a dialog.
    key(Qt.Key_N, Qt.ControlModifier)
    key(Qt.Key_1, Qt.ControlModifier)
    verify(!app.addMenuOpen && app.nav.currentScreen === "study", "no Add, no screen change")
    key(Qt.Key_Escape)
    tryVerify(function() { return !app.noteOpen }, 2000)
    compare(study.phase, "answering", "Esc closed the dialog, not the session")
    compare(notes().length, 0, "nothing saved")

    key(Qt.Key_N, Qt.ControlModifier)
    tryVerify(function() { return app.noteOpen }, 3000)
    tryVerify(function() { return editor.activeFocus }, 3000)
    type("Split it:\n- one\n")
    compare(editor.text, "Split it:\n- one\n- ", "Enter carries the list on")
    type("two")
    key(Qt.Key_Return, Qt.ControlModifier)
    tryVerify(function() { return !app.noteOpen }, 5000, "Ctrl+Enter saves and closes")
    tryVerify(function() { return notes().length === 1 }, 5000)
    compare(notes()[0], [cardId, "Split it:\n- one\n- two"])
    compare(study.card.id, cardId, "the same card is still up")
    tryVerify(function() { return item("answerField").activeFocus }, 3000, "the keyboard is back in the answer")
    compare(item("answerField").text, "half an answer", "with what was typed")
    tryVerify(function() { return studyView.statusSegments.some(function(s) { return s.text === "noted" }) }, 5000, "the status line says noted")

    // Noting it again opens the note; deleting it there deletes it.
    key(Qt.Key_N, Qt.ControlModifier)
    tryVerify(function() { return app.noteOpen }, 3000)
    compare(editor.text, "Split it:\n- one\n- two")
    click("noteDelete")
    tryVerify(function() { return notes().length === 0 }, 5000)
  }

  // The summary counts the noted cards and fixes them; its related pages
  // stay in the wiki's side panel once one is open.
  function test_z_the_summary_offers_the_fix_and_keeps_its_pages_in_the_wiki() {
    app.study.fromStudy.clear()
    startSession()
    var loadReads = app.store.loadCheckReads
    var noted = study.card.id
    key(Qt.Key_N, Qt.ControlModifier)
    tryVerify(function() { return app.noteOpen }, 3000)
    tryVerify(function() { return item("noteEditor").activeFocus }, 3000)
    type("Why 60?")
    key(Qt.Key_Return, Qt.ControlModifier)
    tryVerify(function() { return !app.noteOpen }, 5000)
    for (let i = 0; i < 12 && study.phase !== "done"; i++) {
      tryVerify(function() { return study.phase === "answering" || study.phase === "done" }, 8000)
      if (study.phase === "done") break
      if (i === 1) {
        // A note deleted again is no longer one of the session's.
        key(Qt.Key_N, Qt.ControlModifier)
        tryVerify(function() { return app.noteOpen && item("noteEditor").activeFocus }, 3000)
        type("never mind")
        key(Qt.Key_Return, Qt.ControlModifier)
        tryVerify(function() { return !app.noteOpen && app.store.noteCount === 2 }, 5000)
        key(Qt.Key_N, Qt.ControlModifier)
        tryVerify(function() { return app.noteOpen && item("noteDelete").visible }, 3000)
        click("noteDelete")
        tryVerify(function() { return !app.noteOpen && app.store.noteCount === 1 }, 5000)
        tryVerify(function() { return item("answerField").activeFocus }, 3000)
      }
      rate(3)
      tryVerify(function() { return study.phase !== "submitting" && study.phase !== "loading" }, 8000)
    }
    tryCompare(study, "phase", "done", 8000)
    tryVerify(function() { return study.noted.length === 1 }, 5000, "the deck server's count: " + JSON.stringify(study.noted))
    compare(item("summaryNoted").text, "Noted 1 card")
    // The load check is read again as the session ends; its advice shows
    // here only when it says to change the limit, verbatim.
    tryVerify(function() { return app.store.loadCheckReads > loadReads }, 5000, "read again at the session's end")
    tryVerify(function() { return app.store.loadCheck !== null && !app.store.loadCheckRunning }, 30000)
    var real = app.store.loadCheck
    compare(findNamed(target, "summaryLoad") !== null, real.advice.verdict !== "hold")
    var raise = "Room to learn more: set New cards/day in Anki from 5 to 6."
    app.store.loadCheck = Object.assign({}, real, { advice: { verdict: "raise", headline: raise, reasons: [], suggestNewPerDay: 6 } })
    compare(item("summaryLoad").text, raise)
    app.store.loadCheck = Object.assign({}, real, { advice: { verdict: "hold", headline: "Hold.", reasons: [], suggestNewPerDay: null } })
    verify(findNamed(target, "summaryLoad") === null, "hold says nothing here")
    app.store.loadCheck = real
    var before = kittyCalls().length
    click("summaryFixNotes")
    tryVerify(function() { return kittyCalls().length === before + 1 }, 3000)
    compare(kittyCalls()[before].slice(-1)[0], "/study-fix-notes " + noted)

    tryVerify(function() { return study.related.length > 0 }, 5000)
    var pages = study.related.map(function(p) { return p.path })
    tryVerify(function() { return pages.every(function(p) { return app.study.fromStudy.pages.some(function(e) { return e.path === p }) }) }, 5000)
    compare(app.study.fromStudy.pages.length, pages.length)
    click("related:" + pages[0])
    tryCompare(app.nav, "currentScreen", "wiki")
    // Every page from the session is listed, the open one marked; a click
    // goes from one to the next.
    pages.forEach(function(p) { item("studyPage:" + p) })
    if (pages.length > 1) {
      click("studyPage:" + pages[1])
      tryCompare(app.nav, "wikiPath", pages[1])
      item("studyPage:" + pages[0])
    }
    click("studyPageDrop:" + pages[0])
    tryVerify(function() { return app.study.fromStudy.pages.length === pages.length - 1 }, 2000)
    if (pages.length > 1) {
      click("studyPagesClear")
      tryCompare(app.study.fromStudy.pages, "length", 0)
    }
    tryVerify(function() { return findNamed(target, "studyPages") === null }, 2000, "the section goes when empty")
  }

  // Cards: the "noted" filter, the stage's note, N to note, and "fix it",
  // which sends only the noted cards the filters leave.
  function test_cards_filter_the_noted_and_fix_them() {
    app.store.saveNote("fixturecard0002", "**Reword** the front", null)
    app.store.saveNote("fixturecard0004", "What is a scheme?", null)
    tryCompare(app.store, "noteCount", 2, 5000)
    app.nav.setScreen("cards")
    var cards = cardsScreen
    click("notedChip")
    tryVerify(function() { return cards.filtered.length === 2 }, 3000)
    item("selected:noted:yes")
    tryVerify(function() { return item("stageNote").text.length > 0 }, 3000)
    compare(item("stageNote").text, "note: " + (cards.filtered[0].id === "fixturecard0002" ? "Reword the front" : "What is a scheme?"))

    var before = kittyCalls().length
    click("fixNoted")
    tryVerify(function() { return kittyCalls().length === before + 1 }, 3000)
    var prompt = kittyCalls()[before].slice(-1)[0]
    verify(prompt.indexOf("/study-fix-notes ") === 0, prompt)
    verify(prompt.indexOf("fixturecard0002") !== -1 && prompt.indexOf("fixturecard0004") !== -1, "both noted cards")
    verify(prompt.indexOf("fixturecard0001") === -1, "and no other")

    // N on the stage opens the card's note.
    cards.takeFocus()
    key(Qt.Key_N)
    tryVerify(function() { return app.noteOpen }, 3000)
    item("noteDialog").close()

    // A resolved note (Claude Code's resolve_card_note) leaves the filter.
    sqlWrite("DELETE FROM CardNote WHERE cardId = 'fixturecard0004'")
    app.store.checkDeck()
    tryVerify(function() { return cards.filtered.length === 1 }, 5000)
    click("selected:noted:yes")
    tryVerify(function() { return !cards.filters.noted }, 2000)
  }

  // Home: the past sessions as rows of figures, each opening its summary,
  // and "fix all" with every note.
  function test_home_lists_past_sessions_and_fixes_all() {
    compare(run(["python3", repo + "/tests/fixtures/seed_deck.py", deckDb, "--notes"]).code, 0, "seeded")
    app.store.refreshDeck()
    app.nav.setScreen("home")
    var i = -1
    tryVerify(function() { i = app.store.sessions.findIndex(function(s) { return s.id === "fixturesession" }); return i !== -1 }, 5000)
    var row = item("session:" + i)
    compare(row.badge, "2 lapses")
    compare(row.note, "4 reviews · 1 new · 14 min · accuracy 50% · 1 noted")
    compare(item("homeFixAll").label, "fix all · 2 notes")
    var before = kittyCalls().length
    click("homeFixAll")
    tryVerify(function() { return kittyCalls().length === before + 1 }, 3000)
    compare(kittyCalls()[before].slice(-1)[0], "/study-fix-notes", "every open note")

    // A row opens the session's page: the summary a session ends on, then
    // every card with its ratings, from the deck's reviews.
    click("session:" + i)
    tryCompare(app.nav, "currentScreen", "session", 3000)
    var page = item("sessionScreen")
    compare(item("summaryLine").text, "3 cards (1 new, +1 repeats) in 14 min")
    compare(item("summaryNoted").text, "Noted 1 card")
    // The lapsed rows are the deck server's list, as many as Home's badge.
    var past = findNamed(page, "summary")
    compare(past.summaryData.lapses, app.store.sessions[i].lapses.map(function(l) { return l.front.replace(/<[^>]*>/g, "") }))
    compare(past.summaryData.lapses.length, 2)
    verify(findNamed(page, "lapse:1") !== null && findNamed(page, "lapse:2") === null, "a row each")
    compare(findNamed(page, "studyAgainButton"), null, "no way on from a past session")
    compare(page.cards.map(function(c) { return c.id + ":" + c.ratings.join(",") }),
            ["fixturecard0003:1,3", "fixturecard0002:1", "fixturecard0001:3"])
    // A click shows a card's back in its place.
    var tile = item("sessionCard:fixturecard0003")
    compare(tile.ratings, [1, 3], "the tile carries its ratings")
    var front = tile.faceText
    click("sessionCard:fixturecard0003")
    verify(tile.faceText !== front && tile.faceText.indexOf("cookies") !== -1, "the back in the front's place")
    // A related page goes to the wiki, and back returns to the session.
    tryVerify(function() { return page.related.length > 0 }, 5000, "related pages")
    click("related:" + page.related[0].path)
    tryCompare(app.nav, "currentScreen", "wiki", 3000)
    app.nav.goBack()
    tryCompare(app.nav, "currentScreen", "session", 3000)
    compare(app.nav.sessionId, "fixturesession")
  }

  // The wiki's left panel drags wider by its right edge, and no further
  // than leaves the page its column.
  function test_the_side_panel_is_resizable() {
    app.nav.openPage("web/http-caching", "")
    tryVerify(function() { return wiki.loadedPath === "web/http-caching" }, 8000)
    wiki.sideOpen = true
    var handle = item("sidePanelHandle")
    var panel = handle.parent
    var before = panel.width
    mouseDrag(handle, handle.width / 2, handle.height / 2, 80, 0)
    tryVerify(function() { return panel.width > before }, 2000, "wider: " + panel.width + " from " + before)
    mouseDrag(handle, handle.width / 2, handle.height / 2, 4000, 0)
    tryCompare(panel, "width", wiki.sidePanelMax, 2000, "stops where the page would lose its column")
    var page = item("wikiFlick").width
    compare(Math.round(page), Math.round(wiki.width - panel.width - wiki.rightWidth), "the page takes the rest")
  }
}
