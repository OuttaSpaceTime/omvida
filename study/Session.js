.pragma library
.import "../core/Format.js" as Format

// One study session's own record: what was shown and rated, kept by the app
// because the server only stores counts. It feeds the summary screen, the
// related-pages offer and the session log entry. Pure: every function
// returns a new record, never edits the one it was given.

function empty() {
  return {
    firstShownMs: 0, lastRatedMs: 0,
    reviews: [],      // { cardId, front, tags, rating, suggested, repeat, isNew, ratedMs }
    leeches: [],      // "front (N lapses) -> action"
    wikiExplored: []
  }
}

// A new record: `rec` with `changes` laid over it.
function patch(rec, changes) { return Object.assign({}, rec, changes) }

function shown(rec, nowMs) {
  return rec.firstShownMs ? rec : patch(rec, { firstShownMs: nowMs })
}

// `card` is the card as it was shown, so its state is the one before this
// rating: "new" is a card seen for the first time, as the deck server counts
// a session's newCards.
function rated(rec, card, rating, suggested, repeat, nowMs) {
  var review = {
    cardId: card.id, front: Format.stripHtml(card.front), tags: card.tags || [],
    rating: rating, suggested: suggested || 0, repeat: !!repeat, isNew: card.state === "new", ratedMs: nowMs
  }
  return patch(rec, { reviews: rec.reviews.concat([review]), lastRatedMs: nowMs })
}

// The last rating taken back (Ctrl+Z). `leechCount` is how many leech lines the
// record had when it was given: a leech dealt with since comes up again, so its
// line goes too. Pages explored stay: they were read all the same.
function unrated(rec, leechCount) {
  var reviews = rec.reviews.slice(0, -1)
  return patch(rec, {
    reviews: reviews,
    leeches: rec.leeches.slice(0, leechCount),
    lastRatedMs: reviews.length ? reviews[reviews.length - 1].ratedMs : 0
  })
}

function leech(rec, card, lapses, what) {
  var line = "\"" + shorten(Format.stripHtml(card.front), 60) + "\" (" + lapses + " lapses) → " + what
  return patch(rec, { leeches: rec.leeches.concat([line]) })
}

function explored(rec, path) {
  return rec.wikiExplored.indexOf(path) !== -1 ? rec : patch(rec, { wikiExplored: rec.wikiExplored.concat([path]) })
}

// A past session's record, from the deck server's `sessions` (every review
// in its window), so Home can show its summary as the end of a session does.
// The server keeps no suggested rating or leech decision, so those stay
// empty; a card rated again in the window is a repeat, as it was live. Its
// reviews carry no card state either: the session's own newCards stands in
// for the count (SessionScreen, HomeScreen).
function fromPast(session) {
  var seen = {}
  var reviews = session.reviews.map(function(r) {
    var repeat = !!seen[r.cardId]
    seen[r.cardId] = true
    return { cardId: r.cardId, front: Format.stripHtml(r.front), tags: r.tags || [], rating: r.rating,
             suggested: 0, repeat: repeat, isNew: false, ratedMs: Date.parse(r.reviewedAt) }
  })
  return patch(empty(), {
    reviews: reviews,
    firstShownMs: Date.parse(session.startTime),
    lastRatedMs: reviews.length ? reviews[reviews.length - 1].ratedMs : 0
  })
}

function shorten(s, n) { return s.length > n ? s.slice(0, n - 1) + "…" : s }

// Unique cards (and how many of them were new), repeats, accuracy (Good or
// Easy share), lapses, overrides.
function summary(rec) {
  var unique = {}, newCards = 0, repeats = 0, good = 0, overrides = 0, lapses = [], lapsedIds = {}
  rec.reviews.forEach(function(rv) {
    if (rv.repeat) repeats++
    else {
      unique[rv.cardId] = true
      if (rv.isNew) newCards++
    }
    if (rv.rating >= 3) good++
    if (rv.suggested && rv.suggested !== rv.rating) overrides++
    if (rv.rating === 1 && !lapsedIds[rv.cardId]) {
      lapsedIds[rv.cardId] = true
      lapses.push(shorten(rv.front, 60))
    }
  })
  var n = rec.reviews.length
  return {
    cards: Object.keys(unique).length,
    newCards: newCards,
    repeats: repeats,
    reviews: n,
    accuracy: n ? good / n : null,
    lapses: lapses,
    overrides: overrides,
    minutes: Format.minutesBetween(rec.firstShownMs, rec.lastRatedMs)
  }
}

// What the related-pages ranking needs: each card once, lapsed if any of its
// ratings was Again.
function studiedCards(rec) {
  var byId = {}, order = []
  rec.reviews.forEach(function(rv) {
    if (!byId[rv.cardId]) { byId[rv.cardId] = { id: rv.cardId, tags: rv.tags, lapsed: false }; order.push(rv.cardId) }
    if (rv.rating === 1) byId[rv.cardId].lapsed = true
  })
  return order.map(function(id) { return byId[id] })
}

// Each card a session rated, once, in the order it came up, with every
// rating it was given there: the session page's list (SessionScreen).
function ratedCards(rec) {
  var byId = {}, order = []
  rec.reviews.forEach(function(rv) {
    if (!byId[rv.cardId]) {
      byId[rv.cardId] = { id: rv.cardId, front: rv.front, ratings: [] }
      order.push(byId[rv.cardId])
    }
    byId[rv.cardId].ratings.push(rv.rating)
  })
  return order
}

// The session log entry the wiki service writes (logs.py format_entry).
function logEntry(rec, calibration) {
  var s = summary(rec)
  return {
    cardsReviewed: s.cards,
    repeats: s.repeats,
    accuracy: s.accuracy,
    calibration: Format.calibrationLine(calibration),
    lapses: s.lapses,
    leeches: rec.leeches,
    overrides: s.overrides,
    duration: Format.durationText(s.minutes),
    wikiExplored: rec.wikiExplored
  }
}
