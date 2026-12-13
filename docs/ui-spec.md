# UI spec

Tokens are `Theme.qml`'s, which are Omvision's (the contrast-solved `secondaryInk`/`dim`/`faint`,
the 4px spacing scale, square 1px controls) plus the theme's named hues for syntax, topics,
card states, ratings and verdicts. Body 15px; the card front 20px, the largest text in the app.

## Style

The user chose two looks from a set of mockups, and the app follows them everywhere:

- **Glance** (the bar overlay): one big figure with its word ("37 due", `heroSize`), a small
  verdict chip outlined in its colour, one dim sentence, a thin segmented bar with 2px gaps and
  a legend whose numbers are set in their colours, then sections parted by a hairline and a
  small letter-spaced caption (`SectionLabel { divided: true }`), plain rows, and a footer of
  one filled action beside square icon buttons (`ActionButton { prominent: true }`).
- **Keyboard, no buttons in the way**: key hints live in the window's status line, not on
  buttons, in fields or in placeholders. A screen declares `statusMode`, `statusSegments`,
  `statusHints` (each `{ keys, label, run }`, run being what the key does) and
  `statusAlerts`, and the line adds the shared ones (`StatusBits.js`). Secondary actions are
  quiet text buttons (`PlainButton`, which can carry an icon); an unselected chip is its words alone,
  the selected one outlined in the accent.

New tokens for both are in `Theme.qml`'s "app-wide style" block.

## Window

A 64px icon rail (Home, Study, Wiki, Cards, Graph; the current one in the accent, Study with
the due count as a small accent figure), a 56px top bar (the search box
that opens the palette, a fill with no border and no key printed in it, a status note for
backend failures, a quiet Add), the screen, and a 36px status line along the bottom, right of
the rail. Content sits in a reading column of 82 body characters, centred.

Keys everywhere: Ctrl+1–5 screens, Ctrl+K or `/` search (not on Study, where `/` is typed),
Ctrl+N Add (on a study card, Ctrl+N notes the card instead), Alt+←/→ history. Esc closes an overlay. The reading screens name ctrl+K, ctrl+N (once the
window offers `toggleAdd()`) and alt+← (when there is history) in the status line.

### The status line

An editor's status line (`StatusLine.qml`), hairline on top: a mode block on the left (filled,
paper text, bold, letter-spaced capitals), then segments saying where you are, a gap, the keys
that work now as clickable hints (`**keys** label`), and alerts at the right edge, each behind a
hairline. It draws whatever the screen on show declares; every property is optional:

```qml
readonly property string statusMode      // e.g. "STUDY"; "" = the screen's name uppercased
readonly property color statusModeColor  // optional; default Theme.accentColor
readonly property var statusSegments     // [{ text, color? }] left, after the mode
readonly property var statusHints        // [{ keys, label, run: function() {} }] clickable
readonly property var statusAlerts       // [{ text, color?, tip?, run? }] right edge
readonly property bool statusShared      // default true; Study sets false
```

After a screen's own hints and alerts the line adds what every screen shares: ctrl+K search, ctrl+N
add, alt+← back (with history), and the pressure verdict while it is not ok, its clearance as
the tip and a click into Study. Study's keys and pressure are its session's, so it opts out.

A screen that declares no mode gets its name (HOME, WIKI, CARDS, GRAPH). Segments default
to `Theme.dim`; a hint without `run` is a legend, not a button; an alert shows `tip` on hover
and runs `run` on click. On a narrow window the mode and the alerts stay, the segments clip and
the hints drop whole from the end, so list them most important first.

## Home

The Glance, as the bar overlay's: the reviews due as the hero figure with "due", the week as a
small sparkline (Again in red, hidden when the week is empty) and the pressure verdict in an
outlined chip on the right; a dim sentence (clearance, cards added today, today's reviews and
streak, the new pool); maturity as a thin segmented bar and its legend; "Retention 75% over
115 reviews, 30 days · <calibration verdict>". No list of the pending reviews. Then the footer:
Study now, filled, with the deck and the wiki as square icons. Below, each under a hairline and a caption: reviews
by day (today in the middle, studied behind it with Again in red, expected ahead in the accent; five single days each
side, then 2, 4 and 8 day totals, each bar's count above it; the bar overlay has the same chart), past
sessions (the last five that reviewed something, a row each: when, then reviews, new cards if any, minutes,
accuracy and how many were noted, dim, with "N lapses" in red; a click opens the session's page;
`fix all · N notes` on the caption's right, in the accent), the workload (WORKLOAD · REVIEWS A DAY: three bars on one scale, Now in the chart's studied grey, Heading in
the accent, Goal an outline, each with its figure after the bar and a small dim note under it: "the last 30
days · 12 min a day · studied on 19 of 22 study days", "where it settles with 5 new cards a day · 30 on the
days you study"; then the deck server's advice in bold, plain ink to keep, green to raise, orange to lower,
and why, a sentence a line; "forecasting…" while the day's first check runs, "Not available: <error>" if it
failed), last
studied pages (latest review first, then coverage), recently updated, topic tiles (equal
height, a hairline in the topic's colour over the name and three pages). Status line: HOME,
the wiki's counts, ctrl+2 study, the shared hints, the pressure verdict while it is not ok.

## Study

Drawn for the keyboard: no button rows, no session line, no hint footer; the status line has
the mode, the place and the keys. The card sits in the reading column, centred vertically
while it fits.

- A code card (`CodeCard.qml`) is its own layout, status mode CODE. What to solve, large; the code
  on its fill, highlighted, what is typed and the solution too, each blank an underlined field in place (Tab between them; a multi-line
  one is a block, which indents as an editor does, two spaces at a time: it starts at the body's indentation, Enter keeps
  the line's and goes one further after an opener, an `end` comes back out, Backspace takes an indent whole,
  Tab and Shift+Tab indent and outdent, Ctrl+Tab is the next blank); for a prediction, under each expression a `›` and a field. Under it the verdict
  as one bold line ("✓ matches", "1 of 2 match", "error") and each case, its expression small over
  `output` beside `expected`, the output green on a match and red otherwise, an error being its output,
  in full. Syntax errors above the cases, what was printed below. A page's card (HTML, CSS) has two pictures above the
  cases, `yours` beside `target`: the target from the start, yours from each check until you type; a
  prediction has one, `rendered`, once it is right. No result, no such rows, for a
  prediction: it shows nothing of the real value until it is right. Nothing runs while you type, and
  typing clears the last check's result. Shift+Enter checks (Enter too in an inline blank): the results shake (400ms, 6px) on
  a wrong answer or an error, and flash green (450ms) on one, which stays up with the card's one-clause why until a second
  Shift+Enter moves on, rated Good (Esc there ends the session, the pass written). The words carry it without the motion. Ctrl+G gives up once a check has
  failed: the solution in the blanks, the why, and the next Shift+Enter rates it Again. Ctrl+H asks for a hint once a
  check has failed: a nudge from Claude, under a dim "hint" caption between the code and the results, in secondary ink,
  "asking Claude…" while it comes; each press adds one that goes further, and they stay while you type. Under them a quiet
  "hint" button (then "another hint") does the same, from the first failed check until the card is over. A pass after a
  hint is rated Hard, and the key list's "next" says "rated hard". Once the why is up (a pass or a give-up), a quiet
  "discuss in Claude Code" button under it does what Ctrl+D does.
- Answering: the front large (20px), without its tags (they can give the answer away), then
  a borderless prompt: an accent `›` and the answer box ("answer, or leave
  empty").
- Revealed: the front cut to a dim three-line recap (a `<pre>` block in it, mostly a table, stays a
  code block, every row); a box split by a hairline, "› you" with
  the typed answer (or "(nothing typed)") beside "back" on a faint fill; Claude's verdict as
  one line ("claude: good — reason", the verdict in its rating's colour; "claude: grading…"
  while it runs; the grader's error if it failed); then four keycaps, `1 again 1m` `2 hard 2d` `3 good ◂ 4d` `4 easy 12d`,
  the interval dim and taken from the deck server's preview, the suggested one outlined at
  2px in its colour.
- Status line: STUDY (accent) while answering, RATE after the reveal in the suggested rating's
  colour, SYNC, LEECH (orange), DONE, ERROR (red). Segments: the position from the server
  (`3/12`), the deck, `repeat`. One hint, `alt+? keys`: Alt+? (or a click) opens the key list
  (KeyHelp.qml), a modal of the keys that work now, each row clickable; Esc or Alt+? closes it.
  Keys are spelled out (`ctrl+`, `shift+`, `alt+`, `enter`), not as Mac glyphs.
  Answering it lists `shift+enter reveal`, `alt+enter reveal+accept`, `shift+1-4 reveal and pick`,
  `ctrl+D discuss`, `ctrl+N note`, `ctrl+Q check quality`, `ctrl+S skip`, `esc end`, `del delete`; revealed
  `shift+enter <rating>` (the pick, else the suggestion, else good), `alt+enter take <rating>` when the
  suggestion differs from the pick, `shift+1-4 pick, twice to rate` as a legend,
  discuss, note, check quality, skip, end, delete. On a card `ctrl+Z undo rating` and `ctrl+shift+Z redo rating`
  end the list, as buttons when there is one to take and as a legend otherwise, and not with an answer
  typed, when Ctrl+Z edits it; a leech and the summary list undo when there is one. An undone card comes
  back revealed, its answer and verdict in place and its rating's keycap filled, as a pick is.
  Ctrl+Q's results dock above the status line, in the layout, so the card above stays usable: a line while
  a check runs, then what became of the card, what it asked, what its back said beyond that, and the cards it
  became. Each stays until `ctrl+shift+Q dismiss`; `ctrl+shift+D discuss` opens Claude Code on the verdict.
  Shift+digit never moves on at the first press. A noted card says
  `noted` (accent) among the segments. Del asks in the
  confirm dialog, then deletes the card and the session goes on; with an answer typed and not
  yet revealed, Del edits the answer instead. Alerts: the pressure verdict when
  not ok (`● warn` in its colour), new cards held back, and the Anki sync (`sync ✕` in red on
  failure, `synced` otherwise; the message on hover and as a toast on click).

States: syncing (skip the sync), starting, answering, grading, revealed, submitting, blocked
(a leech: why, its card between hairlines, rewrite/split in claude, keep as is, delete with a
confirm, `enter continue`), done (the summary with how many cards were new, an honest duration, accuracy, leeches; the
lapsed cards as rows, each opening its walkthrough (a lapse is an Again on a card in review, so
a new or learning card's Again is not one); related pages; `enter start another session`, browse the wiki,
home; the cards noted, with "fix them in claude"), error (`enter try again`). The leech and the summary set their actions as plain words
(`PlainButton.qml`), never a row of boxes. Keys: README's table; Enter and Esc also work on a
leech, Enter on the summary.

A rest day (a weekday Anki's Easy Days set to Minimum; the overview's `ahead`) is off by
default: coming to Study starts nothing, Enter starts nothing, and there is no "start another
session". Under the progress, or the summary, `AheadPanel.qml` offers studying ahead, the deck
server's share of the week: "REST DAY" over a hairline, "If you have time: 10 cards ahead",
what it holds ("8 reviews (2 due now) · 2 new, borrowed from Mo (it keeps 3 of 5)"), the study
days as scheduled and as the share leaves them, dim ("Mo 15→12 · Tu 3 · …", left out when all
are 0), and `a study ahead`. Once studied: "Today's share is studied. The rest of the day is
off.", and no way in. Home's button says Study, never Study now, and the progress sentence
"Rest day".

## Wiki

Left (280px, its right edge drags it from 200px up to where the page would drop below 85% of
its measure): over either mode, while there are any, "From study" (every page whose card was rated, from the rating on,
newest first, across sessions finished or not and across restarts, a page with a failed card in red, the open one marked; ✕ on hover and
"clear all" are the only ways off); then Context (You are here, the folder's pages with the open page's sections under
it, subfolders, Outgoing, Linked from, each section under a hairline) or Tree. Centre:
breadcrumb, title, tags, updated and aliases (wrapped to the column), the cards button,
Claude actions and an Explore per explorable (`Explore`, `Explore 2`..., each the page's
`explorables` URL opened as an Omarchy web app window) as quiet text buttons, the page's blocks (code on a fill with no border), then
Linked from / Links to under hairlines. Status line: WIKI and the page's or folder's path; on a page `x explore` opens omdialog in kitty on its title.
Right (280px, wide windows only): the page's neighbourhood graph. Its left edge drags it wider
(kept while the app runs, never past the page's reading column), and a full-screen icon in its
corner opens the Graph screen around the page. Either panel folds away (the chevron in
its corner, `[` for the left, `]` for the graph; the status line names both), leaving only a
chevron in 40px at its edge, no hairline or fill. It stays as left while the app runs; the graph
starts folded. The side panels drop out
before the reading column narrows below ~60% of its measure.

## Cards

Set in a wider column than the reading one (`Theme.pageWidth` with `Theme.cardsMeasure`, up to 1600px), since it is a
grid. At the top, the stage: the current card at a fixed height (`Theme.cardStageFaceHeight`),
its front alone (no deck or state above it) at Study's size (`Theme.cardFrontSize`, the same for
every card) and centred, under a progress hairline; what does not fit scrolls inside the card; the
position ("12/357") and the ←/→ keys are in the status line. Paging shows the next card front up. Beside it (above it when the stage would drop
under 480px), a column that never scrolls; the stage takes its height, or its own least height
when the column is shorter: retention (`Retention · 30 days` with the review count at its right
end, as the filter header has its card count; the figure with its verdict; the rating mix), then the filters. The `▾ FILTER` header folds the section to what is
selected; the selected filters always sit on top, each with ✕ to drop it; then the text field
(kept when folded), the state bar and the remaining states, decks, and the six most common tags
with `N more tags ›` for the rest. All text links, no boxes.

Tags combine: a card must carry every picked tag. The tags offered, and the state bar, count only
the cards the other filters leave, so each choice shows how many cards it would leave and none
empties the grid. `N more tags ›` opens the tag panel, a sheet from the right that leaves the page undimmed: the
picks on top with ✕, a `find a tag` field (tags starting with the text first), and every tag
still worth picking with its count. ↑/↓ choose, Enter picks and clears the field, Backspace in
the empty field drops the last pick, Esc or a click beside the sheet closes; the status line names
those keys while it is up.
A `noted` chip (with its count, in the accent) keeps the cards with a note; picked, the header
offers `fix it · N`, the noted cards left to Claude Code in one session. Under the stage, the
card's note's first line (✎, accent) opens the note; N notes the stage's card, X explores it (omdialog in kitty, on the card's front). Tiles say `noted`.
Below, `NEXT UP · n · m passed` and the grid: 2–5 tiles a row, each a hairline rule, the card's
tags and lapses, its position, and five lines of its front as plain text, so every tile is the
same height.

The stage and the grid are one walk through the filtered cards: the grid holds only the cards
after the stage's. Space or Enter flips; → or l moves on, taking that card off the grid; ← or
h moves back, putting it back. The walk stops at both ends (`from the start` goes back).
Clicking a tile makes it current, front up, and the cards before it count as passed. A change
of filter starts over; a refresh of the deck keeps the current card. Del (or the status line's
`del delete`) asks in the confirm dialog before deleting the stage's card; deleted, the walk goes
on at the next card, or the one before at the end. The keys are listed in
the window's status line (`statusMode`, `statusSegments`, `statusHints`, `statusAlerts`).

## Graph

All pages, or around the open page: two hops of links plus every page sharing one of its tags,
the tag-only ones on dashed lines. Pages that share a tag are pulled together, so a topic is a
region of the graph; the layout keeps each dot's title box clear of the others, so a title
that shows does not overprint. No titles unasked (all of them at once was more than anyone
reads): the open page's, the hovered page's and those of every page it links to, and every
page of a topic switched on in the legend (the rest dim). A title hovers, opens and drags like
its dot. The topic legend (a `Topics` chip at the top right) docks beside the graph while the
graph keeps `Theme.graphMinWidth` without it; narrower, it is folded and opens over the graph on
a solid panel; a click on the chip overrides either until the window crosses the line. Click
opens, drag pins, wheel zooms. Status line: GRAPH, the pages and links drawn, and that mouse
help (it used to be a line beside the chips), with "dashed: shares a tag" around a page.

## Session

A past session's page, from a row of Home's past sessions. "Session · <when>", then the summary a
session ends on (Study's, without the streak and the ways on; its lapsed rows are the deck
server's list), then every card it rated as the Cards screen's tiles, each with its ratings in order on the caption's right in their
colours ("again ×2 good"); a click shows the back in the front's place. A card deleted since keeps
its front, captioned "deleted". Status line: SESSION and when it was.

## Overlays

Search palette (as tall as its results; Keyword or Deep; Ask streams, then renders like a page,
with Continue in Claude filled and Copy/Stop quiet; a foot line of clickable key hints: ↑↓
choose, enter open, ctrl+enter ask Claude, esc close, and ⌫ back to search once an answer is in), Add menu,
the topic dialog (the topic typed on a line; Open in Claude Code filled, Cancel quiet), the
note dialog (the card's front dim, the markdown source on the code fill, its rendered preview
under a PREVIEW caption, Save filled, Cancel and a red Delete note quiet, `markdown · ctrl+enter save ·
esc cancel` faint on the right; Enter continues a list, ctrl+B and ctrl+I mark the selection), the
confirm dialog (what goes quoted, what else goes in dim text, the action filled in red, Cancel
quiet; enter or y takes it, esc, n or a click outside cancels), a
page's cards (an overview grid of the Cards screen's tiles, `CardTile.qml`, a click showing the
back in the front's place under an accent rule, or flip-through), toasts. Dialogs and the palette have a 1px frame, and nothing dims the window behind them.
