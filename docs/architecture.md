# Architecture

```
          App.qml (window, overlays) · Store (data) · Navigator · StudySession
   Home · Study · Wiki · Cards · Graph · Search/Ask · Add      bar/ (omarchy-shell plugin)
          │                     │               │                      │
   JsonLineClient        JsonLineClient     claude / kitty         bin/omvida-overview
          │                     │           (Launch.js)                │
   bin/omvida-deck        bin/omvida-wiki                         srs overview
          │                     │                                      │
agentic-spaced-repetition backend/omvida_backend                       │
   src/app: grading       wiki · render · rank                         │
   handlers · overview    search (qmd) · logs                          │
          │                     │                                      │
   prisma/master.db       ~/Code/study/wiki, logs/  ◄──────────────────┘
```

## Where things are

The repo root is one Quickshell config. Its QML is in folders by what a file is about; a
file's suffix says what kind of thing it is (below).

```
omvida.qml   the ShellRoot only (bin/omvida runs `qs -p` on it, so it stays at the root)
app/         the window and the parts it holds: App, Store, Navigator, ShotDriver
core/        what any file may import: Theme, Config, Paths, JsonLineClient, Format.js, Launch.js
ui/          building blocks that know nothing of the app: buttons, Chip, Glyph, UiText,
             rows, GlideFlickable, Modal, ConfirmDialog, Toast
content/     drawing card HTML and wiki blocks, for every screen: CardFace, CardHtml.js,
             CodeBlock, CodeHighlight, PageView, RichBlock
overview/    the deck overview (bar/Model.js) as panels: Progress, Load, Ahead, Retention
chrome/      around every screen: TopBar, Sidebar, StatusLine, StatusBits.js
home/ study/ (code/) cards/ wiki/ graph/ search/ add/ notes/
             one per feature: its screen, its logic objects, its .js and its widgets
backend/     the wiki service (Python)      bar/    the omarchy-shell plugin
bin/         launchers, check, test, shot   tests/  py, unit, app, fixtures
```

- **Suffix = role.** `*Screen` is a navigation target and takes `required property App app`;
  `*Dialog`, `*Panel`, `*Palette`, `*Menu` are drawn over or beside one; `*Session`, `*Attempt`,
  `Store`, `Navigator`, `FromStudy`, `CardCheck`, `AnkiSync` are logic objects (no `app`); a
  `.js` file is pure and has a `tests/unit/tst_<name>.qml`.
- **Imports go one way:** `core ← ui ← content, overview ← features, chrome ← app`. A folder is
  a Quickshell module (`import qs.core`, `import qs.study.code`); a `.js` file is imported by
  relative path (`import "../core/Format.js" as Format`). Below the features nothing may import
  upwards (`bin/check layers`), so a widget there cannot reach `App` or `Store` and takes only
  what it shows. Features and app/ are not ranked: a screen imports `qs.app` for its typed
  `App`, App creates the screens, and a feature may use another's widget (wiki's `GraphView`,
  a past session's `CardGrid`), never its screen.
- **Where a new file goes:** used by one feature, in that feature's folder; by several, in the
  lowest folder that can hold it (a card's look in `content/`, a button in `ui/`). The folders
  were cut along who uses what (2026-12-08); a flat root of 78 files was the alternative, and
  grouping by role alone (`screens/`, `widgets/`, `js/`) was rejected for spreading one feature
  over four folders when the suffix already says the role.

qmllint cannot see Quickshell's `qs` modules, so `bin/check lint` lints a copy laid out as
`qs/<folder>` with a generated qmldir per folder (qs-kit's `QML_MODULES`). qmltestrunner cannot
either, so a unit test loads only `.js` files and `app/Navigator.qml`, which imports no module.

## The parts

**QML** (one Quickshell config, as Omvision; folders above). `omvida.qml` is only the `ShellRoot`;
the app is `App.qml`, a type of its own, which holds the parts and the window. The parts are
types too: `Store.qml` (the data the screens share, the wiki index, the deck overview, all
cards, and both backends), `Navigator.qml` (the screen, the open page, back and forward) and
`StudySession.qml` (a study session, drawn by `StudyScreen`, with `FromStudy.qml` beside it for the
pages it touches and `CodeAttempt.qml` for a code card's try: its answers, last result and how it ends,
which tells the session `settled` and leaves the phases to it). `AskSession.qml` is one Ask,
drawn by `SearchPalette`. What runs over time sits apart from the view that shows it.

The wiring follows QML's own advice: dependencies go down typed, events come up as signals.
A screen or dialog declares `required property App app` and reaches the parts as `app.store`,
`app.nav` and `app.study`, with no client of its own, so there is one way to each backend.
Typed, qmllint checks every member a screen uses (`bin/check lint`); `property var app`, as
it was, let a misspelled one through to run time. A widget below a screen gets only what it
shows (`FolderView` and `PageCardsDialog` a `Store`, `GraphView` the graph, `PageView` its
blocks) and says what was clicked (`pageChosen`, `linkActivated`), and a dialog says it
`closed`: `App.qml` connects them, and hands the keyboard back. The logic objects hold no
`app` either. `Navigator` only says `navigating` and `anchorRequested`; App closes the palette,
notes the page in the study log and scrolls the wiki. `StudySession` gets the `Store` and asks
for what it wants shown (`toastRequested`, `launchRequested`, `noteAsked`, `deleteAsked`), and
App opens the toast, kitty, the note dialog or the confirm. Which study phases mean what (`running`, `cardShown`, `frontShown`...)
is said once, on `StudySession`.

Settings: `Theme.qml` is how things look (colours from the omarchy theme, type, spacing,
motion), `Config.qml` how often and how long (polls, debounces, timeouts, data limits),
`Paths.qml` where things are.

Pure logic is in `.js` modules, unit-tested without a window:
`StudyKeys.js` (what a key means), `Session.js` (a session's record), `StudyPages.js` (the "From study" list), `Format.js` (wording,
and card HTML as plain text), `Cards.js` (explorer filters, the viewer's, and a tile's
caption), `Graph.js` (force layout), `WikiTree.js` (lookups in the wiki service's tree), `NoteEdit.js`
(markdown editing in the note dialog), `Launch.js` (every argv the app launches, and
every prompt handed to Claude), `StatusBits.js` (the status line's shared hints and alert),
`Exercise.js` (a code card's lines and its result in words), `Icons.js` (the Nerd Font glyphs, by name). `Navigator.qml` uses no singleton, so it is
unit-tested the same way.

**The deck server** is agentic-spaced-repetition's `src/app/server.ts`, started by `bin/omvida-deck`.
It runs for the app's whole life rather than per call: a tsx start costs about a second, and
the session cache lives in it (queues are also saved in the deck, so a restart resumes them). It derives `maxNewCards` from the pressure verdict and returns a leech block as
data; agentic-spaced-repetition's CLAUDE.md has the method table and the why. `grade` calls the Claude API
(Haiku, structured output, no tools, effort low) with /study's fixed rubric, once per card on the
reveal, and only suggests: `review` writes whatever rating the developer chose, and `undoReview`
takes the session's newest one back (Ctrl+Z, as many times as there are ratings), scheduling, review
row, counters and queue, while the app keeps only what the card showed. Redo is `review` again. It only rates:
until 2026-10-31 it also flagged the card's quality, with a "fix in claude" button; that moved
to Ctrl+Q and to the study repo's write-time gate (below). It used `claude -p` until
2026-10-30, at about three seconds a grade. The API key lives in the login keyring (`service
anthropic account omvida-grading`), and `bin/omvida-deck` hands it to the server at start.
Every other Claude run stays Claude Code: in kitty, or headless for Ask and the card check.

**The wiki service** is `backend/omvida_backend` (Python, uv venv in this repo), started by
`bin/omvida-wiki`. It ports the Next.js viewer's `lib/wiki.ts` (links both ways, the tree, the
graph, its nodes carrying their tags) and renders a page as **blocks** for Qt: QML's rich text cannot scroll to
an anchor, so a page is a column of items, and a heading link scrolls to one. Syntax
highlighting is Pygments, collapsed to a dozen class names that `Theme.richTextStyle` colours,
so a theme switch recolours without re-rendering. Card HTML has no highlighted form of its own, so `CardFace` cuts it at its `<pre>` blocks (`CardHtml.js`; Qt's rich text draws a `<pre>` with a grey bar behind every line and cannot colour it) and draws each as a `CodeBlock`, asking the service through the `CodeHighlight` singleton, which Store hands the client and which caches the answers. The language is the block's own (`<code class="language-ruby">`) or the first of the card's tags Pygments knows; Pygments' `guess_lexer` was tried and rejected, it named a Ruby method Carbon and a JavaScript fetch GDScript. A block with neither is plain, which is right for a table of rows. It also ranks pages (after a session, and
for Home), runs qmd, appends the session log entry (through the study repo's `studykit/session_log.py`, the one writer of the logs), and keeps the wiki panel's "From study" list
in `~/.local/state/omvida/study-pages.json` (`study_pages.py`; `FromStudy` adds a page as one of
its cards is rated, and saves on each change, so sessions stack, finished or not, until cleared).

**Both speak JSON lines** over stdio (`JsonLineClient.qml`): `{id, method, params}` in,
`{id, result | error}` out, `{"ready": true}` at start. A backend that exits is restarted; a
request unanswered for `Config.requestTimeout` (counted from when it is written) gets an
error, so a backend that hangs leaves no screen waiting. MCP was the alternative for the deck,
and was rejected: a QML MCP client means the initialize handshake and tool-result envelopes by
hand, for nothing the app needs. The CLI per call was rejected for its second-long start.

**Claude Code** does everything that writes cards or pages, in kitty, in the study repo where
the skills and AGENTS.md live: Discuss (one card: Socratic about the concept, and plain
talk about the card itself that ends in an `update_card` once the developer agrees), Add → Flashcards
(`/study-flashcard`), Add → Wiki entry (`/study-walkthrough --write`), a leech rewrite or split,
"Continue in Claude" after an Ask; and Ctrl+Q's card check, headless (below). Their results show up on their own.
The wiki: the app polls the wiki service's stamp. The deck: the study repo's PostToolUse hook
runs `bin/omvida-deck-changed` after every agentic-spaced-repetition tool that writes a card, which calls
the app's `deckChanged` IPC, so the card shows the moment it is saved, even with the window in
the background (one reload per batch: the IPC is debounced). Behind that, the app polls the deck
server's `stamp` while the window is in front and on coming back to it, for writes the hook does
not see: the CLI, a tool the hook does not name, a Claude session outside the study repo. The
hook alone would tie the app to tool names and hook config; the poll alone lags and stops in
the background. The app's own writes take the new stamp as they reload, so the poll does not
reload them twice. The stamp has three parts: the cards' content (a review keeps a card's
`updatedAt`, so it does not move this one), the reviews, and the notes. Reviews reload the deck,
except during a study session, when each rating reloads only the overview (the due count, the
bar) and the cards' scheduling waits for the session's end: it was a whole-deck read per rating
for nothing on screen. The overview is also re-read when the clock has moved on with no write to
say so (`Store.overviewAged`): read on another day, since whether today is a rest day is the
overview's (`ahead`), or a rest day's a minute ago, as its share's learning steps come due. Study
decides a rest day only on an overview read today (`overviewCurrent`), reading it first when not. A study session catches up with the card on screen (`StudySession.catchUp`): a rewritten card replaces the shown one
and drops the stale suggestion, a deleted one moves the session on, and a fixed leech lifts
the block. Two runs are headless, with tools pre-allowed: Ask, `claude -p` under the Query
Protocol, with only read-only lookups and `Edit/Write(logs/**)`; and Ctrl+Q's card check
(`CardCheck.qml`), `claude -p "/study-card-check <id>"` (Sonnet), which may write that card and
its split parts (`Launch.CARD_CHECK_TOOLS`), and reports through a JSON schema (`Launch.CARD_CHECK_SCHEMA`) into a slot drawn over the screen's bottom, above the status line (`CheckSlot.qml`), where it stays to be dismissed (its ✕, Ctrl+Shift+Q) or discussed (Ctrl+Shift+D; both in Study's key list). Every card write in
the study repo, the check's included, passes the repo's card-quality gate, a PreToolUse hook that
judges the card with `claude -p` and refuses a flawed one, so a flaw is stopped before a review
ever shows it.

**Code cards** are cards answered by running them, after Execute Program, which the developer has
used and rates highly. What a card is and what counts as passing are agentic-spaced-repetition's (its
`exercises.ts` and `exercise-sandbox.ts`): `nextCard` sends what to draw and no answer, `runExercise`
and `revealExercise` send back verdicts, shown verbatim. The app runs a card only on a check, with the
animation, never at a pause in the typing: the developer asked for that, some runs are slow
(Postgres, a page in Chromium), and a prediction's output would be its answer. Typing clears what the last
check said, since it was about the old code. A pass writes Good, however many tries it took, and giving up writes Again,
each when Shift+Enter moves on from the result (or Esc ends the session on it): wrong tries cost
nothing, and no rating is asked for. That replaced the "suggest, you confirm" this began with, because
Execute Program asks for no grade either. It moved on by itself at first; the developer wants to read the result. A slip can still be fixed: Ctrl+Z brings the card back, with the keycaps. A hint (Ctrl+H, once a check has failed, as giving up) is
the deck server's too: `hintExercise` runs the code as typed and asks Claude (Haiku, through grading's API call) for one nudge that
never gives the solution, with the hints before it so each goes further (agentic-spaced-repetition's `exercise-hints.ts`). The
developer chose this on 2026-12-07 over hints written on the card (none on any existing card) and showing the solution piece by
piece (it teaches spelling). A pass after a hint rates Hard: the app says `hinted` with each check and the server decides. The
answer, once up, has a button for Ctrl+D's discuss, whose prompt on a code card says what ran, the hints and whether it was given up
(`Launch.discussPrompt`). `StudySession` holds
the state, on its existing phases (answering, then revealed, then submitting), so undo, catching up and
the log needed nothing new. On Anki it is an ordinary card, rated by hand; the study repo's anki-sync
carries the exercise in a hidden field. A page's card (`lang` html, its CSS included) is drawn by the deck server's
Chromium: a result's `picture`, and `exerciseTarget` for the solution's, PNGs shown as they come and never compared.
What is typed is coloured by the wiki service like the rest of the code, asked again at each change, and drawn over the
field (`CodeBlank.qml`). A card may write a block's blank after its indentation; the app shows it as the block's, and takes
it off what it sends (`Exercise.js`, `blockLead`).
A live page inside the app was not an option (Quickshell crashes loading Qt WebEngine). agentic-spaced-repetition's CLAUDE.md has the rest.

**Card notes** are the one thing the app writes about a card without changing it. Ctrl+N in
Study (N on the Cards stage) notes what should change about a card, or what to understand
better, in markdown (`NoteDialog.qml`, `NoteEdit.js`), so the session goes on instead of
breaking off into Claude Code per card. They live in the deck (agentic-spaced-repetition's `CardNote`, one
per card, deleted with it; `notes` and `setNote`), so they outlast the app and a fix session can
read them too. "Fix all" (Home's past sessions, the summary, "fix it" on Cards with the noted
filter) hands them to one Claude Code session, the study repo's `/study-fix-notes` with the
cards' ids: the skill owns how a note is handled, reads the notes itself (`list_card_notes`), and
resolves each with `resolve_card_note` once it is dealt with; that tool is in the study repo's hook, and the deck
`stamp` counts notes, so a resolved note leaves the app's lists as a fixed card does. Home's past
sessions come from the deck server's `sessions` (each recent session with the cards it lapsed and
noted), so a /study chat session shows there too; the summary's count of the cards noted in its
session is the same list's. A file of notes in the study repo was the
alternative, and rejected: nothing would remove a deleted card's note, and Claude would edit it by
hand.

**The bar plugin** (`bar/`) runs inside omarchy-shell, so it uses the shell's `qs.Commons`
and `qs.Ui` (Panel, KeyboardPanel, PanelKeyCatcher) and none of this repo's QML. Its numbers
come from `bin/omvida-overview`, which prints agentic-spaced-repetition's overview, the same object the app
shows. It runs that every ten minutes and when the panel opens; while the app is open, the app
also hands the bar each new overview it loads (`omarchy-shell -q omvida.bar setOverview`), so
the count follows a session rating by rating. The reviews-by-day chart, in the panel and on Home,
is that same object too: `load`, bars the deck server has already grouped (five single days each side
of today, then 2, 4 and 8 day totals), so the two surfaces cannot differ.

## What was copied, and from where

The research for this app (2026-10-06) looked at Omvision, omarchy-shell's first-party
plugins (`/usr/share/omarchy/shell/plugins`: clock, weather, agents, disk-speedtest), the
omarchy plugin guide (plugins.omarchy.org/develop), and community plugins (dance.todo's
markdown todo, Okomart's storefront). What was taken:

- **From Omvision**: the whole verification setup (`bin/check` with a lint baseline and the
  pixel rule, `bin/test` with an in-app TestCase harness and its `qtest_results` workaround,
  `bin/shot` offscreen screenshots), `Theme.qml`'s contrast-solved text colours and spacing
  scale, the theme-set hook, the icon rail, single-instance launch, "closing the window ends
  the app", and the rule that hiding a screen hands the keyboard back.
- **From omarchy-shell's plugins**: a bar widget that loads its `Panel.qml` and stands in for
  it as the popout identity (`open`/`close`/`opened`/`closeForPopoutSwitch`), `KeyboardPanel`
  with `PanelKeyCatcher` for Esc and Tab, launches as an argv (`Quickshell.execDetached`,
  never a shell string), and `omarchy plugin validate` as the plugin's check.
- **From dance.todo and the plugin guide**: pure logic in a `Model.js` the shell doesn't need
  to test (here, `bar/Model.js` under qmltestrunner), and a plugin that never starts a second
  Quickshell process.
- **From the Next.js viewer**: every feature (tree, context panel, connections, local and
  full graph, per-page cards with flip-through, the deck explorer with retention, the
  dashboard), its link rules and ranking functions, ported rather than reinvented.

## Data and safety

- The real deck is written only through agentic-spaced-repetition's own code (reviews, leech keep, card
  delete after a confirm: a leech drop, or Del in Study or on Cards, card notes). Everything
  else that changes a card is a skill.
- The wiki is never written by the app. The study log is appended (never rewritten), with the
  session number read just before.
- Tests and screenshots run in `bin/sandbox`, which refuses a target outside the temp dir.
