import QtQuick

// A <pre> block in a plain card is drawn as code (CardFace's CodeBlock), coloured
// by the wiki service's Pygments, in the language its tags name. Every card is
// rewritten in the fixture deck before the session starts, as Claude Code writes one.
// And an escaped tag in a card stays text wherever the card is shown as text.
OmvidaTest {
  name: "cardcode"

  readonly property string front: "Why is this not a DRY violation?<br><pre><code>def a(v)\n  check(v, :integer)\nend</code></pre>Say why."

  function setCards(tags, html) {
    if (study.phase !== "idle" && study.phase !== "done") study.endNow()
    sqlWrite("UPDATE Card SET due = '2020-01-01T00:00:00.000+00:00', tags = '" + tags + "', front = '"
      + (html || front).replace(/'/g, "''") + "' WHERE suspended = 0")
  }

  function test_a_block_is_coloured_by_the_language_a_tag_names() {
    setCards("dry,ruby")
    startSession()
    var code = item("cardFrontCode:1", 15000)
    tryVerify(function() { return code.html.indexOf("<span class=\"kw\">def</span>") !== -1 }, 5000, "highlighted as Ruby")
    compare(code.code, "def a(v)\n  check(v, :integer)\nend")
    verify(item("cardFront").html.indexOf("<pre") !== -1, "the card's own html is untouched")
  }

  function test_a_block_with_no_language_stays_plain_but_is_still_a_block() {
    study.endNow()
    setCards("dry,web")
    startSession()
    var code = item("cardFrontCode:1", 15000)
    wait(500)
    verify(code.html.indexOf("<span") === -1, "no colour without a language")
    verify(code.html.indexOf("check(v, :integer)") !== -1, "the code is there")
  }

  // The recap's prose is the front as plain text, its entities decoded: "<a href>"
  // in it once made Qt guess rich text and draw the rest of the line as a link.
  function test_an_escaped_tag_stays_text_in_the_recap() {
    setCards("web", "A link <code>&lt;a href=\"/about\"&gt;</code> sits on <code>https://site.com/blog/</code>. Why?")
    startSession()
    item("cardFront", 15000)
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryCompare(study, "phase", "revealed", 3000)
    var recap = item("cardRecapText:0")
    tryVerify(function() { return recap.visible && recap.width > 0 }, 3000)
    compare(recap.text, "A link <a href=\"/about\"> sits on https://site.com/blog/. Why?")
    const links = []
    for (let x = 0; x < recap.width; x += 4)
      if (recap.linkAt(x, recap.font.pixelSize / 2) !== "") links.push(x)
    compare(links, [], "no part of the recap is a link")
  }

  // A table in a <pre> stays a block in the recap, row under row; as plain text
  // its rows once ran together into one line. The question under it stays plain.
  function test_a_table_in_the_front_keeps_its_rows_in_the_recap() {
    const table = "Orders (key: id)\nid | item  | qty\n1  | pen   | 2\n2  | paper | 1"
    setCards("sql", "<pre>" + table + "</pre>Why is this table in 3NF?")
    startSession()
    item("cardFront", 15000)
    key(Qt.Key_Return, Qt.ShiftModifier)
    tryCompare(study, "phase", "revealed", 3000)
    var block = item("cardRecapCode:0")
    tryVerify(function() { return block.visible && block.height > 0 }, 3000)
    compare(block.code, table, "the rows as written")
    compare(item("cardRecapText:1").text, "Why is this table in 3NF?")
    verify(item("cardRecapText:1").mapToItem(null, 0, 0).y > block.mapToItem(null, 0, 0).y, "the question under the table, as on the card")
  }
}
