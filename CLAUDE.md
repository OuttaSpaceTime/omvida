# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

Omvida is a standalone Quickshell (QML) app for the study wiki (`~/Code/study/wiki`) and its
flashcards (agentic-spaced-repetition), with a study loop graded by the Claude API (through the deck server). It is Omvision's sibling
and copies its practices; `~/Code/omvision/CLAUDE.md` has their history.

## Running and verifying

- **Never open the app on the user's desktop to test a change**, and never point a test at
  real data. Everything runs offscreen in a sandbox (`bin/sandbox`): a fixture study repo, a
  fixture deck built from agentic-spaced-repetition's own schema, and fake `claude`, `kitty`, `qmd`,
  `omarchy-shell` and `omarchy-launch-webapp` first on PATH.
- `bin/check` runs everything a change should pass: lint (against `.qmllint-baseline`), the
  no-pixel-numbers rule, the no-scrim rule, the import layers, an offscreen load, `omarchy plugin validate` on `bar/`, and `bin/test`.
  Run it before you stop.
- `bin/test` has three layers: `py` (the wiki service, pytest), `unit` (the pure JS modules,
  qmltestrunner) and `app` (the real app driven from inside `qs`). `bin/test app study` runs
  one file. See `docs/testing.md`.
- Screenshots: `bin/shot` (fixtures, offscreen). Read every PNG. `bin/shot -R` shows your
  real wiki and deck read-only, and refuses anything that could write.
- A change to what a key or click does comes with an app test; a change to a JS module or the
  wiki service, with a unit or pytest case. Keep the objectNames in `docs/testing.md`.
- The deck server is agentic-spaced-repetition's (`src/app/`); its tests are `npm test` there. Changing
  the protocol means changing both repos.

## Where things are

QML is in folders by feature (`home/ study/ study/code/ cards/ wiki/ graph/ search/ add/
notes/`), around shared ones (`app/` the window and its parts, `core/` settings, transport,
`Format.js`, `Launch.js`, `ui/` building blocks, `content/` card and page drawing,
`overview/` the deck overview panels, `chrome/` the bars). `omvida.qml` stays at the root.
Imports go `core ← ui ← content, overview ← features, chrome ← app`, as `import qs.<folder>`
(a `.js` by relative path); `bin/check layers` stops an import going up below the features.
A new file goes in its feature's folder, or the lowest shared one when several use it.
`docs/architecture.md`, "Where things are", has the tree and the why.

## Rules

- Read `docs/layout-rules.md` before UI work. Colours, type and spacing come from `Theme.qml`;
  never type a pixel number (`bin/check px`; `// check: allow-px <reason>` for the exceptions).
- No business rule lives here. Pressure, calibration, scheduling, leeches and the grading
  rubric are agentic-spaced-repetition's; the wiki's link resolution mirrors the study repo's viewer
  (`backend/omvida_backend/wiki.py` says which rules). Show verdicts verbatim; never recompute.
- A code card's verdict and rating are the deck server's (agentic-spaced-repetition's `exercises.ts`), after Execute
  Program: the app shows them. So is a hint (Ctrl+H, `hintExercise`, a nudge from Claude; a pass after one rates Hard). It never compares an answer itself, and never asks for a rating on one: a second Shift+Enter moves on from the result, and that is all it says. The keycaps appear only on one brought back by Ctrl+Z, to correct a rating by hand.
- The app never edits cards or wiki pages. Those go through Claude Code skills in kitty
  (`Launch.js`), which own the content rules; Ctrl+Q's quality check is the same, a skill
  (`/study-card-check`) run headless (`CardCheck.qml`). The only writes the app makes are reviews (and undoing them, Ctrl+Z in Study),
  leech decisions (keep, delete), deleting a card (Del on Cards or in Study) and card notes
  (Ctrl+N in Study, N on Cards: what to fix later, never the card itself) through the deck
  server, the study log entry through the wiki service (which calls the study repo's `studykit/session_log.py`, the one log writer; `backend/omvida_backend/logs.py` only decides the Study entry's fields), and the wiki panel's "From study" list, a state file of the app's own
  (`~/.local/state/omvida/study-pages.json`, through the wiki service, `study_pages.py`). Fixing a noted card is a skill's
  job too: "fix all" hands the noted cards to one Claude Code session, the study repo's
  `/study-fix-notes` (`Launch.fixNotesArgv`).
- Wiring (`docs/architecture.md`, "The parts"): a screen or dialog declares
  `required property App app` (typed, so qmllint checks every `app.` it writes), never
  `property var app`; a widget below a screen takes only what it shows and signals what was
  clicked; a logic object (`Navigator`, `StudySession`, `CodeAttempt`, `FromStudy`) holds no `app` and signals what it
  wants of the window; navigation is `app.nav`; a study phase's meaning is a property on
  `StudySession`, not a list of phases in a view. `Theme.qml` is looks, `Config.qml` timing
  and limits.
- No modal, palette or sheet dims the window behind it: no scrim, no translucent layer.
  `docs/layout-rules.md` rule 10; `bin/check noscrim` enforces it.
- Don't name a QML file after a QtQuick.Controls type (`Button`, `Dialog`...): in a file that
  imports Controls, the Controls type wins. That is why ours are `ActionButton` and `Modal`.
- Don't import a JS module as `Keys` (or any attached-property name): it shadows
  `Keys.onPressed`.
- Quickshell's `FileView` caveats in Omvision's CLAUDE.md apply if you add one.
- Comments explain *why*, in prose, including rejected alternatives. Keep them current.

## Deploying

`bar/` is installed as a symlink, `~/.config/omarchy/plugins/omvida.bar`, managed by chezmoi
(`~/Code/system`), as are the desktop entry, the icon and the theme hook. Edit the chezmoi
source, check `chezmoi diff`, and leave `chezmoi apply` to the user.
