#!/usr/bin/env python3
"""Fill an empty deck database (agentic-spaced-repetition's schema) with the fixture cards.

    tests/fixtures/seed_deck.py <master.db>
    tests/fixtures/seed_deck.py <master.db> --notes

Run by tests/fixtures/make-deck.sh after a agentic-spaced-repetition start (its CLI's
`overview`) has created the tables. Datetimes are ISO text with +00:00, the format agentic-spaced-repetition writes
today. The card ids match the fixture wiki's flashcard_ids, so related pages
and per-page cards line up. Nothing here comes from the real deck.

Due now: three review cards (pressure ok). One new card. A suspended card.
A week of review history, so the overview has something to draw.

--notes adds, to a deck already seeded, what Study and a /study chat leave
behind for Home's past sessions and the Cards "noted" filter: a session an
hour and a half ago that lapsed two cards and noted one, and a second note
since. The app tests (tst_notes) and the shots (bin/shot -a notes) both use
it, so the rows are written in one place. INSERT OR REPLACE: a test file may
run it again on its deck.
"""

import json
import sqlite3
import sys
from datetime import UTC, datetime, timedelta

now = datetime.now(UTC)


def iso(d):
    return d.isoformat(timespec="milliseconds")


db = sqlite3.connect(sys.argv[1])

if sys.argv[2:] == ["--pre"]:
    # Every card's front a question over a Ruby <pre> block, tagged ruby, for
    # `bin/shot -a precode`: CardFace draws it as highlighted code, not rich text.
    front = ("Why is this not a DRY violation, even though the two bodies are identical?<br><pre><code>"
             "def validate_age(value)\n  validate_type(value, :integer)\n  validate_min_integer(value, 0)\nend\n\n"
             "def validate_quantity(value)\n  validate_type(value, :integer)\n  validate_min_integer(value, 0)\nend"
             "</code></pre>")
    db.execute("UPDATE Card SET front = ?, tags = 'dry,ruby'", (front,))
    db.commit()
    sys.exit(0)

if sys.argv[2:] == ["--code"]:
    # Code cards, due before anything else, with every other card suspended, so
    # a session is only these: a prediction, a fill with two cases, a block to
    # write and a page. tst_code and the shots (bin/shot -a code) both use it. exercises.ts
    # says what the fields are, and writes front and back; here they are short.
    code_cards = [
        ("fixturecode01", "What does <code>each</code> hand back?", {
            "kind": "predict", "lang": "ruby", "brief": "What does <code>each</code> hand back?",
            "source": "r = [1, 2].each { |x| x * 2 }\nputs \"ran\"",
            "cases": [{"expr": "r", "goal": "[1, 2]"}],
            "explain": "<code>each</code> returns its receiver.",
        }),
        ("fixturecode02", "Keep the even numbers, squared.", {
            "kind": "fill", "lang": "ruby", "brief": "Keep the even numbers, squared.",
            "source": "def even_squares(list)\n  list.select(&:even?).{{c1::map}} { |n| n * n }\nend\nputs \"loaded\"",
            "cases": [{"expr": "even_squares([1, 2])", "goal": "[4]"}, {"expr": "even_squares([3])", "goal": "[]"}],
            "explain": "<code>select</code> narrows, <code>map</code> transforms.",
        }),
        ("fixturecode03", "Write the method body.", {
            "kind": "compose", "lang": "ruby", "brief": "Double a number.",
            "source": "def double(n)\n{{c1::  n * 2\n}}end",
            "cases": [{"expr": "double(2)", "goal": "4"}],
            "explain": "A method returns its last expression.",
        }),
        ("fixturecode04", "Push the boxes to the row's two ends.", {
            "kind": "fill", "lang": "html", "brief": "Push the boxes to the row's two ends.",
            "source": "<style>\n  .row { display: flex; width: 300px; {{c1::justify-content: space-between}}; }\n"
                      "  .row div { width: 50px; height: 50px; background: teal; }\n</style>\n"
                      "<div class=\"row\">\n  <div></div>\n  <div id=\"last\"></div>\n</div>",
            "cases": [{"expr": "box('#last').x - box('.row').x", "goal": "250"}],
            "explain": "<code>space-between</code> puts the free space between the items.",
        }),
    ]
    db.execute("UPDATE Card SET suspended = 1")
    stamp = iso(now - timedelta(days=30))
    for offset, (cid, front, exercise) in enumerate(code_cards):
        db.execute(
            "INSERT OR REPLACE INTO Card (id, deckId, front, back, tags, type, exercise, due, stability, difficulty,"
            " reps, lapses, state, lastReview, interval, suspended, createdAt, updatedAt)"
            " VALUES (?,'deckweb',?,?,'ruby','guided',?,?,5,5,3,0,2,?,5,0,?,?)",
            (cid, front, exercise["explain"], json.dumps(exercise),
             iso(now - timedelta(days=30 - offset)), stamp, stamp, stamp))
    db.commit()
    sys.exit(0)

if sys.argv[2:] == ["--notes"]:
    def ago(minutes):
        return iso(now - timedelta(minutes=minutes))

    db.execute(
        "INSERT OR REPLACE INTO StudySession (id, startTime, endTime, cardsReviewed, newCards, accuracy)"
        " VALUES ('fixturesession', ?, ?, 4, 1, 0.5)", (ago(90), ago(70)))
    # Two lapses among the session's reviews, and fixturecard0003 again later
    # (a repeat), so its summary on Home has every figure.
    for rid, cid, rating, minutes in [("fixturelapse0", "fixturecard0003", 1, 85), ("fixturelapse1", "fixturecard0002", 1, 84),
                                      ("fixturegood0", "fixturecard0001", 3, 83), ("fixturegood1", "fixturecard0003", 3, 76)]:
        db.execute(
            "INSERT OR REPLACE INTO Review (id, cardId, rating, stability, difficulty, elapsedDays, reviewedAt)"
            " VALUES (?, ?, ?, 1, 5, 1, ?)", (rid, cid, rating, ago(minutes)))
    for cid, body, minutes in [("fixturecard0001", "**Reword**: say what the 60 counts from", 80),
                               ("fixturecard0004", "Why is the port part of it?", 30)]:
        db.execute("INSERT OR REPLACE INTO CardNote (cardId, body, createdAt, updatedAt) VALUES (?, ?, ?, ?)",
                   (cid, body, ago(minutes), ago(minutes)))
    db.commit()
    sys.exit(0)

db.execute("INSERT INTO Deck (id, name, createdAt) VALUES ('deckweb', 'Web', ?)", (iso(now - timedelta(days=60)),))

cards = [
    # id, front, back, tags, state, due offset (days), stability, interval, lapses, suspended
    ("fixturecard0001", "What does <code>Cache-Control: max-age=60</code> tell a browser?",
     "The response is fresh for 60 seconds and can be reused without asking the server.", "http,web", 2, -1, 5.0, 5, 0, 0),
    ("fixturecard0002", "Which request header carries an ETag back to the server?",
     "<code>If-None-Match</code>. The server answers 304 if the ETag still matches.", "http,web", 2, -2, 4.0, 4, 1, 0),
    ("fixturecard0003", "A form on evil.com posts to bank.com/transfer. Why does the request carry the victim's session?",
     "The browser attaches bank.com's cookies to every request to bank.com, whichever page sent it.", "security,web", 2, -1, 6.0, 6, 0, 0),
    ("fixturecard0004", "What three parts make up an origin?",
     "Scheme, host and port.", "security", 0, 0, 0.0, 0, 0, 0),
    ("fixturecard0005", "What does HSTS stop?",
     "Downgrade to plain HTTP: the browser only uses HTTPS for the host.", "security", 2, 9, 20.0, 20, 0, 1),
]
for cid, front, back, tags, state, due, stab, ivl, lapses, susp in cards:
    last = None if state == 0 else iso(now - timedelta(days=ivl))
    db.execute(
        "INSERT INTO Card (id, deckId, front, back, tags, type, due, stability, difficulty, reps, lapses, state,"
        " lastReview, interval, suspended, createdAt, updatedAt) VALUES (?,?,?,?,?,'guided',?,?,?,?,?,?,?,?,?,?,?)",
        (cid, "deckweb", front, back, tags, iso(now + timedelta(days=due) - timedelta(minutes=5)), stab, 5.0,
         0 if state == 0 else 3, lapses, state, last, ivl, susp, iso(now - timedelta(days=30)), iso(now - timedelta(days=30))),
    )

reviews = [("fixturecard0001", 3, 6), ("fixturecard0002", 1, 4), ("fixturecard0002", 3, 4), ("fixturecard0003", 3, 2), ("fixturecard0005", 4, 1)]
for i, (cid, rating, days_ago) in enumerate(reviews):
    db.execute(
        "INSERT INTO Review (id, cardId, rating, stability, difficulty, elapsedDays, reviewedAt) VALUES (?,?,?,?,?,?,?)",
        (f"fixturereview{i:04d}", cid, rating, 3.0, 5.0, 2.0, iso(now - timedelta(days=days_ago, hours=1))),
    )
db.commit()
