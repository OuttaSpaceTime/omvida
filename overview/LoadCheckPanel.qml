pragma ComponentBehavior: Bound
import QtQuick

import qs.core
import qs.ui

// The workload: what the last 30 days asked, where the deck's load settles
// under Anki's New cards/day, and the deck server's advice on that limit
// (agentic-spaced-repetition's `loadCheck`, core/load). Every figure and the
// advice come from the server as they are; nothing here weighs or rounds
// beyond whole numbers for reading. The figures are calendar days' averages,
// skipped days included, as the forecast skips days at the measured rate; a
// day of study holds more, which the forecast line says too.
Column {
  id: root
  objectName: "loadCheckPanel"
  spacing: Theme.spaceSm

  // The deck server's load check, or null while it loads (the day's first
  // check runs a forecast of a few seconds).
  property var check: null
  // The last read's error, or "": said instead of "forecasting…", which would otherwise stay for good.
  property string failed: ""
  readonly property var measured: root.check ? root.check.measured : null
  readonly property var current: root.check ? root.check.current : null
  readonly property var advice: root.check ? root.check.advice : null

  // Whole numbers read best; under 1 a whole number says 0, so one decimal there.
  function whole(n) { return n === null || n === undefined ? "–" : n > 0 && n < 1 ? n.toFixed(1) : String(Math.round(n)) }

  Item {
    width: parent.width
    height: title.implicitHeight
    SectionLabel { id: title; width: parent.width; divided: true; text: "Workload · " + (root.measured ? root.measured.windowDays : 30) + " days" }
    UiText {
      objectName: "loadCheckTarget"
      visible: root.check !== null
      anchors.right: parent.right
      anchors.baseline: title.baseline
      text: root.check ? "target " + root.check.rules.targetReviewsPerDay + " a day" : ""
      font.pixelSize: Theme.captionSize
      color: Theme.faint
    }
  }

  // The last weeks: the figure, then the time and the days studied.
  Item {
    width: parent.width
    height: Math.max(figure.height, facts.y + facts.height)
    UiText {
      id: figure
      objectName: "loadCheckFigure"
      text: root.measured ? root.whole(root.measured.reviewsPerDay) : "–"
      font.pixelSize: Theme.headingSize
      font.bold: true
      color: root.check ? Theme.foreground : Theme.faint
    }
    UiText {
      id: facts
      objectName: "loadCheckFacts"
      x: figure.width + Theme.spaceMd
      width: parent.width - x
      wrapMode: Text.Wrap
      anchors.baseline: figure.baseline
      // Study days as the advice counts them: rest days (Easy Days at Minimum) apart.
      text: !root.measured ? (root.failed !== "" ? "not available: " + root.failed : "forecasting…")
        : "reviews a day"
          + (root.measured.minutesPerDay !== null ? " · " + root.whole(root.measured.minutesPerDay) + " min" : "")
          + " · studied " + root.measured.plannedDaysStudied + " of " + root.measured.plannedDays + " study days"
      font.pixelSize: Theme.bodySmallSize
      color: root.check ? Theme.secondaryInk : Theme.faint
    }
  }

  // Where it settles: the current limit, then one either side.
  UiText {
    objectName: "loadCheckForecast"
    visible: root.current !== null
    width: parent.width
    wrapMode: Text.Wrap
    text: root.current
      ? "New cards/day " + root.current.newPerDay + ": about " + root.whole(root.current.nextMonth)
        + " a day next month, settling at " + root.whole(root.current.settlesAt)
        + " (" + root.whole(root.current.settlesPerStudyDay) + " on a day you study)"
      : ""
    font.pixelSize: Theme.bodySmallSize
  }
  Flow {
    objectName: "loadCheckOptions"
    visible: root.check !== null && root.check.forecasts.length > 1
    width: parent.width
    spacing: Theme.spaceLg
    Repeater {
      model: root.check ? root.check.forecasts : []
      delegate: UiText {
        id: option
        required property var modelData
        objectName: "loadCheckOption:" + option.modelData.newPerDay
        text: option.modelData.newPerDay + " a day → " + root.whole(option.modelData.settlesAt)
        font.pixelSize: Theme.captionSize
        font.bold: root.current !== null && option.modelData.newPerDay === root.current.newPerDay
        color: Theme.dim
      }
    }
  }

  // The advice, verbatim, and what decided it.
  UiText {
    objectName: "loadCheckAdvice"
    visible: root.advice !== null
    width: parent.width
    wrapMode: Text.Wrap
    text: root.advice ? root.advice.headline : ""
    font.pixelSize: Theme.bodySmallSize
    color: root.advice ? Theme.verdictColor(root.advice.verdict) : Theme.faint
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
      font.pixelSize: Theme.captionSize
      color: Theme.dim
    }
  }
}
