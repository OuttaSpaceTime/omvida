import QtQuick
import Quickshell
import Quickshell.Io
import qs.core

// Screenshot driver, loaded only when OMVIDA_SHOT_DIR is set (bin/shot):
// puts the real app in one state, grabs PNGs and quits. Offscreen, against
// the sandbox's fixtures (bin/sandbox), so no window appears and no real data
// is touched. Omvision's ShotDriver.qml has the history of why.
Rectangle {
  id: driver

  // Handed over by App.qml (contentRoot.inject).
  property App app: null
  property var study: null
  property var studyView: null
  property var wiki: null
  property var searchPalette: null
  property var cardsScreen: null
  property var addMenu: null
  property Item target: null

  readonly property string outDir: Quickshell.env("OMVIDA_SHOT_DIR")
  readonly property string screen: Quickshell.env("OMVIDA_SHOT_SCREEN") || "home"
  readonly property string action: Quickshell.env("OMVIDA_SHOT_ACTION") || ""
  readonly property int settleMs: parseInt(Quickshell.env("OMVIDA_SHOT_SETTLE") || "2500")
  readonly property var frames: String(Quickshell.env("OMVIDA_SHOT_FRAMES") || "0")
                                  .split(",").map(function(s) { return parseInt(s) })
                                  .filter(function(n) { return n >= 0 })
  property int frameIndex: 0
  // The answer the study actions type (answer, accept); answer:<text> types its own.
  readonly property string sampleAnswer: "It stays fresh for sixty seconds"

  color: Theme.paper

  function nameFor(ms) {
    var base = driver.screen + (driver.action !== "" ? "-" + driver.action : "")
    return base.replace(/[^A-Za-z0-9_-]+/g, "_") + "-" + ms + "ms.png"
  }

  function applyScreen() {
    var s = driver.screen
    if (s.indexOf("wiki:") === 0) driver.app.nav.openPage(s.slice(5), "")
    else if (s.indexOf("folder:") === 0) driver.app.nav.openFolder(s.slice(7))
    else driver.app.nav.setScreen(s)
  }

  // Actions put the app in a state a click or key would. Study actions run a
  // session on the sandbox's deck.
  function runAction() {
    var a = driver.action, arg = ""
    var i = a.indexOf(":")
    if (i !== -1) { arg = a.slice(i + 1); a = a.slice(0, i) }
    var study = driver.study
    if (a === "search") driver.app.openSearch(arg || "csrf")
    else if (a === "ask") { driver.app.openSearch(arg || "What is an origin?"); driver.searchPalette.ask() }
    else if (a === "add") driver.app.openAdd(arg || "flashcard", "", "")
    else if (a === "addmenu") driver.addMenu.opened = true
    else if (a === "study") study.start()
    // An answer typed and revealed; with accept, then rated `arg` (default
    // Good) once Claude's verdict is in, to catch the rating's moment with -f.
    else if (a === "answer" || a === "accept") {
      let text = a === "answer" && arg || driver.sampleAnswer
      study.start()
      whenPhase.run("answering", function() {
        driver.studyView.answerField.text = text
        driver.study.reveal(false)
        if (a === "accept") whenPhase.run("revealed", function() { driver.study.submit(parseInt(arg || "3")) })
      })
    }
    // Ctrl+Q's slot: a finished split and a check still running, over a card.
    else if (a === "cardcheck") {
      study.start()
      whenPhase.run("answering", function() {
        var c = driver.study.card
        driver.app.cardCheck.reports = [
          { key: 1, card: c, state: "done", outcome: "split", text: "It asked what an ETag is and which header revalidates it, so each has its own card now.",
            asked: ["what an ETag is", "which header revalidates it"], extra: ["that RFC 7232 defines it"],
            cards: [{ front: "What is an ETag?", back: "A version tag." }, { front: "Which header revalidates an ETag?", back: "If-None-Match." }] },
          { key: 2, card: c, state: "running", outcome: "", text: "", asked: [], extra: [], cards: [] }
        ]
      })
    }
    // Rated Hard, on to the next card, and undone: the card back as it was
    // rated; with undokeys, the key list over it.
    else if (a === "undo" || a === "undokeys") {
      study.start()
      whenPhase.run("answering", function() {
        var first = driver.study.card.id
        driver.studyView.answerField.text = driver.sampleAnswer
        driver.study.reveal(false)
        whenPhase.run("revealed", function() {
          driver.study.submit(2)
          whenPhase.run("answering", function() {
            driver.study.undo()
            whenPhase.run("revealed", function() { if (a === "undokeys") driver.study.keysWanted() })
          })
        })
      })
    }
    // A code card, in a session of only those (seed_deck.py --code), as
    // code:<kind>:<what>. kind: predict, fill, compose or html (a page's). what: wrong, pass, error,
    // giveup, or hint (a wrong check, then a hint), or nothing to leave it untouched. Refused under -R.
    else if (a === "code") codeDeck.running = (Quickshell.env("OMVIDA_SANDBOX") || "") !== ""
    // A study card whose front holds a <pre> block (seed_deck.py --pre). Refused under -R.
    else if (a === "precode") preDeck.running = (Quickshell.env("OMVIDA_SANDBOX") || "") !== ""
    else if (a === "pagecards") driver.wiki.openPageCards()
    // On Cards: page the stage forward n cards (default 3) as → would, or
    // flip its card as Space would.
    else if (a === "cardsnext") { for (let n = parseInt(arg || "3"); n > 0; n--) driver.cardsScreen.page(1) }
    else if (a === "cardsflip") driver.cardsScreen.flipStage()
    // On Cards: pick tags (comma-separated) as a click on each would; or
    // open the tag panel, picking any tags given first. Filters only read.
    else if (a === "cardstags" || a === "cardspanel") {
      arg.split(",").filter(function(t) { return t !== "" }).forEach(function(t) { driver.cardsScreen.addTag(t) })
      if (a === "cardspanel") driver.cardsScreen.openTags()
    }
    // Del's dialog on Cards or on a study card, open; the shot never answers
    // it, so nothing is deleted.
    else if (a === "cardsdelete") driver.cardsScreen.askDelete()
    else if (a === "studydelete") { study.start(); whenPhase.run("answering", function() { driver.study.askDelete() }) }
    else if (a === "done") { rateAll.firstAgain = arg === "again"; study.start(); rateAll.start() }
    else if (a === "keys") { study.start(); whenPhase.run("answering", function() { driver.study.keysWanted() }) }
    else if (a === "graphlocal") driver.app.nav.openGraph(true)
    // On a wiki page: fold the side panel, open the graph rail, or both
    // (panels:side, panels:graph, panels:side,graph), as `[` and `]` would.
    else if (a === "panels") {
      let which = (arg || "side,graph").split(",")
      if (which.indexOf("side") !== -1) driver.wiki.sideOpen = false
      if (which.indexOf("graph") !== -1) driver.wiki.graphOpen = true
    }
    else if (a === "syncfail") { study.start(); whenPhase.run("answering", function() { driver.study.syncNote = "Anki sync failed: offline (fixture)" }) }
    else if (a === "leech") leechDeck.running = (Quickshell.env("OMVIDA_SANDBOX") || "") !== ""
    // The note dialog over a study card, with `arg` (or a sample) typed in;
    // the shot never saves it.
    else if (a === "note") {
      study.start()
      whenPhase.run("answering", function() {
        driver.studyView.answerField.text = "half an answer"
        driver.app.openNote(driver.study.card, arg || "Split it:\n- what **max-age** counts from\n- what happens after\n\nAnd why not `Expires`?")
      })
    }
    // Notes and a past session in the sandbox deck, as Study and Claude Code
    // would leave them: Home's past sessions, and on Cards (notes:cards) the
    // "noted" filter picked. Refused under -R.
    else if (a === "notes") notesDeck.running = (Quickshell.env("OMVIDA_SANDBOX") || "") !== ""
    // The wiki panel's "From study" list: the first three pages, as study
    // would leave them, and the first one open. Assigned, not set(): memory
    // only, as -R allows this action and the real list must not be overwritten.
    else if (a === "studypages") {
      let pages = driver.app.store.wikiIndex.pages.slice(0, 3).map(function(p) { return { path: p.path, title: p.title, lapsed: [] } })
      pages[1].lapsed = ["fixture"]
      driver.app.study.fromStudy.pages = pages
      driver.app.nav.openPage(pages[0].path, "")
    }
  }

  Process {
    id: notesDeck
    command: ["python3", Paths.root + "/tests/fixtures/seed_deck.py", Quickshell.env("FLASHCARD_DB") || "", "--notes"]
    onRunningChanged: if (!running) {
      driver.app.store.refreshDeck()
      if (driver.action === "notes:cards") driver.cardsScreen.setFilter("noted", true)
      if (driver.action === "notes:session") driver.app.nav.openSession("fixturesession")
    }
  }

  Process {
    id: preDeck
    command: ["python3", Paths.root + "/tests/fixtures/seed_deck.py", Quickshell.env("FLASHCARD_DB") || "", "--pre"]
    onRunningChanged: if (!running) driver.study.start()
  }

  Process {
    id: codeDeck
    command: ["python3", Paths.root + "/tests/fixtures/seed_deck.py", Quickshell.env("FLASHCARD_DB") || "", "--code"]
    onRunningChanged: if (!running) {
      driver.study.start()
      whenPhase.run("answering", driver.codeCardUp)
    }
  }

  // Passes over the cards before the kind asked for, then does what was asked.
  function codeCardUp() {
    var parts = driver.action.split(":")
    var study = driver.study
    if (study.card.exercise.kind === parts[1] || study.card.exercise.lang === parts[1]) { driver.codeAct(parts[2] || ""); return }
    study.skip()
    whenPhase.run("answering", driver.codeCardUp)
  }

  // Answers per kind: what each `what` types there, as a test would.
  readonly property var codeAnswersFor: ({
    predict: { wrong: "[2, 4]", pass: "[1, 2]", error: "[1," },
    fill: { wrong: "select", pass: "map", error: "nope" },
    compose: { wrong: "  n * 3\n", pass: "  n * 2\n", error: "  n *\n" },
    html: { wrong: "justify-content: center", pass: "gap: 200px", error: "}</style><script>nope()</script><style>" }
  })

  function codeAct(what) {
    var study = driver.study
    if (what === "") return
    if (what === "giveup") {
      study.code.checks = Config.codeGiveUpAfter
      study.code.giveUp()
      return
    }
    hintAfterCheck.enabled = what === "hint"
    study.code.answers = [driver.codeAnswersFor[driver.action.split(":")[1]][what === "hint" ? "wrong" : what]]
    study.code.answersSet()
    study.code.check()
  }

  // code:<kind>:hint asks for one once the wrong check has answered.
  Connections {
    id: hintAfterCheck
    enabled: false
    target: driver.study ? driver.study.code : null
    ignoreUnknownSignals: true
    function onChecked() {
      hintAfterCheck.enabled = false
      driver.study.code.hint()
    }
  }

  // Rating every card Good until the queue is empty: the summary. With
  // `firstAgain` (done:again), each card's first showing is rated Again, so
  // the summary has lapses (the review cards') and a new card's Again that
  // is not one.
  Timer {
    id: rateAll
    property bool firstAgain: false
    property var seen: ({})
    interval: 100
    repeat: true
    onTriggered: {
      var study = driver.study
      if (study.phase === "done") { stop(); return }
      if (study.phase !== "answering") return
      var again = firstAgain && !seen[study.card.id]
      seen[study.card.id] = true
      study.submit(again ? 1 : 3)
    }
  }

  // A leech, as tests/app/tst_leech.qml makes one: the CSRF card at six
  // lapses and the only one due, rated, so the next card is blocked. Only
  // ever on the sandbox's deck (bin/sandbox sets OMVIDA_SANDBOX; bin/shot -R
  // refuses this action).
  Process {
    id: leechDeck
    command: ["python3", "-c",
      "import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); "
      + "c.execute(\"UPDATE Card SET lapses = 6 WHERE id = 'fixturecard0003'\"); "
      + "c.execute(\"UPDATE Card SET due = '2099-01-01T00:00:00.000+00:00' WHERE id != 'fixturecard0003'\"); c.commit()",
      Quickshell.env("FLASHCARD_DB") || ""]
    // Not onExited: its QProcess::ExitStatus parameter is a type qmllint
    // cannot see (the baselined warnings elsewhere).
    onRunningChanged: if (!running) { driver.study.start(); whenPhase.run("answering", function() { driver.study.submit(3) }) }
  }

  // Once the session reaches `phase`, `then` runs: with a card up
  // ("answering"), typing and revealing an answer, a failed sync's note (the
  // fixtures have no sync script, so a real failure cannot happen here) or
  // the rating that blocks on a leech; with the back up ("revealed"), a
  // rating. `then` may wait for the next phase in turn: the timer has
  // stopped before it runs.
  Timer {
    id: whenPhase
    property string phase: ""
    property var then: null
    function run(p, fn) { phase = p; then = fn; start() }
    interval: 50
    repeat: true
    onTriggered: {
      if (driver.study.phase !== phase) return
      stop()
      then()
    }
  }

  Timer {
    id: settle
    interval: driver.settleMs
    running: driver.app !== null
    onTriggered: {
      driver.applyScreen()
      actionTimer.start()
    }
  }
  Timer {
    id: actionTimer
    interval: 400
    onTriggered: { if (driver.action !== "") driver.runAction(); grabTimer.start() }
  }
  Timer {
    id: grabTimer
    interval: driver.frames[driver.frameIndex] || (driver.action === "" ? 300 : 1500)
    onTriggered: driver.grab()
  }

  function grab() {
    var ms = driver.frames[driver.frameIndex] || 0
    var path = driver.outDir + "/" + driver.nameFor(ms)
    driver.target.grabToImage(function(result) {
      result.saveToFile(path)
      console.info("[omvida-shot] " + path)
      driver.frameIndex++
      if (driver.frameIndex < driver.frames.length) {
        grabTimer.interval = Math.max(1, driver.frames[driver.frameIndex] - ms)
        grabTimer.start()
      } else Qt.quit()
    })
  }
}
