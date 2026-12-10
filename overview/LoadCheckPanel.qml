pragma ComponentBehavior: Bound
import QtQuick

import qs.core
import qs.ui

// The workload, as three bars on one scale: Now (the last 30 days' reviews
// a day), Heading (where the load settles under Anki's New cards/day) and
// Goal (Config.loadTarget). Then the deck server's advice on that limit, a
// plain sentence, and why, a sentence each. Everything comes from the deck
// server's load check (agentic-spaced-repetition core/load) as it is; the
// app only lays it out and rounds figures for reading.
//
// It was a line of figures, "New cards/day 5: about 20 a day next month,
// settling at 20 (30 on a day you study)", a row of "4 a day → 19" per limit
// weighed and terse reasons ("the backlog cap, not the limit, decides
// intake"): the developer found it neither nice nor easy to read
// (2026-12-10). Bars answer the question it is for, how far from the goal,
// at a glance; the limits weighed are the advice's business, which says what
// they decided.
//
// The bars share the Reviews by day chart's colours: studied grey for what
// was, the accent for what is expected, and the goal an outline to reach.
Column {
  id: root
  objectName: "loadCheckPanel"
  spacing: Theme.spaceLg

  // The deck server's load check, or null while it loads (the day's first
  // check runs a forecast of a few seconds).
  property var check: null
  // The last read's error, or "": said instead of "forecasting…", which would otherwise stay for good.
  property string failed: ""
  readonly property var measured: root.check ? root.check.measured : null
  readonly property var current: root.check ? root.check.current : null
  readonly property var advice: root.check ? root.check.advice : null
  readonly property int goal: root.check ? root.check.rules.targetReviewsPerDay : Config.loadTarget
  readonly property color studiedColor: Qt.tint(Theme.background, Theme.alpha(Theme.foreground, 0.45))

  // Whole numbers read best; under 1 a whole number says 0, so one decimal there.
  function whole(n) { return n === null || n === undefined ? "–" : n > 0 && n < 1 ? n.toFixed(1) : String(Math.round(n)) }

  // Read from `check` itself, not `measured` and `current`: those are bindings
  // of their own, and for an instant after a new check they still hold null.
  readonly property var rows: !root.check ? [] : [
    {
      key: "now", label: "Now", value: root.check.measured.reviewsPerDay, color: root.studiedColor,
      note: "the last " + root.check.measured.windowDays + " days"
        + (root.check.measured.minutesPerDay !== null ? " · " + root.whole(root.check.measured.minutesPerDay) + " min a day" : "")
        + " · studied on " + root.check.measured.plannedDaysStudied + " of " + root.check.measured.plannedDays + " study days"
    },
    {
      key: "heading", label: "Heading", value: root.check.current.settlesAt, color: Theme.accentColor,
      note: "where it settles with " + root.check.current.newPerDay + " new cards a day"
        + " · " + root.whole(root.check.current.settlesPerStudyDay) + " on the days you study"
    },
    { key: "goal", label: "Goal", value: root.goal, color: "transparent", note: "" }
  ]
  readonly property real scaleMax: !root.check ? 1 : Math.max(1, root.goal, root.check.measured.reviewsPerDay, root.check.current.settlesAt)

  SectionLabel { width: parent.width; divided: true; text: "Workload · reviews a day" }

  // Before the first read, or after a failed one: one line saying which.
  UiText {
    objectName: "loadCheckStatus"
    visible: root.check === null
    width: parent.width
    wrapMode: Text.Wrap
    text: root.failed !== "" ? "Not available: " + root.failed : "forecasting…"
    font.pixelSize: Theme.bodySmallSize
    color: Theme.faint
  }

  // The labels' column and the figures' room are measured from the widest
  // each can be, so a bar never runs into its figure (layout rule 4).
  TextMetrics { id: labelMetrics; font.pixelSize: Theme.bodySmallSize; text: "Heading" }
  TextMetrics { id: figureMetrics; font.pixelSize: Theme.bodySize; font.bold: true; text: "000" }

  Column {
    visible: root.check !== null
    width: parent.width
    spacing: Theme.spaceMd

    Repeater {
      model: root.rows
      delegate: Item {
        id: row
        required property var modelData
        readonly property real labelWidth: labelMetrics.advanceWidth + Theme.spaceLg
        readonly property real barRoom: Math.max(0, root.width - row.labelWidth - figureMetrics.advanceWidth - Theme.spaceSm)
        objectName: "loadCheckRow:" + row.modelData.key
        width: root.width
        height: Math.max(label.height, figure.height) + (note.visible ? Theme.spaceXxs + note.height : 0)

        UiText {
          id: label
          text: row.modelData.label
          font.pixelSize: Theme.bodySmallSize
          color: Theme.secondaryInk
        }
        Rectangle {
          id: bar
          objectName: "loadCheckBar:" + row.modelData.key
          x: row.labelWidth
          anchors.verticalCenter: label.verticalCenter
          width: Math.max(Theme.hairlineWidth, row.barRoom * row.modelData.value / root.scaleMax)
          height: Theme.spaceSm
          color: row.modelData.color
          border.width: row.modelData.key === "goal" ? Theme.hairlineWidth : 0
          border.color: Theme.dim
        }
        UiText {
          id: figure
          objectName: "loadCheckValue:" + row.modelData.key
          x: bar.x + bar.width + Theme.spaceSm
          anchors.verticalCenter: label.verticalCenter
          text: root.whole(row.modelData.value)
          font.pixelSize: Theme.bodySize
          font.bold: row.modelData.key !== "goal"
          color: row.modelData.key === "goal" ? Theme.dim : Theme.foreground
        }
        UiText {
          id: note
          objectName: "loadCheckNote:" + row.modelData.key
          visible: row.modelData.note !== ""
          x: row.labelWidth
          y: Math.max(label.height, figure.height) + Theme.spaceXxs
          width: root.width - row.labelWidth
          wrapMode: Text.Wrap
          text: row.modelData.note
          font.pixelSize: Theme.captionSize
          color: Theme.dim
        }
      }
    }
  }

  // The advice: what to do, then why. Sentences from the deck server, verbatim.
  Column {
    visible: root.advice !== null
    width: parent.width
    spacing: Theme.spaceXs

    UiText {
      objectName: "loadCheckAdvice"
      width: parent.width
      wrapMode: Text.Wrap
      text: root.advice ? root.advice.headline : ""
      font.pixelSize: Theme.bodySize
      font.bold: true
      // Hold is the usual answer and nothing to warn of: plain ink, not the verdicts' dim.
      color: !root.advice ? Theme.faint : root.advice.verdict === "hold" ? Theme.foreground : Theme.verdictColor(root.advice.verdict)
    }
    Repeater {
      model: root.advice ? root.advice.reasons : []
      delegate: UiText {
        id: reason
        required property string modelData
        required property int index
        objectName: "loadCheckReason:" + reason.index
        width: root.width
        wrapMode: Text.Wrap
        text: reason.modelData
        font.pixelSize: Theme.bodySmallSize
        color: Theme.secondaryInk
      }
    }
  }
}
