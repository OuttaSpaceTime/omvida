.pragma library
.import "Format.js" as Format

// Every command the app launches: mostly ones that hand a topic to Claude
// Code, an explorable's web app window (exploreArgv) and omdialog (exploreTopicArgv). Pure argv
// builders, so the prompts are pinned in tests/unit and the app only runs
// what comes back (app.launch).
//
// Interactive work (discussing a card, writing cards or a wiki page, fixing a
// leech) opens Claude Code in kitty, in the study repo, where the skills, the
// flashcard MCP server and AGENTS.md live. The app never edits cards or pages
// itself: the skills own those rules (content format, duplicate checks, the
// wiki-write protocol), and a second implementation would drift.
// The app sees what they saved by polling the deck (Store.checkDeck), and
// a session catches up with the card it is showing (StudySession.catchUp).
//
// Two runs are headless: the question box (askArgv), whose answer streams
// into the app and "continue in Claude" resumes in kitty; and Ctrl+Q's card
// check (cardCheckArgv), a skill that fixes the card unattended.

// `studyDir` is where Claude runs; `title` names the kitty window.
function kittyArgv(studyDir, title, claudeArgs) {
  return ["kitty", "--directory", studyDir, "--title", title, "--class", "omvida-claude", "claude"].concat(claudeArgs)
}

function cardBlock(card) {
  return "Card id: " + card.id + "\nDeck: " + card.deck
    + "\nFront:\n" + Format.htmlToText(card.front)
    + "\nBack:\n" + Format.htmlToText(card.back)
}

// Discuss: one card, outside the session, for two kinds of talk. Learning the
// concept is /study's Socratic mode. Working on the card itself (its wording,
// a wrong or missing back, a split) is plain talk ending in a saved edit: the
// first version of this prompt was Socratic only, and its never-reveal rule
// turned "is this back right?" or "change it to..." into questions back. An
// edit follows the same rules as the leech and check prompts (draft first, the
// content format, the quality reference), and the study session picks the
// saved card up by itself (StudySession.catchUp). The rating stays with the
// app (the developer rates when back), so Claude must not submit a review.
//
// `code`, on a code card, is the try (CodeAttempt.account): { answers, verdict,
// gaveUp, hints }. It replaces "My answer", since the typed answer of a code card
// is its blanks run together, which says nothing of which blank was which, and
// the card's sides alone don't say what ran or what was shown. Given up, the
// blanks hold the solution, and the prompt says so.
function discussPrompt(card, answer, suggestion, code) {
  var lines = [
    "I'm studying in the Omvida app and want to discuss this flashcard. Two kinds of talk can happen here; follow which one I'm in.\n"
    + "- Learning the concept (I'm trying to recall or understand it): use the /study skill's Socratic mode "
    + "(\"Fast Feedback by Default, Socratic on Request\"): decompose with small concrete questions, don't hand me the answer.\n"
    + "- The card itself (whether its back is right or complete, how it's worded, what it should ask, splitting it, or I ask you to change it): "
    + "this is not a recall exercise, so answer plainly and work on the card with me. When I ask for a change or agree to one you propose, "
    + "follow /study-flashcard's card content format and .claude/skills/references/card-quality.md, show me the new card, and save it once I agree "
    + "(right away if I dictated the change): update_card (update_code_card for a code card, per .claude/skills/references/code-cards.md), "
    + "or create_card with inheritFrom: \"" + card.id + "\" then delete_card for a split. Omvida shows the saved card at once.\n"
    + "If you notice a quality problem with the card yourself, say so and offer to fix it. "
    + "Don't rate the card or call submit_review: Omvida records my rating.",
    "",
    cardBlock(card)
  ]
  if (code) lines.push("", codeTryText(card, code))
  else lines.push("", "My answer:", answer && answer.trim() !== "" ? answer.trim() : "(I didn't type one)")
  if (suggestion) {
    lines.push("", "Suggested rating: " + Format.ratingName(suggestion.rating) + " (" + suggestion.rating + "). " + suggestion.reason)
  }
  return lines.join("\n")
}

// A code card's try, for the discuss prompt: what ran, what came of it, and the
// hints shown. A blank's text goes on its own lines when it has several.
function codeTryText(card, code) {
  var predict = card.exercise && card.exercise.kind === "predict"
  var label = predict ? "Case " : "Blank "
  var lines = ["This is a code card (" + (card.exercise ? card.exercise.kind + ", " + card.exercise.lang : "code")
    + "): answered by running it in the app, which also judged it."]
  lines.push(code.gaveUp ? "I gave up, and the app showed the solution:" : "What I typed:")
  code.answers.forEach(function(a, i) {
    var text = a.trim() === "" ? "(empty)" : a
    lines.push(label + (i + 1) + ":" + (text.indexOf("\n") !== -1 ? "\n" + text : " " + text))
  })
  if (!code.gaveUp) lines.push("Last check: " + (code.verdict !== "" ? code.verdict : "not checked yet"))
  if (code.hints.length) {
    lines.push("Hints the app gave me:")
    code.hints.forEach(function(h, i) { lines.push((i + 1) + ". " + h) })
  }
  return lines.join("\n")
}

// Discuss reaches for the flashcard tools at once (update_card, the code-card
// ones), so they load up front instead of behind ToolSearch: `alwaysLoad` on a
// --mcp-config server of the same name overrides the study repo's .mcp.json
// entry (checked 2026-11-06). Ponytail's lazy-dev prompt is switched off for
// the session: a Socratic talk is not a coding task. Both flags come after the
// prompt, since --mcp-config takes any number of values (see headlessArgv).
// shortcut: the server command repeats the study repo's .mcp.json; if that
// changes, change it here too, or move alwaysLoad into that file.
var DISCUSS_FLAGS = [
  "--mcp-config", JSON.stringify({ mcpServers: { "srs": { command: "bin/srs-mcp-server", alwaysLoad: true } } }),
  "--settings", JSON.stringify({ enabledPlugins: { "ponytail@ponytail": false } })
]

function discussArgv(studyDir, card, answer, suggestion, code) {
  return kittyArgv(studyDir, "Omvida · Discuss", [discussPrompt(card, answer, suggestion, code)].concat(DISCUSS_FLAGS))
}

// A skill on a topic: `/study-flashcard` (Add -> Flashcards: suggest fronts,
// pick, create), `/study-walkthrough --write` (Add -> Wiki entry), or
// `/study-walkthrough` (a lapsed card's row on the summary). `context` is where it came from: a wiki
// page or a card.
function skillArgv(studyDir, title, skill, topic, context) {
  var arg = skill + " " + topic.trim()
  if (context) arg += "\n\nContext: " + context
  return kittyArgv(studyDir, title, [arg])
}

// A leech: rewrite (default), or split. /study's leech table, for one card.
function leechPrompt(card, lapses, how) {
  var ask = how === "split"
    ? "Split it: draft the focused cards, create each with create_card and inheritFrom: \"" + card.id + "\" so they keep its schedule, then delete_card the original."
    : "Rewrite it grounded (a concrete scenario front, per /study's staging rule) and save it with update_card (update_code_card for a code card, per references/code-cards.md), which clears the leech flag and resets its lapses."
  return "This flashcard is a leech: " + lapses + " lapses, so the card is fighting me, not the concept. " + ask
    + " Follow /study-flashcard's card content format and size rules. Show me the draft before writing it.\n\n" + cardBlock(card)
}

function leechArgv(studyDir, card, lapses, how) {
  return kittyArgv(studyDir, "Omvida · Fix leech", [leechPrompt(card, lapses, how)])
}

// A headless claude: the prompt right after -p, then the flags. Never the
// prompt last: --allowedTools (and --tools) take any number of values, so a
// prompt after them is read as one more tool, and claude runs with no prompt
// at all ("Input must be provided", Claude Code 2.1.310).
function headlessArgv(prompt, flags) {
  return ["claude", "-p", prompt].concat(flags)
}

// Ctrl+Q: the study repo's /study-card-check on one card, headless
// (CardCheck.qml runs it in the study repo): it judges the card against
// references/card-quality.md and fixes a flawed one unattended, correcting,
// rewriting or splitting it. Sonnet, the model that caught the subtle flaws
// when Sonnet and Haiku were compared (2026-10-30). The tools: what the skill
// reads, the gate's judge it takes the verdict from, the card writes it may
// make, and the wiki and web to check a fact. Its writes still pass the study
// repo's card-quality gate (a hook there).
var CARD_CHECK_TOOLS = [
  "Read", "Glob", "Grep",
  "Bash(bin/card-quality-gate --judge *)", "Bash(bin/card-links-sync)",
  "mcp__srs__get_card", "mcp__srs__find_similar_cards",
  "mcp__srs__update_card", "mcp__srs__create_card", "mcp__srs__delete_card",
  "mcp__srs__update_code_card", "mcp__srs__create_code_card", "mcp__srs__check_code_card",
  "mcp__qmd__query", "mcp__qmd__search", "mcp__qmd__get",
  "WebSearch", "WebFetch"
]

// What the skill reports, so the window can lay it out (CheckSlot.qml) instead
// of showing one line of prose: what became of the card, what the card asked,
// what its back said beyond that, and the cards as they now stand.
var CARD_CHECK_SCHEMA = {
  type: "object",
  properties: {
    outcome: { type: "string", enum: ["no_change", "fixed", "split", "unchanged"] },
    summary: { type: "string" },
    asked: { type: "array", items: { type: "string" } },
    extra: { type: "array", items: { type: "string" } },
    cards: { type: "array", items: {
      type: "object",
      properties: { front: { type: "string" }, back: { type: "string" } },
      required: ["front", "back"],
      additionalProperties: false
    } }
  },
  required: ["outcome", "summary", "asked", "extra", "cards"],
  additionalProperties: false
}

function cardCheckArgv(cardId) {
  return headlessArgv("/study-card-check " + cardId, [
    "--model", "sonnet",
    "--output-format", "json",
    "--json-schema", JSON.stringify(CARD_CHECK_SCHEMA),
    "--allowedTools", CARD_CHECK_TOOLS.join(",")
  ])
}

// claude's json result -> { ok, outcome, text, asked, extra, cards }, or
// { ok: false, text }: why, in its last line, when claude said. The run asks for
// structured output, so one without it was cut short whatever it says of itself.
function parseCardCheck(out) {
  var ev
  try { ev = JSON.parse(String(out).trim()) } catch (e) { return { ok: false, text: "" } }
  if (!ev || typeof ev !== "object") return { ok: false, text: "" }
  var lines = String(ev.result || "").trim().split("\n").filter(function(l) { return l.trim() !== "" })
  var last = lines.length ? lines[lines.length - 1].trim() : ""
  var s = ev.structured_output
  if (ev.is_error || ev.subtype !== "success" || !s || typeof s !== "object") return { ok: false, text: last }
  return { ok: true, outcome: String(s.outcome || ""), text: String(s.summary || last),
           asked: s.asked || [], extra: s.extra || [], cards: s.cards || [] }
}

// Discuss a check's verdict: the verdict itself, and the card as it was, since
// a split has deleted it. The app's Discuss (discussPrompt) is about learning
// the card; this is about whether the check was right.
function checkDiscussPrompt(report) {
  var lines = [
    "Omvida's card quality check (Ctrl+Q, /study-card-check) ran on this flashcard and I want to discuss its verdict with you. "
    + "Don't start by defending it: read .claude/skills/references/card-quality.md, look at the card, and tell me where the check was right and where it may be wrong. "
    + "Don't rate anything. Change a card only after I agree, through update_card (update_code_card for a code card) or create_card with inheritFrom as the reference says.",
    "",
    "The card as it was when checked:",
    cardBlock(report.card),
    "",
    "The check: " + (report.outcome ? report.outcome + ". " : "") + report.text
  ]
  if (report.asked.length) lines.push("It counted these as asked: " + report.asked.join("; "))
  if (report.extra.length) lines.push("It counted these as extra in the back: " + report.extra.join("; "))
  if (report.cards.length) {
    lines.push("", "The card(s) now:")
    report.cards.forEach(function(c) { lines.push("Front: " + Format.htmlToText(c.front), "Back: " + Format.htmlToText(c.back)) })
  }
  return lines.join("\n")
}

function checkDiscussArgv(studyDir, report) {
  return kittyArgv(studyDir, "Omvida · Card check", [checkDiscussPrompt(report)])
}

// Fix noted cards: one Claude Code session for them, through the study repo's
// /study-fix-notes skill. A note is what the developer wrote about a card
// mid-study (Ctrl+N, NoteDialog.qml) so the session could go on: an edit to
// make, something to understand better, anything. The skill owns how each is
// handled and resolves it (resolve_card_note) once done, which takes it off
// the app's lists; it reads the notes itself (list_card_notes), so the app
// passes only which cards, and a session started without the app runs the
// same flow. One session, not one per card: the point of noting is to deal
// with them together, later. `ids` null or empty is every open note.
function fixNotesArgv(studyDir, ids) {
  return kittyArgv(studyDir, "Omvida · Fix noted cards", ["/study-fix-notes" + (ids && ids.length ? " " + ids.join(" ") : "")])
}

// An explorable (an interactive claude.ai page /study-walkthrough built for a
// wiki page) as a web app window: Omarchy's launcher opens it chrome-less in
// the default Chromium-family browser, where the developer is signed in to
// claude.ai. Not inside Omvida: Quickshell crashes loading Qt WebEngine
// (Chromium needs an argv[0] it does not pass). Qt.openUrlExternally would
// work too, but lands as one more tab in a browser window.
function exploreArgv(url) {
  return ["omarchy-launch-webapp", url]
}

// "Explore this": omdialog (Omvida's sibling, a terminal dialog) in kitty,
// opened on a topic; it keeps the notebook under the study repo's explore/
// folder. Not through Claude Code: omdialog talks to the model itself.
// `--explore=TOPIC` as one argument, so a topic that starts with "-" (a card
// front can) is never read as an option.
function exploreTopicArgv(studyDir, topic) {
  return ["kitty", "--directory", studyDir, "--title", "Omvida · Explore", "--class", "omdialog",
          "omdialog", "--explore=" + exploreTopic(topic)]
}

// A card front or page title as a short topic: tags and whitespace gone, cut
// at a word before 80 characters.
function exploreTopic(text) {
  var t = Format.htmlToText(text || "").replace(/\s+/g, " ").trim()
  if (t.length <= 80) return t
  var cut = t.slice(0, 80)
  var sp = cut.lastIndexOf(" ")
  return (sp > 40 ? cut.slice(0, sp) : cut).trim()
}

// Resume an Ask session interactively.
function resumeArgv(studyDir, sessionId) {
  return kittyArgv(studyDir, "Omvida · Ask", ["--resume", sessionId])
}

// The tools a headless Ask may use without a prompt: read-only lookups, and
// appending its Query entry to today's log. Nothing else: no Bash, no edits
// outside logs/. Read, Glob and Grep are deliberately NOT listed: a bare name
// allows them on any path, and a fetched page with injected instructions could
// then read a private file and send it out through a WebFetch URL. Without a
// rule they still run inside the working directory (the study repo) with no
// prompt, and outside it they would prompt, which a headless run denies
// (checked with Claude Code 2.1.322: ./in.txt read, a file outside refused).
// A path-scoped Read(...) allow would not help: Glob(path) and Grep(path)
// rules never match, only Read(path) does, and the default already covers it.
var ASK_TOOLS = [
  "mcp__qmd__query", "mcp__qmd__search", "mcp__qmd__get",
  "mcp__srs__search_cards", "mcp__srs__get_card",
  "WebSearch", "WebFetch",
  "Edit(logs/**)", "Write(logs/**)"
]

var ASK_SYSTEM = "You are answering a question typed into Omvida, a study app, as a one-shot run. "
  + "Follow the Query Protocol in AGENTS.md, adapted to a run with no follow-up turn: "
  + "1) Start with the answer from memory, concise, in markdown. Do not call any tool before this first answer. "
  + "2) Then do the lookups yourself rather than in a subagent: mcp__qmd__query (rerank false) and mcp__srs__search_cards with the question, and verify the answer against the web (WebSearch, then WebFetch on the most authoritative result when there is a specific claim to check). "
  + "3) Append the `## Query N (HH:MM)` entry to today's logs/<MM>/<YYYY-MM-DD>.md as AGENTS.md describes. "
  + "4) End with a section headed `**Saved knowledge**`: wiki pages as [[folder/slug]], card ids, and the web check verdict (confirms, contradicts, refines or inconclusive) with the URL. If the web or the wiki contradicts your first answer, say so plainly there and give the correction. "
  + "Never narrate tool calls, and never print file contents or JSON."

function askArgv(question) {
  return headlessArgv(question, [
    "--output-format", "stream-json", "--verbose", "--include-partial-messages",
    "--model", "sonnet",
    "--append-system-prompt", ASK_SYSTEM,
    "--allowedTools", ASK_TOOLS.join(",")
  ])
}

// One stream-json line -> { text?, sessionId?, done?, error? }. Text comes as
// partial deltas; tool use is ignored (the Query Protocol says not to narrate
// it). Unknown lines yield {}.
function parseAskLine(line) {
  var ev
  try { ev = JSON.parse(line) } catch (e) { return {} }
  if (!ev || typeof ev !== "object") return {}
  if (ev.type === "system" && ev.subtype === "init") return { sessionId: ev.session_id }
  if (ev.type === "stream_event" && ev.event && ev.event.type === "content_block_delta"
      && ev.event.delta && ev.event.delta.type === "text_delta") {
    return { text: ev.event.delta.text }
  }
  // A new assistant text block after tool calls: start it on a fresh paragraph.
  if (ev.type === "stream_event" && ev.event && ev.event.type === "content_block_start"
      && ev.event.content_block && ev.event.content_block.type === "text") {
    return { blockStart: true }
  }
  if (ev.type === "stream_event" && ev.event && ev.event.type === "content_block_start"
      && ev.event.content_block && ev.event.content_block.type === "tool_use") {
    return { tool: ev.event.content_block.name }
  }
  if (ev.type === "result") {
    return ev.is_error ? { done: true, error: String(ev.result || ev.subtype || "failed") } : { done: true, sessionId: ev.session_id }
  }
  return {}
}

// What a tool call is doing, in a few words, for the Ask panel's status line.
function toolLabel(name) {
  if (!name) return ""
  if (name.indexOf("qmd") !== -1) return "searching the wiki"
  if (name.indexOf("flashcard") !== -1) return "searching the cards"
  if (name === "WebSearch" || name === "WebFetch") return "checking the web"
  if (name === "Edit" || name === "Write") return "logging the query"
  return "looking things up"
}
