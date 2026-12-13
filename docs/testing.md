# Testing

Everything runs offscreen, in a sandbox: no window opens, and the real deck, wiki and logs are
never read or written.

```bash
bin/check                       # lint, px, load, bar, test: run before you stop
bin/test                        # py + unit + app
bin/test py                     # the wiki service (pytest, ~0.2s)
bin/test unit                   # the pure JS modules (qmltestrunner, <1s)
bin/test app                    # the whole app, one qs run per tests/app/tst_*.qml (~1.5 min)
bin/test app study test_shift_digits_rate_without_typing_or_grading
bin/test -k / -v                # keep every sandbox / full runner output
bin/shot -s study -a answer     # a screenshot; read it
bin/shot -R -s graph            # your real wiki, read-only
```

`bin/check`'s steps live in `~/Code/qs-kit/bin/qs-check`, shared with Omvision; this repo's
`.qs-kit` gives the app name, the steps, how the load step starts the app (in a sandbox) and the
extra `bar` step. Without a qs-kit checkout beside this repo (or `QS_KIT`), `bin/check` says so
and stops.

## The sandbox (`bin/sandbox <dir> -- <cmd>`)

- `home/`: a HOME with no omarchy theme (the Flexoki fallback is drawn) and the
  `.omvida-test-home` marker the test harness checks before it runs anything.
- `study/`: a copy of `tests/fixtures/study`: four wiki pages (Cookies links nothing and
  nothing links it, but it shares a tag), with a broken link, links in code, an embed, a
  callout, a table, a task list and highlighted code.
- `master.db`: the fixture deck, built by `tests/fixtures/make-deck.sh` with agentic-spaced-repetition's
  own start-up (its CLI's `overview` runs the `prisma db push` every start does, so its schema can never drift) and seeded by `seed_deck.py`: three
  review cards due, one new, one suspended, a few days of history. The card ids are the
  fixture wiki's `flashcard_ids`. `seed_deck.py <db> --notes` adds a past session (four
  reviews, two of them lapses, one a repeat) and two card notes, for Home and the Cards "noted"
  filter (tst_notes, `bin/shot -a notes`, `-a notes:session` for its summary).
- `out/`: where the fakes record their calls.
- A fake Claude API, `tests/fixtures/fake-anthropic.py`, on a free local port, with
  `ANTHROPIC_BASE_URL` and a fake `ANTHROPIC_API_KEY` set for the deck server (so
  `bin/omvida-deck` never looks in the keyring). It grades 3, or 1 for "wrong", 4 for "perfect",
  fails with a 400 for "failme", takes 2s over "slowly"
  (`FAKE_GRADE_DELAY` otherwise, default 0.3s); records each prompt in `out/grades.jsonl`
  (`gradeCalls()`) and each grade the deck server aborted while it waited in
  `out/grade-aborts.jsonl` (`gradeAborts()`). It exits with the app.
- `tests/fixtures/bin` first on PATH: `claude` (streams a short answer for Ask; answers a
  `/study-card-check` with "No change" after 0.5s, or 3s while `out/slow-card-check` exists),
  `kitty`, `qmd`,
  `omarchy-shell` (records the overviews handed to the bar, so a test never reaches the real one) and
  `omarchy-launch-webapp` (records the explorables opened, `webappCalls()`).

## Layers

- `tests/py`: the wiki service against the fixture study repo: links both ways, graph tags,
  sections, rendering (anchors, wikilinks, code classes, callouts, tables), ranking, the qmd
  output parser, the session log format and numbering, the protocol.
- `tests/unit`: `StudyKeys.js` (every binding in every phase, US and German Shift+digit),
  `Format.js`, `CardHtml.js` (a card's prose and `<pre>` blocks), `Cards.js`, `Graph.js`, `Launch.js` (the prompts and the Ask tool allowlist),
  `NoteEdit.js` (the note editor's list and bold/italic keys),
  `Session.js`, `StudyPages.js`, `Exercise.js` (a code card's lines, indenting, the colours of what is typed, its results in words), `StatusBits.js` (the status line's shared hints and pressure alert), the
  bar's `Model.js`, and `Navigator.qml` (back and forward, links, the order of its signals),
  a QML type that uses no singleton and imports no `qs.*` module, so `import "../../app"` loads it
  without a window (qmltestrunner does not know Quickshell's `qs` modules).
- `tests/app`: `OmvidaTest.qml` is Omvision's harness adapted: the app loads the test file
  through `OMVIDA_TEST`, and tests click and type into the real screens against the real
  backends. Helpers: `click`, `item`, `type`, `key`, `sql` (read the deck), `sqlWrite`,
  `kittyCalls`, `claudeCalls`, `askCalls`, `gradeCalls`, `gradeAborts`, `barOverviews`, `readFile`, `startSession`, `blockOnLeech`, and `repo`
  (this checkout, for the fixture scripts). Tests in a file share
  one app; a file whose tests change the deck resets what it needs in `init()` (tst_study makes
  every card due again), or gets a file of its own (tst_delete deletes cards, from Study and
  from Cards; tst_catchup rewrites and deletes them behind a session's back, as Claude Code
  does, and watches the session catch up; tst_notes writes card notes and past sessions; tst_code
  runs code cards against the deck server's real sandbox, on `seed_deck.py <db> --code`, which also
  suspends every other card).
  tst_cardcode rewrites every card to hold a `<pre>` block and checks it is a `cardFrontCode:<i>` block, coloured by its tag's language and plain without one (`bin/shot -a precode`).
  tst_studypages rates cards and watches the wiki panel's "From study" list and its file.
  tst_restday sets the fixture deck's Easy Days so today is a rest day: Study opens on the offer,
  Enter starts nothing, A studies the share, and nothing more is offered after it; a share the
  deck server refuses (the day changed under the app) reads the day again and retries plain, and
  coming to Study on an overview from another day reads it first (`store.overviewDay`).
  tst_client drives `JsonLineClient.qml` alone against `tests/fixtures/echo-backend.py`, a
  backend that hangs or exits on request: queued calls, the request timeout, a crash. It is an
  app test only because Quickshell's `Process` exists only inside `qs`.

`started()` runs inside the test hook before the event loop turns, so it cannot run a process
(`sql`, `run`); do setup in the test itself.

## objectNames tests rely on

| objectName | control |
|---|---|
| `nav:<screen>` | the rail's icons |
| `searchBox`, `addButton` | the top bar |
| `add:flashcard`, `add:wiki`, `topicField`, `topicSubmit` | the Add menu and its dialog |
| `confirmDialog`, `confirmQuote`, `confirmAccept`, `confirmCancel` (`app.confirmOpen` says whether it is up) | the confirm dialog (Del on Cards and in Study) |
| `statusLine`, `statusMode`, `statusSegment:<i>`, `statusHints` (their row), `statusHint:<label>`, `statusAlert:<i>` | the status line (each has a plain `text`; hints are buttons: `statusHint:keys` on Study, `statusHint:delete` on Cards, `statusHint:explore` on Cards and an open wiki page: omdialog in kitty) |
| `keyHelp:<label>` | Study's key list (Alt+?), its rows: `keyHelp:reveal`, `keyHelp:skip`, `keyHelp:check quality`, `keyHelp:undo rating`, `keyHelp:redo rating`... |
| `toast` (its `text`) | the window's toast |
| `checkSlot`, `checkReport:<i>`, `checkHeadline:<i>`, `checkFront:<i>`, `checkText:<i>`, `checkAsked:<i>`, `checkExtra:<i>`, `checkCard:<i>:<j>`, `checkDismiss:<i>` | Ctrl+Q's results, over the screen above the status line; `checkDismiss` is the ✕ |
| `studyCard` (its `opacity` fades between rated cards), `answerField`, `cardFront`, `cardRecap` (`cardFront` and `cardRecap` name their pieces: prose `<face>Text:<i>`, a `<pre>` block `<face>Code:<i>`, `i` the piece's place in the front), `cardBack`, `suggestionBox`, `suggestionLine` (`verdict`, `reason`) | the study card |
| `rate:<1-4>` (`suggested`, `marked` (picked or taken), `chosen`; its `interval` label), `startSessionButton`, `studyAgainButton` | the study controls |
| `codeCard` (`shaking`, `flashing`: the last check's animation), `codeBrief`, `codeListing`, `codeBlank:<i>`, `codeInk:<i>` (the coloured text over it), `codeVerdict`, `codePicture`, `codeTarget` (a page's), `codeCase:<i>`, `codeActual:<i>`, `codeExpected:<i>`, `codeOutcomes` (a prediction's "a value, or error" line), `codeError`, `codeOutput`, `codeExplain`, `codeResults`, `codeHints`, `codeHint:<i>`, `codeHinting` (one on its way), `codeHintButton`, `codeDiscuss` (the answer's discuss button) | a code card |
| `leechRewrite`, `leechSplit`, `leechDrop`, `leechDropConfirm`, `leechKeep`, `leechContinue` | a leech |
| `summary`, `summaryLine`, `summaryEmpty` (nothing reviewed: caught up, the daily limit, or the rest day's share already studied), `summaryLoad` (the load check's advice, shown only to raise or ease), `related:<path>`, `summaryLapses`, `lapse:<index>` (a lapsed card's row; a click opens its walkthrough) | the session summary |
| `aheadPanel`, `aheadHeadline`, `aheadLine`, `aheadDays`, `studyAheadButton` | a rest day's offer on Study (`study.restDay`, `study.aheadPlan`) |
| `pageTitle`, `wikiFlick`, `pageCardsButton`, `pageAddCards`, `pageExplore:<n>`, `pageDeeper`, `heading:<anchor>` | a wiki page |
| `panelMode:context`, `panelMode:tree`, `tree:<path>`, `sibling:<path>`, `section:<anchor>` | the wiki side panel |
| `folderTitle`, `folder:<path>`, `folderPage:<path>` | a folder |
| `pageCardsFlip`, `flipCard`, `pageCardTile:<card id>` | a page's cards |
| `searchField`, `result:<kind>:<i>`, `deepSearch`, `askView`, `askAnswer`, `askAnswerBlocks`, `askContinue`, `paletteHint:<label>` | search and Ask |
| `stateChip:<state>`, `stateBar:<state>`, `tagChip:<tag>`, `cardFilter`, `filteredCount`, `clearFilters`, `retentionPanel`, `retentionReviews`, `retentionVerdict`, `ratingMix`, `filtersToggle`, `selectedFilters`, `selected:<state|deck|tag>:<value>`, `moreTags`, `cardsAside` | the deck explorer's filters |
| `tagPanel` (`cardsScreen.tagPanelOpen` says whether it is up), `tagPanelField`, `tagPanelList`, `tagRow:<tag>`, `tagPanelSelected:<tag>`, `tagPanelClose` | the deck explorer's tag panel |
| `cardsStage` (its card is `flipCard`, the front `flipFront`), `upNext`, `cardsRestart`, `cardTile:<card id>` | the deck explorer's stage and grid |
| `graphScreen`, `graphAll`, `graphLocal`, `graphView` | the graph |
| `graphRailHandle`, `graphFullScreen`, `graphCollapse`, `graphExpand` | the wiki page's graph rail: its drag edge, its full-screen icon, folding it and opening it again |
| `sidePanelCollapse`, `sidePanelExpand`, `sidePanelHandle` | folding the wiki's side panel, opening it again, its drag edge |
| `studyPages`, `studyPage:<path>`, `studyPageDrop:<path>`, `studyPagesClear` | the side panel's "From study" pages (`app.study.fromStudy.pages`, `FromStudy.qml`) |
| `noteDialog` (`app.noteOpen` says whether it is up), `noteCardFront`, `noteEditor`, `notePreview`, `noteSave`, `noteDelete` | a card's note |
| `summaryNoted`, `summaryFixNotes` | the summary's noted cards |
| `notedChip`, `selected:noted:yes`, `fixNoted`, `stageNote` | the deck explorer's noted filter, its fix, the stage card's note |
| `homeSessions`, `session:<i>` (a row; opens its page), `homeFixAll` | Home's past sessions |
| `sessionScreen`, `sessionCard:<card id>` (a CardTile; a click shows its back), `tileRatings`; the summary's names above | a past session's page |
| `loadChart`, `loadBar:<i>`, `loadCount:<i>` | Home's reviews-by-day chart |
| `loadCheckPanel` (its `whole()` rounds figures), `loadCheckStatus` (forecasting, or not available), `loadCheckRow:<now|heading|goal>`, `loadCheckBar:<key>`, `loadCheckValue:<key>`, `loadCheckNote:<key>`, `loadCheckAdvice`, `loadCheckReason:<i>` | Home's Workload panel (the deck server's `loadCheck`) |
| `homeScreen`, `homeStudyButton`, `homeCardsButton`, `homeWikiButton`, `recent:<path>`, `topic:<path>`, `dueFigure`, `pressureVerdict`, `calibrationVerdict` | home |

## What the tests don't cover

How things look (use `bin/shot`), the live omarchy theme, the bar plugin inside the running
shell (`omarchy plugin validate` checks its manifest and files; `bar/Model.js` is unit-tested),
the real Claude API (grades were checked by hand on 2026-10-30: 1.5–2.5s, sensible reasons), the
real `claude` for Ask, and kitty itself.
