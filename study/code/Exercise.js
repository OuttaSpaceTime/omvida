.pragma library
.import "../../core/Format.js" as Format

// A code card's parts as lines to draw, and its results as words. Pure, so
// tests/unit pins them. What a result means (pass, wrong, the rating it writes)
// is the deck server's (agentic-spaced-repetition's exercises.ts): this only says it.

// The server's parts, cut at newlines into lines of pieces:
//   { text, segment }      code; `segment` numbers it among all the code, for
//                          its highlighted html (segments() gives the list)
//   { blank, multiline }   a blank
// A multi-line blank takes a line of its own, being a block to write in. The
// indentation a card has before one (`  {{c1::body`) is the block's first line's:
// the block shows it (shownAnswers), and it is no piece of code here.
function lines(parts) {
  var out = [[]]
  var segment = 0
  for (let i = 0; i < parts.length; i++) {
    let part = parts[i]
    if (part.text === undefined) {
      if (part.multiline && out[out.length - 1].length > 0) out.push([])
      out[out.length - 1].push({ blank: part.blank, multiline: !!part.multiline })
      if (part.multiline) out.push([])
      continue
    }
    let lead = i + 1 < parts.length ? blockLead(parts, i + 1) : ""
    let pieces = part.text.slice(0, part.text.length - lead.length).split("\n")
    for (let j = 0; j < pieces.length; j++) {
      if (j > 0) out.push([])
      if (pieces[j] !== "") out[out.length - 1].push({ text: pieces[j], segment: segment++ })
    }
  }
  // Blocks and newlines both end a line, which leaves an empty one after a block.
  return out.filter(function(line, i) {
    return line.length > 0 || (i > 0 && i < out.length - 1 && !isBlock(out[i - 1]))
  })
}

function isBlock(line) { return line.length === 1 && !!line[0].multiline }

// The code runs in `lines`, by segment number, to be highlighted.
function segments(parts) {
  var all = []
  lines(parts).forEach(function(line) {
    line.forEach(function(piece) { if (piece.text !== undefined) all[piece.segment] = piece.text })
  })
  return all
}

// The same runs with the answers among them, in reading order, to be highlighted:
// a blank in a page's `<style>` is only CSS there. `at` says which run each
// blank's is. A prediction's answers are in no code, and are runs of their own.
function answerRuns(parts, answers) {
  var runs = []
  var at = []
  lines(parts).forEach(function(line) {
    line.forEach(function(piece) {
      if (piece.text === undefined) at[piece.blank] = runs.length
      runs.push(piece.text !== undefined ? piece.text : answers[piece.blank] || "")
    })
  })
  if (at.length > 0) return { segments: runs, at: at }
  return { segments: answers, at: answers.map(function(_, i) { return i }) }
}

// ---- a block's first line ------------------------------------------------------
// A card may write a block's blank after its indentation (`    {{c1::a\n    b}}`),
// so the solution's first line comes without it and the others with theirs. The
// block on screen is whole lines, so it goes on when an answer is shown and off
// when one is sent: the server puts the answer after the indentation it has, and
// twice of it is a syntax error in Python.

// The indentation in the code before this part; "" unless it is a block's.
function blockLead(parts, i) {
  if (!parts[i].multiline || i === 0 || parts[i - 1].text === undefined) return ""
  var before = parts[i - 1].text
  var line = lastLine(before)
  // With no newline in it, it starts a line only when nothing comes before it.
  return /^[ \t]*$/.test(line) && (i === 1 || before.indexOf("\n") !== -1) ? line : ""
}

function mapBlocks(parts, answers, change) {
  var out = answers.slice()
  parts.forEach(function(part, i) {
    if (part.multiline) out[part.blank] = change(out[part.blank] || "", blockLead(parts, i))
  })
  return out
}

function shownAnswers(parts, answers) {
  return mapBlocks(parts, answers, function(answer, lead) { return lead + answer })
}

// A block moved further out than the card has it goes back in whole, as its first
// line can't help doing: that line alone would be a Python error in a right answer,
// or a pass for a block that looks wrong. A blank first line says nothing of where
// the rest belongs.
function sentAnswers(parts, answers) {
  return mapBlocks(parts, answers, function(answer, lead) {
    var n = 0
    while (n < lead.length && answer[n] === lead[n]) n++
    var rest = answer.slice(n)
    if (n === lead.length || rest.split("\n")[0].trim() === "") return rest
    return rest.replace(/\n(?=[^\n]*\S)/g, function() { return "\n" + lead.slice(n) })
  })
}

// ---- colour while typing -------------------------------------------------------
// The highlighter answers a moment after each key. Plain until then, the code
// would flicker at every letter, so the last answer is carried over: what is the
// same at both ends keeps its colours, and what is new takes the colour of the
// letter before it, being mostly the next letter of the same word.

// Highlighted html as one { cls, html } per character.
function cells(html) {
  var out = []
  var cls = ""
  var token = /<span class="([^"]*)">|<\/span>|(&#?\w+;|[^<&])/g
  for (let m = token.exec(html); m !== null; m = token.exec(html)) {
    if (m[2] !== undefined) out.push({ cls: cls, html: m[2] })
    else cls = m[1] || ""
  }
  return out
}

function recolour(html, was, now) {
  var old = cells(html)
  if (old.length !== was.length) return Format.escapeHtml(now)
  var start = 0
  var most = Math.min(was.length, now.length)
  while (start < most && was[start] === now[start]) start++
  var end = 0
  while (end < most - start && was[was.length - 1 - end] === now[now.length - 1 - end]) end++
  var cls = start > 0 ? old[start - 1].cls : ""
  var fresh = now.slice(start, now.length - end).split("").map(function(c) { return { cls: cls, html: Format.escapeHtml(c) } })
  var out = ""
  var open = ""
  old.slice(0, start).concat(fresh, old.slice(old.length - end)).forEach(function(cell) {
    if (cell.cls !== open) {
      if (open !== "") out += "</span>"
      if (cell.cls !== "") out += "<span class=\"" + cell.cls + "\">"
      open = cell.cls
    }
    out += cell.html
  })
  return out + (open !== "" ? "</span>" : "")
}

// ---- indenting a block ---------------------------------------------------------
// Two spaces, as the cards' Ruby is written. Pure text, no parser: it reads one
// line at a time, enough to be right on the bodies a card asks for, and a line it
// gets wrong costs a backspace. Of the languages, only Python reads the indentation.
var INDENT = "  "

// Tabs too, for a card written with them: Enter keeps what the line has.
function leading(line) { return line.match(/^[ \t]*/)[0] }

function lastLine(text) { return text.slice(text.lastIndexOf("\n") + 1) }

// The line opens a body: the next line goes one further in.
function opens(line) {
  var code = line.replace(/\s#.*$/, "").trim()
  if (/\bend$/.test(code)) return false   // `def f; 1; end` is whole
  return /^(def|class|module|if|unless|while|until|for|case|begin|else|elsif|when|rescue|ensure)\b/.test(code)
    || /\bdo(\s*\|[^|]*\|)?$/.test(code)
    || /[{(\[](\s*\|[^|]*\|)?$/.test(code)
}

// The line starts by closing one: it belongs one further out than its body.
function closes(line) {
  return /^(end\b|else\b|elsif\b|when\b|rescue\b|ensure\b|[})\]])/.test(line.trim())
}

// What an empty block starts with: where a line after the code before it goes,
// so a method's body is indented from the first key.
function bodyIndent(textBefore) {
  var line = lastLine(textBefore.replace(/\n$/, ""))
  return leading(line) + (opens(line) ? INDENT : "")
}

// One answer per blank to start from: a block's indentation, else nothing.
function startAnswers(parts, count) {
  var out = []
  for (let i = 0; i < count; i++) out.push("")
  parts.forEach(function(part, i) {
    if (part.multiline) out[part.blank] = blockLead(parts, i) || bodyIndent(i > 0 && parts[i - 1].text ? parts[i - 1].text : "")
  })
  return out
}

// Enter in a block, given the text before the cursor. `insert` is the newline and
// the next line's indentation. `dedent` is how many spaces come off the line being
// left, when it closes a body and still has that body's indentation (the `end`
// typed where Enter had put the cursor); none when it was already moved out by hand.
function enterEdit(before) {
  var line = lastLine(before)
  var dedent = 0
  var above = before.slice(0, Math.max(before.length - line.length - 1, 0))
  if (closes(line) && before.length > line.length) {
    let prev = lastLine(above)
    let wanted = Math.max(leading(prev).length - (opens(prev) ? 0 : INDENT.length), 0)
    dedent = Math.max(leading(line).length - wanted, 0)
  }
  var kept = leading(line).slice(dedent)
  return { dedent: dedent, insert: "\n" + kept + (opens(line) ? INDENT : "") }
}

// How many characters Backspace takes: within a line's indentation, back to the
// last stop, so what Enter put there comes off in one press.
function backspaceCount(before) {
  var line = lastLine(before)
  if (line === "" || line.trim() !== "") return 1
  return ((line.length - 1) % INDENT.length) + 1
}

// The spaces Tab adds at this column, to the next stop.
function tabSpaces(before) {
  return INDENT.slice(lastLine(before).length % INDENT.length)
}

// How many spaces (or one tab) Shift+Tab takes off the start of the line.
function outdentCount(before, after) {
  var line = lastLine(before) + after.split("\n")[0]
  return line[0] === "\t" ? 1 : Math.min(leading(line).length, INDENT.length)
}

function matched(result) {
  return result.cases.filter(function(c) { return c.pass }).length
}

// One line on a result.
function verdict(result) {
  if (!result) return ""
  switch (result.status) {
  case "pass": return "matches"
  case "wrong": return result.cases.length > 1
    ? matched(result) + " of " + result.cases.length + " match"
    : "doesn't match"
  case "error": return "error"
  case "timeout": return "stopped"
  case "unavailable": return "can't run"
  case "incomplete": return "fill in the blanks"
  }
  return ""
}

// The line under a prediction's prompts: what it may answer besides a value,
// "a value, or error" or "a value, error or type error". Empty where there is
// nothing besides (a fill, or a server too old to say).
function outcomesNote(exercise) {
  var words = exercise && exercise.outcomes ? exercise.outcomes : []
  if (words.length === 0) return ""
  if (words.length === 1) return "a value, or " + words[0]
  return "a value, " + words.slice(0, -1).join(", ") + " or " + words[words.length - 1]
}

// What stopped the run before any case: a syntax error, an `exit`. An error
// raised in a case is that case's output, and shown there.
function errorText(result) {
  return result && result.error ? result.error : ""
}

// The run's printed output and warnings. Warnings never fail a card, but stay
// on show, as a real run would have them.
function printed(result) {
  if (!result) return ""
  var out = result.output || ""
  if (result.stderr) out += (out !== "" && !out.endsWith("\n") ? "\n" : "") + result.stderr
  return out.replace(/\n$/, "")
}
