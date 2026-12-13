import QtQuick
import QtTest
import "../../core/Launch.js" as L

TestCase {
  name: "Launch"

  readonly property var card: ({ id: "c1", deck: "Web", front: "What does <code>max-age</code> do?", back: "Keeps it fresh<br>for N seconds" })

  function test_discuss_opens_claude_in_kitty_in_the_study_repo() {
    var argv = L.discussArgv("/s", card, "it caches", { rating: 2, reason: "Missing the unit." })
    compare(argv.slice(0, 8), ["kitty", "--directory", "/s", "--title", "Omvida · Discuss", "--class", "omvida-claude", "claude"])
    var prompt = argv[8]
    verify(prompt.indexOf("Socratic mode") !== -1)
    verify(prompt.indexOf("Don't rate the card or call submit_review") !== -1)
    // The card itself can be worked on in the same session: plain talk, not
    // Socratic, ending in a saved edit under the study repo's content rules.
    verify(prompt.indexOf("The card itself") !== -1)
    verify(prompt.indexOf("answer plainly") !== -1)
    verify(prompt.indexOf("update_card") !== -1 && prompt.indexOf("update_code_card") !== -1)
    verify(prompt.indexOf("card-quality.md") !== -1)
    verify(prompt.indexOf("inheritFrom: \"c1\"") !== -1)
    verify(prompt.indexOf("Front:\nWhat does max-age do?") !== -1)
    verify(prompt.indexOf("Back:\nKeeps it fresh\nfor N seconds") !== -1)
    verify(prompt.indexOf("My answer:\nit caches") !== -1)
    verify(prompt.indexOf("Suggested rating: Hard (2). Missing the unit.") !== -1)
  }

  function test_discuss_loads_flashcard_tools_up_front_and_without_ponytail() {
    var argv = L.discussArgv("/s", card, "", null)
    compare(argv[9], "--mcp-config")
    compare(JSON.parse(argv[10]).mcpServers["srs"].alwaysLoad, true)
    compare(argv[11], "--settings")
    compare(JSON.parse(argv[12]).enabledPlugins["ponytail@ponytail"], false)
  }

  // A code card's try replaces "My answer": each blank, what ran, the hints.
  function test_discuss_a_code_card_says_what_ran() {
    var code = { id: "c2", deck: "Ruby", front: "Double it.", back: "Multiplying doubles.",
                 exercise: { kind: "fill", lang: "ruby" } }
    var prompt = L.discussPrompt(code, "2\nx", null,
      { answers: ["3", "a\nb"], verdict: "doesn't match", gaveUp: false, hints: ["Look at the factor."] })
    verify(prompt.indexOf("This is a code card (fill, ruby)") !== -1)
    verify(prompt.indexOf("What I typed:\nBlank 1: 3\nBlank 2:\na\nb") !== -1, prompt)
    verify(prompt.indexOf("Last check: doesn't match") !== -1)
    verify(prompt.indexOf("Hints the app gave me:\n1. Look at the factor.") !== -1)
    verify(prompt.indexOf("My answer:") === -1)
    var given = L.discussPrompt(code, "", null, { answers: ["2"], verdict: "", gaveUp: true, hints: [] })
    verify(given.indexOf("I gave up, and the app showed the solution:\nBlank 1: 2") !== -1)
    verify(given.indexOf("Last check") === -1)
    verify(given.indexOf("Hints") === -1)
    var predict = L.discussPrompt({ id: "c3", deck: "Ruby", front: "F", back: "B", exercise: { kind: "predict", lang: "ruby" } }, "",
                                  null, { answers: [""], verdict: "", gaveUp: false, hints: [] })
    verify(predict.indexOf("Case 1: (empty)") !== -1)
    verify(predict.indexOf("Last check: not checked yet") !== -1)
  }

  function test_add_commands_call_the_skills() {
    compare(L.skillArgv("/s", "t", "/study-flashcard", " HTTP caching ", "")[8], "/study-flashcard HTTP caching")
    compare(L.skillArgv("/s", "t", "/study-walkthrough --write", "ETags", "wiki page web/http-caching")[8], "/study-walkthrough --write ETags\n\nContext: wiki page web/http-caching")
  }

  function test_explore_opens_the_url_as_a_web_app() {
    compare(L.exploreArgv("https://claude.ai/artifact/abc"), ["omarchy-launch-webapp", "https://claude.ai/artifact/abc"])
  }

  function test_explore_topic_opens_omdialog_in_kitty() {
    compare(L.exploreTopicArgv("/s", "CSRF"), ["kitty", "--directory", "/s", "--title", "Omvida · Explore", "--class", "omdialog", "omdialog", "--explore=CSRF"])
    // A front with markup, a leading dash and a long text is a short plain topic.
    compare(L.exploreTopicArgv("/s", "<b>-x</b>  flag")[8], "--explore=-x flag")
    var long = L.exploreTopic("word ".repeat(40))
    verify(long.length <= 80 && long.slice(-4) === "word", long)
    // Markup or whitespace alone is no topic: the screens launch nothing then.
    compare(L.exploreTopic("<b> </b>"), "")
  }

  function test_leech_prompts() {
    verify(L.leechArgv("/s", card, 6, "rewrite")[8].indexOf("update_card") !== -1)
    verify(L.leechArgv("/s", card, 6, "split")[8].indexOf("inheritFrom: \"c1\"") !== -1)
  }

  function test_ask_is_headless_with_only_lookups_and_the_log() {
    var argv = L.askArgv("What is HSTS?")
    compare(argv[0], "claude")
    verify(argv.indexOf("-p") !== -1)
    var tools = argv[argv.indexOf("--allowedTools") + 1].split(",")
    verify(tools.indexOf("Bash") === -1)
    verify(tools.indexOf("Write(logs/**)") !== -1)
    verify(tools.indexOf("Edit") === -1)
    // A bare Read/Glob/Grep would allow any path, exfiltration included.
    verify(tools.indexOf("Read") === -1 && tools.indexOf("Glob") === -1 && tools.indexOf("Grep") === -1)
    compare(argv.slice(0, 3), ["claude", "-p", "What is HSTS?"], "the prompt before --allowedTools, which would take it as a tool")
  }

  function test_parse_ask_stream() {
    compare(L.parseAskLine('{"type":"system","subtype":"init","session_id":"s1"}'), { sessionId: "s1" })
    compare(L.parseAskLine('{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"text_delta","text":"Hi"}}}'), { text: "Hi" })
    compare(L.parseAskLine('{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"thinking_delta","thinking":""}}}'), {})
    compare(L.parseAskLine('{"type":"stream_event","event":{"type":"content_block_start","content_block":{"type":"tool_use","name":"mcp__qmd__query"}}}'), { tool: "mcp__qmd__query" })
    compare(L.parseAskLine('{"type":"result","subtype":"success","is_error":false,"session_id":"s1"}'), { done: true, sessionId: "s1" })
    compare(L.parseAskLine('{"type":"result","is_error":true,"result":"boom"}'), { done: true, error: "boom" })
    compare(L.parseAskLine("not json"), {})
    compare(L.toolLabel("mcp__qmd__query"), "searching the wiki")
  }

  // Ctrl+Q: the study repo's skill, headless, with the card writes it may
  // make and no general shell; a structured report is the result.
  function test_card_check_runs_the_skill_headless() {
    var argv = L.cardCheckArgv("c1")
    compare(argv.slice(0, 3), ["claude", "-p", "/study-card-check c1"])
    compare(argv[argv.indexOf("--model") + 1], "sonnet")
    var tools = argv[argv.indexOf("--allowedTools") + 1].split(",")
    verify(tools.indexOf("mcp__srs__update_card") !== -1)
    verify(tools.indexOf("mcp__srs__create_card") !== -1)
    verify(tools.indexOf("Bash") === -1, "no shell at large")
    verify(tools.indexOf("Bash(bin/card-quality-gate --judge *)") !== -1, "the one command: the gate's verdict")
    verify(tools.indexOf("mcp__srs__submit_review") === -1)
    var schema = JSON.parse(argv[argv.indexOf("--json-schema") + 1])
    compare(schema.required, ["outcome", "summary", "asked", "extra", "cards"])
  }

  function test_parse_card_check() {
    compare(L.parseCardCheck('{"type":"result","subtype":"success","is_error":false,"result":"x","structured_output":{"outcome":"split","summary":"Two asks.","asked":["a","b"],"extra":["c"],"cards":[{"front":"f","back":"b"}]}}'),
            { ok: true, outcome: "split", text: "Two asks.", asked: ["a", "b"], extra: ["c"], cards: [{ front: "f", back: "b" }] })
    // No structured output: cut short, and the last line is why.
    compare(L.parseCardCheck('{"type":"result","subtype":"success","is_error":false,"result":"Looked at it.\\n\\nNo change: precise."}'), { ok: false, text: "No change: precise." })
    compare(L.parseCardCheck('{"type":"result","subtype":"error_max_turns","is_error":true,"result":"Unchanged: ran out"}'), { ok: false, text: "Unchanged: ran out" })
    compare(L.parseCardCheck('{"type":"result","subtype":"success","is_error":false,"result":""}'), { ok: false, text: "" })
    compare(L.parseCardCheck(""), { ok: false, text: "" })
  }

  // Discussing a check carries the card as it was, since a split deleted it,
  // and the counts the verdict rests on, and changes nothing unasked.
  function test_check_discuss_prompt() {
    var report = { card: { id: "c1", deck: "D", front: "<b>What?</b>", back: "That." }, outcome: "split", text: "Two asks.",
                   asked: ["a", "b"], extra: ["c"], cards: [{ front: "What a?", back: "A." }] }
    var argv = L.checkDiscussArgv("/s", report)
    compare(argv.slice(0, 2), ["kitty", "--directory"])
    var prompt = argv[argv.length - 1]
    verify(prompt.indexOf("Card id: c1") !== -1)
    verify(prompt.indexOf("What?") !== -1)
    verify(prompt.indexOf("split. Two asks.") !== -1)
    verify(prompt.indexOf("asked: a; b") !== -1)
    verify(prompt.indexOf("extra in the back: c") !== -1)
    verify(prompt.indexOf("Front: What a?") !== -1)
    verify(prompt.indexOf("only after I agree") !== -1)
  }

  // Fix noted cards: one session, through the study repo's skill, which
  // reads the notes itself; the app names only the cards.
  function test_fix_notes_hands_the_cards_to_the_skill() {
    compare(L.fixNotesArgv("/s", ["c1", "c2"]), ["kitty", "--directory", "/s", "--title", "Omvida · Fix noted cards",
                                                 "--class", "omvida-claude", "claude", "/study-fix-notes c1 c2"])
    compare(L.fixNotesArgv("/s", null).slice(-1), ["/study-fix-notes"], "every open note")
    compare(L.fixNotesArgv("/s", []).slice(-1), ["/study-fix-notes"])
  }
}
