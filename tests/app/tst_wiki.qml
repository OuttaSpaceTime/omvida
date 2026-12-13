import QtQuick

// Reading the wiki: links, anchors, folders, the panels and a page's cards.
OmvidaTest {
  name: "wiki"

  // Every topic tile on Home is as tall as a full one (name and three
  // pages), whatever it holds. Security has two pages (web fills up to three
  // once test_a_new_page_appears has run), so a tile sized to its own text
  // would have only its padding around the text.
  function test_topic_tiles_share_a_full_tile_height() {
    app.nav.setScreen("home")
    var web = item("topic:web"), security = item("topic:security")
    compare(web.height, security.height)
    var text = security.children[0]
    verify(security.height - text.implicitHeight > text.y * 2,
           "the tile leaves room for a third page: " + security.height + " vs text " + text.implicitHeight)
  }

  // The graph is laid out before it is first shown, not on screen: settling
  // there, it grew and was refitted every frame, and jumped about.
  function test_the_graph_opens_already_laid_out() {
    app.nav.setScreen("graph")
    var view = item("graphView")
    verify(view.layout !== null, "a layout")
    verify(view.layout.alpha < 0.02, "at rest on first show: alpha " + view.layout.alpha)
    compare(view.settling, false)
  }

  // The topic legend never prints over the graph: docked, the graph is
  // fitted beside it; folded, the Topics chip opens it on a solid panel, and
  // a second click folds it again.
  function test_the_topic_legend_docks_or_folds() {
    app.nav.setScreen("graph")
    var screen = item("graphScreen"), view = item("graphView"), legend = item("graphLegend")
    compare(screen.legendOpen, screen.roomy, "open by default only when there is room")
    if (screen.legendDocked)
      verify(view.x + view.width <= legend.x, "the graph ends before the legend: " + (view.x + view.width) + " vs " + legend.x)
    click("graphTopics")
    compare(screen.legendOpen, !screen.roomy)
    compare(legend.visible, screen.legendOpen)
    if (screen.legendOpen) compare(screen.legendDocked, true)
    else compare(view.anchors.rightMargin, 0, "folded, the graph takes the width back")
    click("graphTopics")
    compare(screen.legendOpen, screen.roomy)
  }

  // No titles until asked for. A topic switched on in the legend titles its
  // pages; a title is then part of its node: hovering it lights the dot, and
  // hovering shows the titles of the page and all it links to. A click on a
  // title opens the page.
  function test_graph_titles_come_from_topics_and_hover() {
    app.nav.graphLocal = false
    app.nav.setScreen("graph")
    var screen = item("graphScreen"), view = item("graphView")
    screen.activeTopics = ({})
    wait(50)
    // The open page keeps its title; nothing else is named unasked.
    var others = function() { return view.titleBoxes.filter(function(b) { return b.n.id !== view.focusPath }) }
    compare(others().length, 0, "no titles by default")
    if (!screen.legendOpen) click("graphTopics")
    click("graphTopic:web")
    tryVerify(function() { return others().length > 0 }, 3000, "the topic's pages titled")
    verify(others().every(function(b) { return b.n.folder.split("/")[0] === "web" }), "only web's")
    // A spot on the title clear of its dot: its far end.
    var t = others()[0]
    var x = t.x1 - 3, y = (t.y0 + t.y1) / 2
    mouseMove(view, x, y)
    tryCompare(view, "hovered", t.n.id)
    var linked = Object.keys(view.hoverNeighbours)
    tryVerify(function() {
      return linked.every(function(id) { return view.titleBoxes.some(function(b) { return b.n.id === id }) })
    }, 2000, "every page it links to is titled")
    mouseClick(view, x, y)
    tryCompare(app.nav, "currentScreen", "wiki")
    tryVerify(function() { return wiki.loadedPath === t.n.id }, 8000)
    screen.activeTopics = ({})
  }

  // The graph rail opens the graph screen around the page, and its left
  // edge drags it wider.
  function test_the_graph_rail_goes_full_screen_and_resizes() {
    app.nav.openPage("web/http-caching", "")
    tryVerify(function() { return wiki.loadedPath === "web/http-caching" }, 8000)
    wiki.graphOpen = true
    var handle = item("graphRailHandle")
    var rail = handle.parent
    var before = rail.width
    mouseDrag(handle, handle.width / 2, handle.height / 2, -60, 0)
    tryVerify(function() { return rail.width > before }, 2000, "wider: " + rail.width + " from " + before)

    click("graphFullScreen")
    tryCompare(app.nav, "currentScreen", "graph")
    verify(item("graphScreen").local, "around the open page")
  }

  function test_open_a_page_and_follow_a_wikilink() {
    app.nav.openPage("web/http-caching", "")
    tryVerify(function() { return wiki.page !== null && wiki.loadedPath === "web/http-caching" }, 8000)
    compare(item("pageTitle").text, "HTTP Caching")
    app.nav.followLink("wiki:security/csrf")
    tryVerify(function() { return wiki.loadedPath === "security/csrf" }, 8000)
    compare(item("pageTitle").text, "CSRF")
    // Back returns to the first page.
    key(Qt.Key_Left, Qt.AltModifier)
    tryCompare(app.nav, "wikiPath", "web/http-caching")
  }

  // A page with an explorable gets an Explore button that opens it as a web
  // app; a page without one shows none.
  function test_explore_opens_the_pages_explorable() {
    app.nav.openPage("web/http-caching", "")
    tryVerify(function() { return wiki.loadedPath === "web/http-caching" }, 8000)
    compare(findNamed(target, "pageExplore:0"), null)
    app.nav.openPage("security/csrf", "")
    tryVerify(function() { return wiki.loadedPath === "security/csrf" }, 8000)
    // The fixture lists a file: URL first; it gets no button and no number.
    compare(findNamed(target, "pageExplore:1"), null)
    click("pageExplore:0")
    tryVerify(function() { return webappCalls().length === 1 }, 4000)
    compare(webappCalls()[0], ["https://claude.ai/artifact/fixture-csrf"])
  }

  // X on a page opens omdialog on its title, in kitty; no page, no hint.
  function test_x_explores_the_page_in_omdialog() {
    app.nav.openPage("security/csrf", "")
    tryVerify(function() { return wiki.loadedPath === "security/csrf" }, 8000)
    wiki.takeFocus()
    var before = kittyCalls().length
    key(Qt.Key_X)
    tryVerify(function() { return kittyCalls().length === before + 1 }, 3000)
    var argv = kittyCalls()[before]
    compare(argv[argv.length - 2], "omdialog")
    compare(argv[argv.length - 1], "--explore=CSRF")
    verify(findNamed(target, "statusHint:explore") !== null, "the hint is in the status line")
  }

  function test_a_heading_link_scrolls_to_it() {
    app.nav.openPage("web/http-caching", "")
    tryVerify(function() { return wiki.loadedPath === "web/http-caching" }, 8000)
    var flick = item("wikiFlick")
    flick.contentY = 0
    app.nav.followLink("anchor:validation")
    tryVerify(function() { return flick.contentY > 0 }, 3000, "scrolled down to Validation")
  }

  function test_a_folder_lists_its_pages() {
    app.nav.openFolder("web")
    tryCompare(app.nav, "wikiFolder", "web")
    compare(item("folderTitle").text, "web")
    click("folderPage:web/http-caching")
    tryCompare(app.nav, "wikiPath", "web/http-caching")
  }

  // No page links Cookies, but it shares the web tag with HTTP Caching, so
  // the graph around HTTP Caching shows it, hung off on a dashed line.
  // Same-Origin Policy shares no tag with Cookies and leaves it out.
  function test_the_local_graph_shows_pages_that_share_a_tag() {
    app.nav.openPage("web/http-caching", "")
    app.nav.openGraph(true)
    var view = item("graphView")
    function ids() { return view.shown.nodes.map(function(n) { return n.id }) }
    tryVerify(function() { return ids().indexOf("web/cookies") >= 0 }, 3000, ids().join())
    compare(view.related("web/http-caching")["web/cookies"], true)
    compare(view.related("web/cookies")["web/http-caching"], true)
    app.nav.openPage("security/same-origin-policy", "")
    app.nav.openGraph(true)
    tryVerify(function() { return ids().indexOf("security/same-origin-policy") >= 0 }, 3000)
    verify(ids().indexOf("web/cookies") < 0, ids().join())
  }

  // Both panels fold to a strip, by their chevron or by `[` and `]` (typed
  // as text: on a German layout `[` is AltGr+8), and the page takes the
  // room. The graph starts folded.
  function test_the_side_panels_fold_away() {
    wiki.graphOpen = false   // the default; an earlier test opened it
    app.nav.openPage("web/http-caching", "")
    tryVerify(function() { return wiki.loadedPath === "web/http-caching" }, 8000)
    item("graphExpand")
    var flick = item("wikiFlick"), before = flick.width

    click("sidePanelCollapse")
    verify(!wiki.sideOpen)
    item("sidePanelExpand")
    verify(flick.width > before, "the page took the panel's room: " + flick.width + " from " + before)
    // The folded strip's glyph stays faint until the pointer is on it.
    var expand = item("sidePanelExpand")
    mouseMove(flick, flick.width / 2, flick.height / 2)
    // A string: a color read into a var is a live reference to the property.
    var quiet = String(expand.tint)
    mouseMove(expand, expand.width / 2, expand.height / 2)
    tryVerify(function() { return String(expand.tint) !== quiet }, 2000, "hover darkens the glyph")
    mouseMove(flick, flick.width / 2, flick.height / 2)
    tryVerify(function() { return String(expand.tint) === quiet }, 2000, "leaving fades it back")
    key("[")
    verify(wiki.sideOpen, "[ opens it again")

    key("]")
    verify(wiki.graphOpen, "] opens the graph")
    item("graphRailHandle")
    click("graphCollapse")
    verify(!wiki.graphOpen)
    click("graphExpand")
    verify(wiki.graphOpen)
    key("]")
    verify(!wiki.graphOpen)
    compare(flick.width, before)
  }

  function test_context_panel_lists_sections_and_links() {
    app.nav.openPage("web/http-caching", "")
    tryVerify(function() { return wiki.loadedPath === "web/http-caching" }, 8000)
    click("panelMode:context")
    item("section:freshness")
    item("sibling:web/http-caching")
    click("panelMode:tree")
    click("tree:security")
    click("tree:security/same-origin-policy")
    tryCompare(app.nav, "wikiPath", "security/same-origin-policy")
  }

  function test_page_cards_open_by_id_then_by_tag() {
    app.nav.openPage("web/http-caching", "")
    tryVerify(function() { return wiki.loadedPath === "web/http-caching" }, 8000)
    compare(item("pageCardsButton").label, "2 cards")
    click("pageCardsButton")
    // The overview is a grid of equal tiles, and a click shows the back in
    // the front's place without the tile growing.
    var first = item("pageCardTile:fixturecard0001"), second = item("pageCardTile:fixturecard0002")
    compare(first.width, second.width)
    compare(first.height, second.height)
    var front = first.faceText, height = first.height
    click("pageCardTile:fixturecard0001")
    verify(first.faceText !== front, "the back in its place")
    compare(first.height, height, "and the tile no taller")
    click("pageCardsFlip")
    item("flipCard")
    key(Qt.Key_Escape)
    // Same-origin policy declares no ids, so its cards come by tag.
    app.nav.openPage("security/same-origin-policy", "")
    tryVerify(function() { return wiki.loadedPath === "security/same-origin-policy" }, 8000)
    verify(item("pageCardsButton").label.indexOf("by tag") !== -1)
  }

  // A page written while the app is open shows up without a restart.
  function test_a_new_page_appears() {
    run(["/usr/bin/sh", "-c", "printf '%s\\n' '---' 'title: Fresh Page' 'tags: [web]' 'flashcard_ids: []' '---' '' '# Fresh Page' '' 'New.' > \"$1/wiki/web/fresh-page.md\"", "sh", studyDir])
    tryVerify(function() { return app.store.pagesByPath["web/fresh-page"] !== undefined }, 10000, "the index picked it up")
  }
}
