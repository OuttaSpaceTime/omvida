pragma ComponentBehavior: Bound
import QtQuick

import "../core/Format.js" as Format
import "../core/Launch.js" as Launch
import qs.app
import qs.core
import qs.ui

// The end of a session: what was studied and how it went, the cards that
// lapsed with a walkthrough for each, the wiki pages connected to those
// cards (/study Phase 4), and the way on.
//
// It takes what it shows rather than a StudySession, because a past
// session's page shows it too (SessionScreen, `past`): the same view, minus
// today's streak and the ways on, which belong to a session just finished.
//
// The lapsed cards are rows like the related pages', one card a line, its
// front elided to the width. They were once a red "Lapses: a; b; c" line
// with a "/study-walkthrough <front>" button per card under it: the same
// fronts twice, cut short mid-word, a red paragraph that read as a wall.
//
// Quiet, like the card before it: sections apart by hairlines, faint small
// caps labels, and its actions as plain words (PlainButton). The status line
// says DONE with the count, duration and accuracy, and carries the same ways
// on as key hints (Enter studies again).
Column {
  id: root
  objectName: "summary"

  required property App app
  property var summaryData: null   // Session.summary
  property var info: null          // startSession's result, for an empty session
  property var leeches: []
  property var noted: []
  property var related: []
  property bool past: false
  // A rest day offers no other session: Study's AheadPanel, below, has the way on.
  property bool restDay: false
  signal again()
  spacing: Theme.spaceXl

  // An empty session is "caught up" only if the daily review limit held nothing back;
  // an empty one ahead found today's share already studied.
  UiText {
    objectName: "summaryEmpty"
    visible: root.summaryData !== null && root.summaryData.reviews === 0
    text: !root.info || root.info.total !== 0 ? "Nothing was reviewed."
      : root.info.ahead ? "Nothing left to study ahead today."
      : root.info.reviewsHeldBack > 0
        ? "Daily review limit reached: " + Format.plural(root.info.reviewsHeldBack, "due card") + " held back until tomorrow."
        : "Nothing due. You're all caught up."
    font.pixelSize: Theme.subtitleSize
  }

  Column {
    visible: root.summaryData !== null && root.summaryData.reviews > 0
    spacing: Theme.spaceSm
    UiText {
      objectName: "summaryLine"
      text: root.summaryData ? Format.sessionHeadline(root.summaryData) : ""
      font.pixelSize: Theme.headingSize
    }
    UiText {
      text: root.summaryData
        ? "Accuracy " + Format.pct(root.summaryData.accuracy)
          + (!root.past && root.app.store.overview && root.app.store.overview.streak > 0 ? " · " + Format.plural(root.app.store.overview.streak, "day") + " streak" : "")
          + (root.summaryData.overrides > 0 ? " · " + Format.plural(root.summaryData.overrides, "suggestion") + " overridden" : "")
        : ""
      color: Theme.secondaryInk
    }
    UiText {
      visible: root.leeches.length > 0
      width: root.width
      wrapMode: Text.Wrap
      text: "Leeches: " + root.leeches.join("; ")
      font.pixelSize: Theme.bodySmallSize
      color: Theme.orangeText
    }
  }

  // The load check's advice, when it has one to give (raise or ease the
  // limit in Anki): the end of a session is when the last weeks are freshest
  // in mind. Hold says nothing here; Home's Workload panel always shows it.
  // Hidden while the check after the session is on its way, so it never
  // shows the advice from before the session.
  UiText {
    objectName: "summaryLoad"
    readonly property var advice: root.app.store.loadCheck ? root.app.store.loadCheck.advice : null
    visible: !root.past && !root.app.store.loadCheckRunning && advice !== null && advice.verdict !== "hold"
    width: root.width
    wrapMode: Text.Wrap
    text: advice ? advice.headline : ""
    font.pixelSize: Theme.bodySmallSize
    color: advice ? Theme.verdictColor(advice.verdict) : Theme.faint
  }

  // The cards noted during the session (Ctrl+N), and the fix session for
  // them, which is the reason they were noted rather than fixed then.
  Row {
    visible: root.noted.length > 0
    spacing: Theme.spaceMd
    UiText {
      objectName: "summaryNoted"
      text: "Noted " + Format.plural(root.noted.length, "card")
      font.pixelSize: Theme.bodySmallSize
      color: Theme.accentColor
      anchors.verticalCenter: parent.verticalCenter
    }
    PlainButton {
      objectName: "summaryFixNotes"
      label: "fix them in claude"
      tint: Theme.accentColor
      anchors.verticalCenter: parent.verticalCenter
      onActivated: root.app.fixNotes(root.noted)
    }
  }

  Rectangle {
    visible: root.summaryData !== null && root.summaryData.reviews > 0
    width: parent.width
    height: Theme.hairlineWidth
    color: Theme.hairline
  }

  // What lapsed, each card a row that opens its walkthrough (the skill, in
  // kitty). Lapses are only Agains on cards in review (Session.isLapse): a
  // new card's Again is part of learning it.
  Column {
    objectName: "summaryLapses"
    visible: root.summaryData !== null && root.summaryData.lapses.length > 0
    width: parent.width
    spacing: Theme.spaceSm
    SectionLabel { text: root.summaryData ? "Lapsed · " + root.summaryData.lapses.length : "" }
    Repeater {
      model: root.summaryData ? root.summaryData.lapses.slice(0, Config.summaryLapseRows) : []
      delegate: ListRow {
        id: lapseRow
        required property var modelData
        required property int index
        objectName: "lapse:" + lapseRow.index
        width: root.width
        title: lapseRow.modelData
        note: "walk through in claude"
        onActivated: root.app.launch(Launch.skillArgv(Paths.studyDir, "Omvida · Walkthrough", "/study-walkthrough", lapseRow.modelData, ""), "Opened Claude Code")
      }
    }
    UiText {
      visible: root.summaryData !== null && root.summaryData.lapses.length > Config.summaryLapseRows
      text: root.summaryData ? "and " + (root.summaryData.lapses.length - Config.summaryLapseRows) + " more" : ""
      font.pixelSize: Theme.bodySmallSize
      color: Theme.faint
    }
  }

  // /study Phase 4: pages connected to what was actually studied.
  Column {
    visible: root.summaryData !== null && root.summaryData.reviews > 0
    width: parent.width
    spacing: Theme.spaceSm
    SectionLabel { text: "Related pages" }
    UiText {
      visible: root.related.length === 0
      text: "Nothing in the wiki maps to these cards."
      font.pixelSize: Theme.bodySmallSize
      color: Theme.faint
    }
    Repeater {
      model: root.related
      delegate: ListRow {
        id: relatedRow
        required property var modelData
        objectName: "related:" + relatedRow.modelData.path
        width: root.width
        title: relatedRow.modelData.title
        topic: relatedRow.modelData.path.split("/").slice(0, -1).join("/")
        badge: relatedRow.modelData.lapsed > 0 ? "includes a lapse" : ""
        note: relatedRow.modelData.via === "cards" ? Format.plural(relatedRow.modelData.cards, "card") + " from this session" : "shares a tag"
        onActivated: root.app.nav.openPage(relatedRow.modelData.path, "")
      }
    }
  }

  Rectangle { visible: !root.past; width: parent.width; height: Theme.hairlineWidth; color: Theme.hairline }

  Row {
    visible: !root.past
    spacing: Theme.spaceXl
    PlainButton {
      objectName: "studyAgainButton"
      visible: !root.restDay
      keys: "enter"
      label: "start another session"
      tint: Theme.accentColor
      onActivated: root.again()
    }
    PlainButton { label: "browse the wiki"; onActivated: root.app.nav.setScreen("wiki") }
    PlainButton { label: "home"; onActivated: root.app.nav.setScreen("home") }
  }
}
