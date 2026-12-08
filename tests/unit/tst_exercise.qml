import QtQuick
import QtTest
import "../../study/code/Exercise.js" as E

TestCase {
  name: "Exercise"

  function test_lines_cut_at_newlines_and_number_the_code() {
    compare(E.lines([{ text: "a = 1\nb = " }, { blank: 0, multiline: false }, { text: "\nc" }]), [
      [{ text: "a = 1", segment: 0 }],
      [{ text: "b = ", segment: 1 }, { blank: 0, multiline: false }],
      [{ text: "c", segment: 2 }]
    ])
  }

  function test_a_blank_line_of_code_stays() {
    compare(E.lines([{ text: "a\n\nb" }]).length, 3)
    compare(E.lines([{ text: "a\n\nb" }])[1], [])
  }

  function test_a_multiline_blank_takes_a_line_of_its_own() {
    compare(E.lines([{ text: "def f\n" }, { blank: 0, multiline: true }, { text: "end" }]), [
      [{ text: "def f", segment: 0 }],
      [{ blank: 0, multiline: true }],
      [{ text: "end", segment: 1 }]
    ])
  }

  function test_segments_are_the_code_by_number() {
    compare(E.segments([{ text: "x = " }, { blank: 0, multiline: false }, { text: " + 1\ny" }]), ["x = ", " + 1", "y"])
  }

  // The card: `  def f\n    {{c1::a\n    b}}\n  end`.
  readonly property var indented: [{ text: "def f\n    " }, { blank: 0, multiline: true }, { text: "\nend" }]

  function test_the_indentation_before_a_block_is_the_blocks() {
    compare(E.lines(indented), [
      [{ text: "def f", segment: 0 }],
      [{ blank: 0, multiline: true }],
      [{ text: "end", segment: 1 }]
    ], "no line of spaces above it")
    compare(E.startAnswers(indented, 1), ["    "])
    compare(E.shownAnswers(indented, ["a\n    b"]), ["    a\n    b"])
    compare(E.sentAnswers(indented, ["    a\n    b"]), ["a\n    b"], "the server has it already")
    compare(E.sentAnswers(indented, ["  a"]), ["a"])
    compare(E.sentAnswers(indented, ["      a"]), ["  a"], "only the card's own comes off")
  }

  function test_a_block_moved_out_keeps_its_shape() {
    compare(E.sentAnswers(indented, ["  a\n\n  b\n"]), ["a\n\n    b\n"], "moved back in whole, empty lines left empty")
    compare(E.sentAnswers(indented, ["  a\n    b"]), ["a\n      b"], "wrong on screen, wrong when run")
    compare(E.sentAnswers(indented, ["\n    a\n    b"]), ["\n    a\n    b"], "an empty first line moves nothing")
  }

  function test_a_card_indented_with_tabs_goes_on_with_them() {
    var parts = [{ text: "def f():\n\t" }, { blank: 0, multiline: true }]
    compare(E.startAnswers(parts, 1), ["\t"])
    compare(E.enterEdit("\ta = 1").insert, "\n\t")
    compare(E.outdentCount("\t\ta", ""), 1)
  }

  function test_a_block_with_its_indentation_inside_is_left_alone() {
    var parts = [{ text: "def f\n" }, { blank: 0, multiline: true }, { text: "end" }]
    compare(E.shownAnswers(parts, ["  a\n"]), ["  a\n"])
    compare(E.sentAnswers(parts, ["  a\n"]), ["  a\n"])
  }

  function test_code_or_a_blank_before_a_block_on_its_line_is_no_indentation() {
    compare(E.blockLead([{ text: "x = " }, { blank: 0, multiline: true }], 1), "")
    compare(E.blockLead([{ blank: 0, multiline: false }, { text: " " }, { blank: 1, multiline: true }], 2), "")
    compare(E.blockLead([{ text: "a\n  " }, { blank: 0, multiline: false }], 1), "", "an inline blank's stays code")
  }

  function test_the_answers_are_runs_among_the_code() {
    compare(E.answerRuns([{ text: "x = " }, { blank: 0, multiline: false }, { text: " + 1\ny" }], ["2"]),
            { segments: ["x = ", "2", " + 1", "y"], at: [1] })
    compare(E.answerRuns([{ text: "x" }], ["1", "2"]), { segments: ["1", "2"], at: [0, 1] }, "a prediction's alone")
  }

  function test_colours_carry_over_to_what_is_typed() {
    var html = "<span class=\"kw\">def</span> f &lt;"
    compare(E.recolour(html, "def f <", "def f <"), html)
    compare(E.recolour(html, "def f <", "def foo <"), "<span class=\"kw\">def</span> foo &lt;")
    compare(E.recolour("<span class=\"str\">&#x27;a&#x27;</span>", "'a'", "'a&'"), "<span class=\"str\">&#x27;a&amp;&#x27;</span>")
    compare(E.recolour(html, "def f <", ""), "")
    compare(E.recolour("", "", "a<"), "a&lt;")
    compare(E.recolour("ab", "abc", "a<"), "a&lt;", "html of another text: plain")
  }

  function test_verdict_says_the_result() {
    compare(E.verdict(null), "")
    compare(E.verdict({ status: "pass", cases: [{ pass: true }] }), "matches")
    compare(E.verdict({ status: "wrong", cases: [{ pass: false }] }), "doesn't match")
    compare(E.verdict({ status: "wrong", cases: [{ pass: true }, { pass: false }, { pass: false }] }), "1 of 3 match")
    compare(E.verdict({ status: "error", cases: [] }), "error")
    compare(E.verdict({ status: "timeout", cases: [] }), "stopped")
    compare(E.verdict({ status: "incomplete", cases: [] }), "fill in the blanks")
  }

  function test_the_error_above_the_cases_is_what_stopped_them() {
    compare(E.errorText(null), "")
    compare(E.errorText({ error: "syntax", cases: [] }), "syntax")
    compare(E.errorText({ error: null, cases: [{ error: "raised" }] }), "", "a case shows its own")
  }

  function test_printed_keeps_warnings_on_show() {
    compare(E.printed(null), "")
    compare(E.printed({ output: "hi\n", stderr: "" }), "hi")
    compare(E.printed({ output: "hi\n", stderr: "careful\n" }), "hi\ncareful")
    compare(E.printed({ output: "hi", stderr: "careful" }), "hi\ncareful")
  }

  // ---- indenting a block --------------------------------------------------------
  function test_a_block_starts_at_the_body_of_what_comes_before_it() {
    compare(E.bodyIndent("def double(n)\n"), "  ")
    compare(E.bodyIndent("class A\n  def b\n"), "    ")
    compare(E.bodyIndent("x = 1\n"), "", "no body to be in")
    compare(E.bodyIndent(""), "")
  }

  function test_each_blank_gets_a_start_of_its_own() {
    compare(E.startAnswers([{ text: "def f\n" }, { blank: 0, multiline: true }, { text: "end" }], 1), ["  "])
    compare(E.startAnswers([{ text: "a." }, { blank: 0, multiline: false }, { text: " b" }], 1), [""], "an inline blank starts empty")
    compare(E.startAnswers([{ text: "x" }], 2), ["", ""], "a prediction has no blanks in its parts")
  }

  function test_enter_keeps_the_lines_indentation() {
    compare(E.enterEdit("  x = 1"), { dedent: 0, insert: "\n  " })
    compare(E.enterEdit("x = 1"), { dedent: 0, insert: "\n" })
    compare(E.enterEdit(""), { dedent: 0, insert: "\n" })
  }

  function test_enter_goes_one_further_after_a_line_that_opens_something() {
    ["  list.each do", "  list.each do |x|", "  list.each { |x|", "  if x", "  x = [", "  foo(", "  case y", "  def z"].forEach(function(line) {
      compare(E.enterEdit(line).insert, "\n    ", line)
    })
  }

  function test_a_whole_line_opens_nothing() {
    ["  list.each { |x| x }", "  def f; 1; end", "  x = [1]", "  if_true", "  undo", "  x # do"].forEach(function(line) {
      compare(E.enterEdit(line).insert, "\n  ", line)
    })
  }

  function test_a_closing_line_comes_back_out() {
    compare(E.enterEdit("  list.each do\n    x\n    end"), { dedent: 2, insert: "\n  " })
    compare(E.enterEdit("  a = [\n    1\n    ]"), { dedent: 2, insert: "\n  " })
    compare(E.enterEdit("  if x\n    y\n    else"), { dedent: 2, insert: "\n    " }, "and else opens the next part")
    compare(E.enterEdit("  loop do\n    end"), { dedent: 2, insert: "\n  " }, "an empty body")
  }

  function test_a_closing_line_moved_out_by_hand_stays() {
    compare(E.enterEdit("  list.each do\n    x\n  end"), { dedent: 0, insert: "\n  " })
    compare(E.enterEdit("end"), { dedent: 0, insert: "\n" }, "with nothing above it")
    compare(E.enterEdit("  end"), { dedent: 0, insert: "\n  " }, "with nothing above to go by")
  }

  function test_endpoint_is_no_end() {
    compare(E.enterEdit("  a\n  endpoint"), { dedent: 0, insert: "\n  " })
  }

  function test_backspace_takes_an_indent_whole() {
    compare(E.backspaceCount("x\n    "), 2)
    compare(E.backspaceCount("x\n   "), 1, "back to the stop")
    compare(E.backspaceCount("  "), 2)
    compare(E.backspaceCount(" "), 1)
    compare(E.backspaceCount(""), 1)
    compare(E.backspaceCount("  x"), 1, "past the indentation it is one letter")
    compare(E.backspaceCount("x\n"), 1, "the newline")
  }

  function test_tab_goes_to_the_next_stop() {
    compare(E.tabSpaces(""), "  ")
    compare(E.tabSpaces(" "), " ")
    compare(E.tabSpaces("  "), "  ")
    compare(E.tabSpaces("x\n"), "  ")
  }

  function test_shift_tab_takes_at_most_one_indent() {
    compare(E.outdentCount("    x", ""), 2)
    compare(E.outdentCount("a\n ", "b\nc"), 1)
    compare(E.outdentCount("x", ""), 0)
  }
}
