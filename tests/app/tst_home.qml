import QtQuick

// Home and the other reading screens: the Glance panel's actions, and what each screen hands the window's status line (its hints run
// what their keys run).
OmvidaTest {
  name: "home"

  function init() {
    if (searchPalette.opened) searchPalette.close()
    app.nav.setScreen("home")
  }

  function test_the_glance_shows_the_due_figure_and_verdict() {
    var o = app.store.overview
    compare(item("dueFigure").text, String(o.pressure.flashcardsDue))
    compare(item("pressureVerdict").text, o.pressure.verdict, "verbatim")
    compare(item("calibrationVerdict").text.indexOf(o.calibration.verdict), 0, "verbatim")
  }

  // The deck server groups the bars; Home draws them as they come, today
  // holding what was studied and what is still due.
  function test_the_load_chart_draws_the_decks_bars() {
    var bars = app.store.overview.load
    compare(bars.length, 17)
    compare(bars.slice(0, 3).map(function(b) { return b.label }), ["8d", "4d", "2d"])
    verify(bars[8].today)
    verify(item("loadChart").visible)
    compare(item("loadCount:8").text, String(bars[8].reviews + bars[8].due))
    verify(item("loadBar:16") !== null)
  }

  // The Workload panel: three bars on one scale (now, heading, goal) and the
  // deck server's advice, its figures and sentences shown as they come
  // (core/load in agentic-spaced-repetition).
  function test_the_workload_panel_shows_the_load_check_verbatim() {
    tryVerify(function() { return app.store.loadCheck !== null }, 30000, "the day's load check")
    var c = app.store.loadCheck
    var panel = item("loadCheckPanel")
    compare(item("loadCheckValue:now").text, panel.whole(c.measured.reviewsPerDay))
    compare(item("loadCheckValue:heading").text, panel.whole(c.current.settlesAt))
    compare(item("loadCheckValue:goal").text, "30")
    // Whole numbers, one decimal under 1 (the fixture's 0.2 would read 0).
    compare(panel.whole(0.24), "0.2")
    compare(panel.whole(16.3), "16")
    compare(panel.whole(0), "0")
    verify(item("loadCheckNote:now").text.indexOf("studied on " + c.measured.plannedDaysStudied + " of " + c.measured.plannedDays + " study days") !== -1, item("loadCheckNote:now").text)
    verify(item("loadCheckNote:heading").text.indexOf("with " + c.current.newPerDay + " new cards a day") !== -1, item("loadCheckNote:heading").text)
    // One scale: the longest of the three is the widest bar.
    var bars = ["now", "heading", "goal"].map(function(k) { return item("loadCheckBar:" + k).width })
    var values = [c.measured.reviewsPerDay, c.current.settlesAt, 30]
    compare(bars.indexOf(Math.max.apply(null, bars)), values.indexOf(Math.max.apply(null, values)))
    compare(item("loadCheckAdvice").text, c.advice.headline, "verbatim")
    for (let i = 0; i < c.advice.reasons.length; i++) compare(item("loadCheckReason:" + i).text, c.advice.reasons[i])
  }

  // Read once a day: a poll the same day asks nothing, one on another day
  // asks again. The store counts its reads (loadCheckReads).
  function test_the_load_check_is_read_once_a_day() {
    tryVerify(function() { return app.store.loadCheck !== null && !app.store.loadCheckRunning }, 30000)
    compare(app.store.loadCheckDay, app.store.today())
    var reads = app.store.loadCheckReads
    app.store.checkDeck(true)
    // checkDeck decides once its stamp answers, in milliseconds; the server
    // answers requests concurrently, so no later call marks that moment.
    wait(1500)
    compare(app.store.loadCheckReads, reads, "the same day: not read again")
    // The day moved on (as at midnight): the next poll reads again.
    app.store.loadCheckDay = ""
    app.store.checkDeck()
    tryVerify(function() { return app.store.loadCheckReads === reads + 1 }, 5000)
    tryVerify(function() { return !app.store.loadCheckRunning }, 30000)
  }

  // A read that failed is said, not left as "forecasting…".
  function test_the_workload_panel_says_a_failed_read() {
    tryVerify(function() { return app.store.loadCheck !== null && !app.store.loadCheckRunning }, 30000)
    var real = app.store.loadCheck
    app.store.loadCheck = null
    app.store.loadCheckError = "unknown method: loadCheck"
    compare(item("loadCheckStatus").text, "Not available: unknown method: loadCheck")
    app.store.loadCheckError = ""
    compare(item("loadCheckStatus").text, "forecasting…")
    app.store.loadCheck = real
  }

  // The deck and the wiki moved from a bordered "Browse the deck" button to
  // square icons beside Study now.
  function test_square_icons_open_the_deck_and_the_wiki() {
    click("homeCardsButton")
    tryCompare(app.nav, "currentScreen", "cards")
    app.nav.setScreen("home")
    click("homeWikiButton")
    tryCompare(app.nav, "currentScreen", "wiki")
  }

  // The line shows a screen's own hints, then the ones every reading screen
  // shares (StatusLine.qml).
  function test_home_hands_the_status_line_its_counts_and_keys() {
    var home = item("homeScreen"), line = item("statusLine")
    compare(item("statusMode").text, "HOME")
    verify(home.statusSegments[0].text.indexOf("4 pages") === 0, home.statusSegments[0].text)
    var keys = line.hints.map(function(h) { return h.keys })
    compare(keys.slice(0, 3), ["ctrl+2", "ctrl+K", "ctrl+N"])
    // The search hint is Ctrl+K: it opens the palette.
    line.hints.filter(function(h) { return h.keys === "ctrl+K" })[0].run()
    tryVerify(function() { return searchPalette.opened })
  }

  // The Add menu holds the keyboard while open, so Esc closes it on any
  // screen, and the keyboard goes back to the screen.
  function test_escape_closes_the_add_menu_anywhere() {
    app.toggleAdd()
    verify(app.addMenuOpen)
    key(Qt.Key_Escape)
    tryVerify(function() { return !app.addMenuOpen }, 2000)
    compare(app.nav.currentScreen, "home")
  }

  // Ctrl+K and Ctrl+N no longer print in the top bar; the keys still work.
  function test_keys_left_the_top_bar_but_still_work() {
    key(Qt.Key_K, Qt.ControlModifier)
    tryVerify(function() { return searchPalette.opened })
    key(Qt.Key_Escape)
    tryVerify(function() { return !searchPalette.opened })
  }

  function test_wiki_and_graph_hand_their_own_status() {
    app.nav.openPage("web/http-caching", "")
    tryVerify(function() { return wiki.loadedPath === "web/http-caching" }, 8000)
    compare(item("statusMode").text, "WIKI")
    compare(wiki.statusSegments[0].text, "web/http-caching")
    var back = item("statusLine").hints.filter(function(h) { return h.keys === "alt+←" })
    compare(back.length, 1, "history behind the page, so a back hint")
    back[0].run()
    tryCompare(app.nav, "currentScreen", "home")

    app.nav.setScreen("graph")
    var graph = item("graphScreen")
    compare(item("statusMode").text, "GRAPH")
    verify(graph.statusSegments[0].text.indexOf("page") !== -1, graph.statusSegments[0].text)
  }
}
