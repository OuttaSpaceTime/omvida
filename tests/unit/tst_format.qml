import QtQuick
import QtTest
import "../../core/Format.js" as F

TestCase {
  name: "Format"

  function test_interval_label() {
    var served = new Date(2026, 9, 8, 9, 0).getTime()
    var at = function(mins) { return new Date(served + mins * 60000).toISOString() }
    compare(F.intervalLabel({ intraDay: true, interval: 0, due: at(0.2) }, served), "<1m")
    compare(F.intervalLabel({ intraDay: true, interval: 0, due: at(10) }, served), "10m", "counted from when it was served")
    compare(F.intervalLabel({ intraDay: true, interval: 0, due: at(300) }, served), "5h")
    compare(F.intervalLabel({ intraDay: false, interval: 1, due: at(1440) }, served), "1d")
    compare(F.intervalLabel({ intraDay: false, interval: 12, due: at(0) }, served), "12d")
    compare(F.intervalLabel({ intraDay: false, interval: 45, due: at(0) }, served), "1.5mo")
    compare(F.intervalLabel({ intraDay: false, interval: 60, due: at(0) }, served), "2mo")
    compare(F.intervalLabel({ intraDay: false, interval: 400, due: at(0) }, served), "1.1y")
    compare(F.intervalLabel(undefined, served), "", "an older deck server sends none")
  }

  function test_position_uses_the_servers_numbers() {
    compare(F.position({ card: { deck: "Web" }, position: 3, total: 12, repeat: false }), "3/12")
    compare(F.position({ card: { deck: "Web" }, position: null, total: null, repeat: false }), "")
    compare(F.position(null), "")
  }

  function test_escape_html() {
    compare(F.escapeHtml("a <b> & \"c\""), "a &lt;b&gt; &amp; &quot;c&quot;")
    compare(F.escapeHtml(null), "")
  }

  function test_html_to_text() {
    compare(F.stripHtml("What is <code>&lt;br&gt;</code>?<br>Two&amp;three"), "What is <br>? Two&three")
    compare(F.htmlToText("<ul><li>a</li><li>b</li></ul>One<br>two"), "- a\n- b\nOne\ntwo")
    // The same entities as stripHtml, for the prompts Claude reads.
    compare(F.htmlToText("&amp;lt; &apos;s&apos; &#65;"), "&lt; 's' A")
    // Hex, and code points past 16 bits (an emoji), whole.
    compare(F.stripHtml("&#x27;s &#128512;"), "'s \u{1F600}")
  }

  function test_session_headline_brackets_only_what_is_not_zero() {
    compare(F.sessionHeadline({ cards: 24, newCards: 3, repeats: 4, minutes: 25 }), "24 cards (3 new, +4 repeats) in 25 min")
    compare(F.sessionHeadline({ cards: 24, newCards: 0, repeats: 4, minutes: 25 }), "24 cards (+4 repeats) in 25 min")
    compare(F.sessionHeadline({ cards: 1, newCards: 1, repeats: 0, minutes: null }), "1 card (1 new)")
    compare(F.sessionHeadline({ cards: 5, newCards: 0, repeats: 0, minutes: 3 }), "5 cards in 3 min")
  }

  function test_only_http_links_are_external() {
    verify(F.isExternalUrl("https://example.com"))
    verify(F.isExternalUrl("http://example.com"))
    verify(!F.isExternalUrl("file:///etc/passwd"))
    verify(!F.isExternalUrl("wiki:security/csrf"))
    verify(!F.isExternalUrl(""))
  }

  function test_durations_are_honest() {
    compare(F.durationText(11.4), "11 min")
    compare(F.durationText(0.3), "1 min")
    compare(F.durationText(356), "5h56m (with breaks)")
    compare(F.minutesBetween(0, 1000), null)
    compare(F.minutesBetween(60000, 180000), 2)
  }

  function test_calibration_line_is_verbatim() {
    compare(F.calibrationLine({ verdict: "over-difficult", marginal: false, true_retention: 0.7457 }), "over-difficult (true retention 75%)")
    compare(F.calibrationLine({ verdict: "low-signal", marginal: false, true_retention: null }), "low-signal")
    compare(F.calibrationLine({ verdict: "calibrated", marginal: true, true_retention: 0.81 }), "calibrated, marginal (true retention 81%)")
  }

  function test_verdict_text_is_verbatim() {
    compare(F.verdictText({ verdict: "low-signal", marginal: false }), "low-signal")
    compare(F.verdictText({ verdict: "calibrated", marginal: true }), "calibrated (marginal)")
    compare(F.verdictText(null), "")
  }

  function test_ago() {
    var now = new Date(2026, 9, 6, 12)
    compare(F.ago("2026-10-06", now), "today")
    compare(F.ago("2026-10-05", now), "yesterday")
    compare(F.ago("2026-10-01", now), "5d ago")
    compare(F.ago("2026-09-01", now), "2026-09-01")
  }

  function test_plain_text_for_a_tile() {
    compare(F.stripHtml("What is <b>HSTS</b>?<br>Say <code>max-age</code>."), "What is HSTS? Say max-age.")
    compare(F.stripHtml("<pre>a  &lt;b&gt;\n  c</pre><p>x &amp; y</p>"), "a <b> c x & y")
    // Decoded once: an escaped entity stays the entity's text.
    compare(F.stripHtml("&amp;lt; &quot;q&quot; &#39;s&#39; &#65;"), "&lt; \"q\" 's' A")
    compare(F.stripHtml(""), "")
    compare(F.stripHtml(null), "")
  }

  function test_session_when() {
    var now = new Date(2026, 9, 10, 20, 0)
    compare(F.sessionWhen(new Date(2026, 9, 10, 9, 5).toISOString(), now), "today 09:05")
    compare(F.sessionWhen(new Date(2026, 9, 9, 18, 40).toISOString(), now), "yesterday 18:40")
    compare(F.sessionWhen(new Date(2026, 9, 5, 7, 0).toISOString(), now), "Mon 07:00")
    compare(F.sessionWhen(new Date(2026, 8, 28, 7, 0).toISOString(), now), "2026-09-28")
    compare(F.sessionWhen("", now), "")
  }

  function test_check_headline() {
    compare(F.checkHeadline({ state: "running" }), "Checking this card…")
    compare(F.checkHeadline({ state: "failed" }), "The check failed")
    compare(F.checkHeadline({ state: "done", outcome: "no_change", cards: [] }), "Sound, no change")
    compare(F.checkHeadline({ state: "done", outcome: "fixed", cards: [{}] }), "Fixed")
    compare(F.checkHeadline({ state: "done", outcome: "split", cards: [{}, {}] }), "Split into 2 cards")
    compare(F.checkHeadline({ state: "done", outcome: "unchanged", cards: [] }), "Flawed, not fixed")
  }
}
