import QtQuick
import QtTest
import "../../chrome/StatusBits.js" as S

// What the reading screens hand the window's status line: hints that run what
// their keys run, and the pressure verdict as an alert.
TestCase {
  name: "StatusBits"

  function fakeApp(verdict, history) {
    var calls = []
    return {
      calls: calls,
      nav: { history: history || [], goBack: function() { calls.push("back") } },
      store: { overview: verdict === null ? null : { pressure: { verdict: verdict } } },
      openSearch: function(t) { calls.push("search:" + t) },
      startStudy: function() { calls.push("study") },
      toggleAdd: function() { calls.push("add") }
    }
  }

  function color(v) { return v === "warn" ? "orange" : "red" }

  function test_common_hints_run_what_their_keys_run() {
    var app = fakeApp("ok", [{ screen: "home" }])
    var hints = S.common(app, [S.study(app)])
    compare(hints.map(function(h) { return h.keys }), ["ctrl+2", "ctrl+K", "ctrl+N", "alt+←"])
    hints.forEach(function(h) { h.run() })
    compare(app.calls, ["study", "search:", "add", "back"])
  }

  function test_back_only_with_history() {
    compare(S.back(fakeApp("ok", [])), null)
    compare(S.common(fakeApp("ok", [])).map(function(h) { return h.label }), ["search", "add"])
  }

  function test_pressure_alert_is_the_verdict_verbatim() {
    compare(S.pressure(fakeApp("ok"), { verdict: "ok" }, "", color), [])
    compare(S.pressure(fakeApp(null), null, "", color), [])
    var app = fakeApp("warn")
    var alerts = S.pressure(app, { verdict: "warn" }, "Review 18 to leave warn", color)
    compare(alerts.length, 1)
    compare(alerts[0].text, "● warn")
    compare(alerts[0].color, "orange")
    compare(alerts[0].tip, "Review 18 to leave warn")
    alerts[0].run()
    compare(app.calls, ["study"])
  }
}
