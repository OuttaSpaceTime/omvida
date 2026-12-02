.pragma library

// Small formatters shared by the screens. Pure; tests/unit/tst_format.qml.

function plural(n, one) {
  return n + " " + (n === 1 ? one : one + "s")
}

function pct(x) {
  return x === null || x === undefined || isNaN(x) ? "–" : Math.round(x * 100) + "%"
}

function pad(n) { return (n < 10 ? "0" : "") + n }

// YYYY-MM-DD in local time.
function dayKey(d) {
  return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate())
}

var RATING_NAMES = ["", "Again", "Hard", "Good", "Easy"]
function ratingName(n) { return RATING_NAMES[n] || "" }

// A rating key's interval, Anki's short form ("10m", "3d", "1.5mo", "2y"),
// from one of nextCard's schedules. An intra-day step is counted from
// `servedAt`, when the server worked it out, not from now: the minutes would
// otherwise shrink while the card sits revealed. Days come from the server's
// interval as given; a month is 30 days and a year 365, for display only.
function intervalLabel(schedule, servedAt) {
  if (!schedule) return ""
  if (schedule.intraDay) {
    var mins = Math.round((new Date(schedule.due).getTime() - servedAt) / 60000)
    if (mins < 1) return "<1m"
    return mins < 60 ? mins + "m" : Math.round(mins / 60) + "h"
  }
  var days = Math.max(1, Math.round(schedule.interval))
  if (days < 30) return days + "d"
  if (days < 365) return oneDecimal(days / 30) + "mo"
  return oneDecimal(days / 365) + "y"
}

function oneDecimal(x) {
  return String(Math.round(x * 10) / 10)
}

// "3/12": where the session is, for the status line, which shows the deck
// and a repeat as segments of their own. From nextCard's own position and
// total, never counted here: the server already accounts for re-queues,
// skips and deletes. "" when the server gives none.
function position(next) {
  if (!next || !next.card) return ""
  if (next.position === null || next.position === undefined || next.total === null || next.total === undefined) return ""
  return next.position + "/" + next.total
}

// Text from elsewhere (Claude's reason) set inside StyledText.
function escapeHtml(s) {
  return String(s === null || s === undefined ? "" : s)
    .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;")
}

// Card HTML to one line of plain text (lists, search rows, prompts).
// Line and block ends become spaces, so "a</li><li>b" stays two words. A
// card tile draws this, not the HTML (CardTile.qml says why).
function stripHtml(html) {
  return decodeEntities(String(html || "")
    .replace(/<br\s*\/?>|<\/(p|div|li|pre|tr|h[1-6])>/gi, " ")
    .replace(/<[^>]*>/g, ""))
    .replace(/\s+/g, " ").trim()
}

// Card HTML to text with line breaks kept, for a prompt Claude reads.
function htmlToText(html) {
  return decodeEntities(String(html || "")
    .replace(/<br\s*\/?>/gi, "\n")
    .replace(/<\/(p|li|pre|div)>/gi, "\n")
    .replace(/<li>/gi, "- ")
    .replace(/<[^>]*>/g, ""))
    .replace(/\n{3,}/g, "\n\n").trim()
}

// The entities card HTML uses, once the tags are gone, shared by both of the
// above so they cannot drift apart. &amp; goes last, so "&amp;lt;" stays the
// literal text "&lt;".
function decodeEntities(s) {
  return s
    .replace(/&nbsp;/g, " ").replace(/&lt;/g, "<").replace(/&gt;/g, ">")
    .replace(/&quot;/g, "\"").replace(/&#39;|&apos;/g, "'")
    .replace(/&#(\d+);/g, function(m, n) { return String.fromCodePoint(parseInt(n, 10)) })
    .replace(/&#x([0-9a-f]+);/gi, function(m, n) { return String.fromCodePoint(parseInt(n, 16)) })
    .replace(/&amp;/g, "&")
}

// A link the browser should open: an outside http(s) URL, and nothing else
// (no file:, no desktop handler). Navigator.followLink and CardFace both ask this.
function isExternalUrl(href) {
  return /^https?:/.test(String(href || ""))
}

// Minutes from ms, for the honest-duration rule: measured from the first card
// shown to the last rating submitted, never from when the session was opened.
function minutesBetween(startMs, endMs) {
  if (!startMs || !endMs || endMs < startMs) return null
  return (endMs - startMs) / 60000
}

// /study's honest duration, as its log template writes it: under two hours
// plainly, longer marked as with breaks. Used on screen and in the log.
function durationText(minutes) {
  if (minutes === null || minutes === undefined) return ""
  if (minutes < 120) return Math.max(1, Math.round(minutes)) + " min"
  var h = Math.floor(Math.round(minutes) / 60), m = Math.round(minutes) % 60
  return h + "h" + (m < 10 ? "0" : "") + m + "m (with breaks)"
}

// The calibration line /study writes: verdict verbatim, retention as given.
function calibrationLine(c) {
  if (!c) return ""
  var s = c.verdict
  if (c.marginal) s += ", marginal"
  if (c.true_retention !== null && c.true_retention !== undefined) s += " (true retention " + pct(c.true_retention) + ")"
  return s
}

// The calibration verdict as the app shows it beside a figure: verbatim,
// marginal said after it. The bar has its own copy (bar/Model.js, a plugin
// that cannot import this file).
function verdictText(c) {
  return c ? c.verdict + (c.marginal ? " (marginal)" : "") : ""
}

// Calendar days from the local day `day` (YYYY-MM-DD) to now's.
function daysBefore(day, now) {
  return Math.round((new Date(dayKey(now || new Date()) + "T00:00:00") - new Date(day + "T00:00:00")) / 86400000)
}

// How long ago an ISO day was, for list rows ("today", "3d ago", the date).
function ago(day, now) {
  if (!day) return ""
  var d = daysBefore(day, now)
  if (d === 0) return "today"
  if (d === 1) return "yesterday"
  if (d > 1 && d < 14) return d + "d ago"
  return day
}

// A session summary's headline: "24 cards (3 new, +4 repeats) in 25 min",
// each figure in the brackets only when it is not zero. New cards are among
// the cards, so they read as a share of them; repeats come on top, hence the +.
function sessionHeadline(s) {
  var aside = []
  if (s.newCards > 0) aside.push(s.newCards + " new")
  if (s.repeats > 0) aside.push("+" + s.repeats + " repeats")
  return plural(s.cards, "card") + (aside.length ? " (" + aside.join(", ") + ")" : "")
    + (s.minutes !== null && s.minutes !== undefined ? " in " + durationText(s.minutes) : "")
}

// When a session started, for Home's list: "today 14:05", "yesterday 09:12",
// a weekday within the week ("Mon 18:40"), else the day ("2026-09-28").
var WEEKDAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
function sessionWhen(iso, now) {
  if (!iso) return ""
  var d = new Date(iso)
  var time = pad(d.getHours()) + ":" + pad(d.getMinutes())
  var day = dayKey(d), days = daysBefore(day, now)
  if (days === 0) return "today " + time
  if (days === 1) return "yesterday " + time
  if (days > 1 && days < 7) return WEEKDAYS[d.getDay()] + " " + time
  return day
}

// A card check's headline (CardCheck.qml's report, CheckSlot.qml draws it).
function checkHeadline(report) {
  if (report.state === "running") return "Checking this card…"
  if (report.state === "failed") return "The check failed"
  switch (report.outcome) {
  case "no_change": return "Sound, no change"
  case "fixed": return "Fixed"
  case "split": return "Split into " + report.cards.length + " cards"
  case "unchanged": return "Flawed, not fixed"
  }
  return ""
}
