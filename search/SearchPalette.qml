pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import Quickshell

import "../core/Format.js" as Format
import "../core/Launch.js" as Launch
import qs.app
import qs.content
import qs.core
import qs.ui

// Search, and asking. One box (Ctrl+K or /):
//   - pages whose title, alias or path match, as you type (no backend)
//   - the wiki's text through qmd's keyword search (~0.2s, AGENTS.md Search)
//   - the deck's cards through agentic-spaced-repetition's search
//   - "Ask Claude": the question goes to `claude -p` in the study repo under
//     the Query Protocol (answer from memory first, then the wiki, the cards
//     and a web check, then the log entry), streamed in here (AskSession.qml).
//     "Continue in Claude" resumes that session in kitty.
// ↑/↓ choose, Enter opens, Ctrl+Enter asks, Esc closes.
//
// Those keys are named once, in a line of hints along the palette's foot, the
// way the window's status line names the screens' keys; each hint is
// clickable and runs what its key does.
Item {
  id: root

  required property App app

  property bool opened: false
  property string query: ""
  property var pageHits: []
  property var textHits: []
  property var cardHits: []
  property int selected: 0
  property int searchSeq: 0
  property bool deep: false
  property string searchError: ""

  // Asking: the palette shows askRun's question and answer.
  property bool asking: false
  property AskSession askRun: AskSession { store: root.app.store }

  visible: opened
  z: 40

  readonly property var rows: {
    var out = []
    pageHits.forEach(function(p) { out.push({ kind: "page", path: p.path, title: p.title, note: p.folder }) })
    textHits.forEach(function(t) {
      if (pageHits.some(function(p) { return p.path === t.path })) return
      out.push({ kind: "text", path: t.path, title: t.title, note: t.snippet })
    })
    cardHits.forEach(function(c) { out.push({ kind: "card", card: c, title: Format.stripHtml(c.front), note: c.deck }) })
    if (query.trim() !== "") out.push({ kind: "ask", title: "Ask Claude: " + query.trim(), note: "" })
    return out
  }

  function open(text) {
    root.opened = true
    root.asking = false
    field.text = text
    root.query = text
    root.selected = 0
    root.search()
    field.forceActiveFocus()
    field.selectAll()
  }

  function backToSearch() {
    root.asking = false
    field.forceActiveFocus()
  }

  // The foot line's hints, for what the palette is doing now. A hint with no
  // run() is only a reminder (↑↓ has nothing to click).
  readonly property var hints: root.asking
    ? (root.askRun.done ? [{ keys: "⌫", label: "back to search", run: root.backToSearch }] : [])
        .concat([{ keys: "esc", label: "close", run: root.close }])
    : [{ keys: "↑↓", label: "choose" },
       { keys: "enter", label: "open", run: function() { root.activate(root.selected) } },
       { keys: "ctrl+enter", label: "ask Claude", run: root.ask },
       { keys: "esc", label: "close", run: root.close }]

  // The window hands the keyboard back to the screen on `closed`.
  signal closed()
  function close() {
    root.opened = false
    root.askRun.stop()
    root.closed()
  }

  // Every word must appear in the title, an alias or the path; titles that
  // start with the query rank first.
  function matchPages(q) {
    if (!root.app.store.wikiIndex) return []
    var words = q.toLowerCase().split(/\s+/).filter(function(w) { return w !== "" })
    if (words.length === 0) return []
    var scored = []
    root.app.store.wikiIndex.pages.forEach(function(p) {
      var title = p.title.toLowerCase(), hay = (title + " " + p.aliases.join(" ") + " " + p.path).toLowerCase()
      if (!words.every(function(w) { return hay.indexOf(w) !== -1 })) return
      var s = title.indexOf(q.toLowerCase()) === 0 ? 0 : (title.indexOf(words[0]) !== -1 ? 1 : 2)
      scored.push({ s: s, p: p })
    })
    scored.sort(function(a, b) { return a.s - b.s || (a.p.title < b.p.title ? -1 : 1) })
    return scored.slice(0, 6).map(function(x) { return x.p })
  }

  function search() {
    var q = root.query.trim()
    root.pageHits = root.matchPages(q)
    root.selected = 0
    debounce.restart()
  }

  function runBackendSearch() {
    var q = root.query.trim()
    var seq = ++root.searchSeq
    root.searchError = ""
    if (q === "") { root.textHits = []; root.cardHits = []; return }
    root.app.store.wiki.call("search", { query: q, mode: root.deep ? "deep" : "fast", limit: 6 }, function(err, res) {
      if (seq !== root.searchSeq) return
      if (err) { root.searchError = err; return }
      root.textHits = res.results
      if (res.error) root.searchError = res.error
    })
    root.app.store.deck.call("searchCards", { query: q, limit: 5 }, function(err, cards) {
      if (seq !== root.searchSeq || err) return
      root.cardHits = cards
    })
  }

  Timer { id: debounce; interval: Config.searchDebounce; onTriggered: root.runBackendSearch() }

  function activate(i) {
    var r = root.rows[i]
    if (!r) return
    if (r.kind === "page" || r.kind === "text") root.app.nav.openPage(r.path, "")
    else if (r.kind === "ask") root.ask()
    else if (r.kind === "card") root.revealToggled(i)
  }
  // A card row shows its back on its own activation: the row toggles itself on
  // this signal. Reaching into resultsRep.itemAt(i) instead read `revealed`
  // through a plain Item, which qmllint can't check.
  signal revealToggled(int index)

  // ---- ask -------------------------------------------------------------------------
  function ask() {
    var q = root.query.trim()
    if (q === "") return
    root.asking = true
    root.askRun.start(q)
    keyHolder.forceActiveFocus()
  }

  // ---- layout ------------------------------------------------------------------------
  // Clear, as a dialog's surround (Modal.qml): nothing dims the window, and
  // a click beside the palette closes it.
  MouseArea { anchors.fill: parent; onClicked: root.close() }

  Rectangle {
    id: panel
    anchors.horizontalCenter: parent.horizontalCenter
    y: Theme.space3xl
    width: Math.min(Theme.paletteWidth, root.width - Theme.spaceXl * 2)
    // Searching, it is as tall as its results; asking, as tall as it may be,
    // since the answer grows while it streams.
    height: Math.min(root.height - Theme.space3xl * 2,
                     root.asking ? Theme.paletteMaxHeight + Theme.space3xl * 2
                                 : Math.min(Theme.paletteMaxHeight, field.height + modeRow.height + results.implicitHeight + Theme.space2xl + Theme.spaceSm)
                                   + foot.height)
    color: Theme.paper
    // A 1px line, as the Glance overlay's frame and a dialog's: a heavier
    // edge only added weight.
    border.color: Theme.border
    border.width: Theme.borderWidth
    MouseArea { anchors.fill: parent }

    // ---- searching ----
    Item {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.bottom: foot.top
      visible: !root.asking

      TextField {
        id: field
        objectName: "searchField"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Theme.spaceMd
        placeholderText: "Search pages, the wiki's text and the cards, or ask a question"
        font.family: Theme.fontFamily
        font.pixelSize: Theme.subtitleSize
        color: Theme.ink
        placeholderTextColor: Theme.faint
        background: Rectangle { color: "transparent" }
        // Deep search is asked for per query (the chip), never left running per keystroke.
        onTextChanged: { root.query = text; root.deep = false; root.search() }
        Keys.onPressed: function(event) {
          if (event.key === Qt.Key_Escape) { root.close(); event.accepted = true }
          else if (event.key === Qt.Key_Down) { root.selected = Math.min(root.rows.length - 1, root.selected + 1); event.accepted = true }
          else if (event.key === Qt.Key_Up) { root.selected = Math.max(0, root.selected - 1); event.accepted = true }
          else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && (event.modifiers & Qt.ControlModifier)) { root.ask(); event.accepted = true }
          else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { root.activate(root.selected); event.accepted = true }
        }
      }
      Rectangle { id: rule; anchors.top: field.bottom; anchors.topMargin: Theme.spaceXs; width: parent.width; height: Theme.hairlineWidth; color: Theme.hairline }

      Row {
        id: modeRow
        anchors.top: rule.bottom
        anchors.topMargin: Theme.spaceMd
        anchors.left: parent.left
        anchors.leftMargin: Theme.spaceMd
        spacing: Theme.spaceXs
        Chip { label: "Keyword"; selected: !root.deep; onActivated: { root.deep = false; root.runBackendSearch() } }
        Chip { objectName: "deepSearch"; label: "Deep (~6s)"; selected: root.deep; onActivated: { root.deep = true; root.runBackendSearch() } }
        UiText {
          visible: root.searchError !== ""
          text: root.searchError
          font.pixelSize: Theme.captionSize; color: Theme.redText
          anchors.verticalCenter: parent.verticalCenter
        }
      }

      GlideFlickable {
        anchors.top: modeRow.bottom
        anchors.topMargin: Theme.spaceSm
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Theme.spaceSm
        contentHeight: results.implicitHeight
        ScrollBar.vertical: ScrollBar {}

        Column {
          id: results
          width: parent.width
          Repeater {
            id: resultsRep
            model: root.rows
            delegate: Rectangle {
              id: rowItem
              required property var modelData
              required property int index
              property bool revealed: false
              Connections {
                target: root
                function onRevealToggled(index) { if (index === rowItem.index) rowItem.revealed = !rowItem.revealed }
              }
              objectName: "result:" + rowItem.modelData.kind + ":" + rowItem.index
              width: results.width
              height: rc.implicitHeight + Theme.spaceSm * 2
              color: rowItem.index === root.selected ? Theme.accentFill : (ra.containsMouse ? Theme.hoverFill : "transparent")
              Row {
                id: rc
                x: Theme.spaceMd
                y: Theme.spaceSm
                width: parent.width - Theme.spaceMd * 2
                spacing: Theme.spaceMd
                Glyph {
                  icon: rowItem.modelData.kind === "page" ? "page" : rowItem.modelData.kind === "text" ? "search" : rowItem.modelData.kind === "card" ? "cards" : "ask"
                  color: rowItem.modelData.kind === "ask" ? Theme.accentColor : Theme.faint
                  font.pixelSize: Theme.bodySize
                }
                Column {
                  width: parent.width - Theme.bodySize - Theme.spaceMd
                  spacing: Theme.spaceXxs
                  UiText {
                    width: parent.width
                    text: rowItem.modelData.title
                    elide: Text.ElideRight
                    color: rowItem.modelData.kind === "ask" ? Theme.accentColor : Theme.ink
                  }
                  UiText {
                    visible: rowItem.modelData.note !== ""
                    width: parent.width
                    text: rowItem.modelData.note
                    elide: Text.ElideRight
                    maximumLineCount: 2
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.captionSize
                    color: Theme.faint
                  }
                  CardFace {
                    visible: rowItem.modelData.kind === "card" && rowItem.revealed
                    width: parent.width
                    html: rowItem.modelData.kind === "card" ? rowItem.modelData.card.back : ""
                    tags: rowItem.modelData.kind === "card" ? rowItem.modelData.card.tags : []
                    size: Theme.bodySmallSize
                    color: Theme.secondaryInk
                  }
                }
              }
              MouseArea {
                id: ra
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { root.selected = rowItem.index; root.activate(rowItem.index) }
              }
            }
          }
          UiText {
            visible: root.rows.length === 0 && root.query.trim() !== ""
            x: Theme.spaceMd
            topPadding: Theme.spaceMd
            text: "Nothing found."
            font.pixelSize: Theme.bodySmallSize
            color: Theme.faint
          }
        }
      }
    }

    // ---- asking ----
    Item {
      id: askView
      objectName: "askView"
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.bottom: foot.top
      anchors.margins: Theme.spaceXl
      visible: root.asking

      Item {
        id: keyHolder
        Keys.onEscapePressed: root.close()
        Keys.onPressed: function(event) {
          if (event.key === Qt.Key_Backspace && root.askRun.done) { root.backToSearch(); event.accepted = true }
        }
      }

      UiText {
        id: qText
        width: parent.width
        wrapMode: Text.Wrap
        text: root.askRun.question
        font.pixelSize: Theme.titleSize
        font.bold: true
      }
      UiText {
        id: statusText
        anchors.top: qText.bottom
        anchors.topMargin: Theme.spaceSm
        text: root.askRun.error !== "" ? root.askRun.error : (root.askRun.status !== "" ? root.askRun.status + "…" : (root.askRun.done ? "done · logged to today's study log" : ""))
        font.pixelSize: Theme.captionSize
        color: root.askRun.error !== "" ? Theme.redText : Theme.faint
      }

      GlideFlickable {
        id: answerFlick
        anchors.top: statusText.bottom
        anchors.topMargin: Theme.spaceMd
        anchors.bottom: askButtons.top
        anchors.bottomMargin: Theme.spaceMd
        width: parent.width
        contentHeight: root.askRun.blocks !== null ? answerBlocks.implicitHeight : answerText.implicitHeight
        ScrollBar.vertical: ScrollBar {}
        PageView {
          id: answerBlocks
          objectName: "askAnswerBlocks"
          visible: root.askRun.blocks !== null
          width: answerFlick.width - Theme.spaceMd
          blocks: root.askRun.blocks || []
          onLinkActivated: function(link) { root.app.nav.followLink(link) }
        }
        // While it streams: the markdown as it arrives.
        UiText {
          id: answerText
          objectName: "askAnswer"
          visible: root.askRun.blocks === null
          width: answerFlick.width - Theme.spaceMd
          textFormat: Text.MarkdownText
          text: root.askRun.text
          wrapMode: Text.Wrap
          linkColor: Theme.accentColor
          lineHeight: Theme.proseLineHeight
          onLinkActivated: function(link) { root.app.nav.followLink(link) }
          HoverHandler { cursorShape: answerText.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor }
        }
      }

      // One filled action, the way on (the Glance footer), with Copy and
      // Stop as quiet text beside it. Back to search is the foot's ⌫ hint.
      Row {
        id: askButtons
        anchors.bottom: parent.bottom
        spacing: Theme.spaceSm
        ActionButton {
          objectName: "askContinue"
          filled: true
          enabled: root.askRun.sessionId !== "" && root.askRun.done
          icon: "discuss"
          label: "Continue in Claude"
          onActivated: { root.app.launch(Launch.resumeArgv(Paths.studyDir, root.askRun.sessionId), "Opened Claude Code"); root.close() }
        }
        Row {
          spacing: Theme.spaceXl
          PlainButton {
            large: true
            label: "Copy"
            icon: "copy"
            enabled: root.askRun.text !== ""
            onActivated: Quickshell.clipboardText = root.askRun.text
          }
          PlainButton {
            large: true
            visible: !root.askRun.done
            label: "Stop"
            onActivated: root.askRun.stop()
          }
        }
      }
    }

    // ---- the foot: the keys, as the window's status line names them ----------------
    Item {
      id: foot
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      anchors.margins: Theme.borderWidth
      height: Theme.controlHeight
      Rectangle { width: parent.width; height: Theme.hairlineWidth; color: Theme.hairline }
      Row {
        anchors.left: parent.left
        anchors.leftMargin: Theme.spaceMd
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.spaceLg
        Repeater {
          model: root.hints
          // The status line's hint, so a key reads the same in both places.
          delegate: PlainButton {
            id: hintItem
            required property var modelData
            objectName: "paletteHint:" + hintItem.modelData.label
            size: Theme.captionSize
            keys: hintItem.modelData.keys
            label: hintItem.modelData.label
            interactive: typeof hintItem.modelData.run === "function"
            onActivated: hintItem.modelData.run()
          }
        }
      }
    }
  }
}
