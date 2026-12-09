pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls

import "../core/Format.js" as Format
import "../chrome/StatusBits.js" as StatusBits
import "../wiki/WikiTree.js" as WikiTree
import "../study/Session.js" as Session
import qs.app
import qs.core
import qs.overview
import qs.ui

// Home: what to do now, then the Next.js viewer's dashboard (last studied
// pages, recently updated pages, the topics).
//
// The top is the bar overlay's "Glance", so the overlay and its in-app twin
// read alike: the figure, the verdict and the deck's maturity
// (ProgressPanel), then one filled action beside square icon buttons. No list
// of the reviews waiting: their fronts, cut to one line, said less than the
// count, and Study shows them one at a time anyway. Sections are parted by a
// hairline and a small caption, not boxes: a boxed top panel makes the rest
// of the page look like an afterthought.
//
// The screen's title, its counts ("52 pages · 14 topics...") and its keys are
// in the window's status line: the mode block already says where you are, and
// the figure is the screen's subject.
Item {
  id: root
  objectName: "homeScreen"

  required property App app
  readonly property var index: app.store.wikiIndex
  readonly property var overview: app.store.overview
  readonly property Store store: app.store

  // ---- the window's status line ---------------------------------------------
  readonly property var statusSegments: root.index ? [{
    text: Format.plural(root.index.pages.length, "page") + " · "
          + Format.plural(root.index.tree.folders.length, "topic") + " · "
          + Format.plural(root.index.graph.links.length, "link")
          + (root.overview ? " · " + Format.plural(root.overview.totalCards, "card") : "")
  }] : []
  readonly property var statusHints: [StatusBits.study(root.app)]

  GlideFlickable {
    id: flick
    anchors.fill: parent
    contentHeight: col.implicitHeight + Theme.space3xl * 2 + root.app.checkCover
    ScrollBar.vertical: ScrollBar {}

    Column {
      id: col
      x: Theme.pageX(root.width)
      y: Theme.space3xl
      width: Theme.pageWidth(root.width)
      spacing: Theme.sectionGap

      // ---- now: the Glance -------------------------------------------------------
      Column {
        width: parent.width
        spacing: Theme.spaceXl

        ProgressPanel {
          width: parent.width
          overview: root.overview
        }

        // One filled action, the way forward, and the deck beside it as a
        // square icon (the overlay's footer).
        Column {
          width: parent.width
          spacing: Theme.spaceLg
          Rectangle { width: parent.width; height: Theme.hairlineWidth; color: Theme.hairline }
          Row {
            spacing: Theme.spaceSm
            ActionButton {
              objectName: "homeStudyButton"
              filled: true
              prominent: true
              // A rest day's Study offers studying ahead and starts nothing, so no "now".
              label: root.overview && root.overview.pressure.flashcardsDue > 0 && !root.overview.ahead ? "Study now" : "Study"
              onActivated: root.app.startStudy()
            }
            ActionButton {
              objectName: "homeCardsButton"
              prominent: true
              icon: "cards"
              tip: "Browse the deck"
              onActivated: root.app.nav.setScreen("cards")
            }
            ActionButton {
              objectName: "homeWikiButton"
              prominent: true
              icon: "wiki"
              tip: "Read the wiki"
              onActivated: root.app.nav.setScreen("wiki")
            }
          }
        }
      }

      LoadChart {
        width: parent.width
        overview: root.overview
      }

      // ---- past sessions ------------------------------------------------------
      // The last few sessions, each a row of figures that opens its page
      // (SessionScreen). "fix all" hands every open note to one
      // Claude Code session (app.fixNotes), which resolves each as it goes;
      // the list then loses them on the deck's next reload.
      Column {
        objectName: "homeSessions"
        visible: root.store.sessions.length > 0 || root.store.noteCount > 0
        width: parent.width
        Item {
          width: parent.width
          height: sessionsLabel.implicitHeight
          SectionLabel { id: sessionsLabel; width: parent.width; divided: true; text: "Past sessions" }
          PlainButton {
            objectName: "homeFixAll"
            visible: root.store.noteCount > 0
            // Its words end on the column's right edge, as the rows' notes do.
            anchors.right: parent.right
            y: sessionsLabel.topPadding + (sessionsLabel.implicitHeight - sessionsLabel.topPadding - sessionsLabel.bottomPadding - height) / 2
            icon: "pencil"
            label: "fix all · " + Format.plural(root.store.noteCount, "note")
            tint: Theme.accentColor
            onActivated: root.app.fixNotes(null)
          }
        }
        // One row a session, its figures only (new cards among them, when
        // there were any): what it lapsed is on its page, a click away. The lapses are the one figure in colour,
        // since they are what a session leaves to do.
        Repeater {
          model: root.store.sessions
          delegate: ListRow {
            id: sessionRow
            required property var modelData
            required property int index
            readonly property var s: sessionRow.modelData
            readonly property int noted: root.store.notedIds(sessionRow.s.noted).length
            readonly property string minutes: Format.durationText(Session.summary(Session.fromPast(sessionRow.s)).minutes)
            objectName: "session:" + sessionRow.index
            width: col.width
            title: Format.sessionWhen(sessionRow.s.startTime)
            badge: sessionRow.s.lapses.length > 0 ? Format.plural(sessionRow.s.lapses.length, "lapse") : ""
            badgeColor: Theme.redText
            note: [Format.plural(sessionRow.s.cardsReviewed, "review"),
                   sessionRow.s.newCards > 0 ? sessionRow.s.newCards + " new" : "", sessionRow.minutes,
                   "accuracy " + Format.pct(sessionRow.s.accuracy),
                   sessionRow.noted > 0 ? sessionRow.noted + " noted" : ""].filter(function(t) { return t !== "" }).join(" · ")
            onActivated: root.app.nav.openSession(sessionRow.s.id)
          }
        }
      }

      // ---- workload -----------------------------------------------------------
      // Below past sessions, which are what Home is acted on from: the
      // workload is read now and then, its advice changes over weeks.
      LoadCheckPanel {
        width: parent.width
        check: root.store.loadCheck
        failed: root.store.loadCheckError
      }

      // ---- last studied -----------------------------------------------------
      Column {
        width: parent.width
        SectionLabel { divided: true; text: "Last studied" }
        UiText {
          visible: root.store.recentPages.length === 0
          topPadding: Theme.spaceXs
          text: "No recent reviews touch a wiki page yet."
          font.pixelSize: Theme.bodySmallSize
          color: Theme.faint
        }
        Repeater {
          model: root.store.recentPages
          delegate: ListRow {
            id: recentRow
            required property var modelData
            objectName: "recent:" + recentRow.modelData.path
            width: col.width
            title: recentRow.modelData.title
            topic: recentRow.modelData.folder
            badge: Format.plural(recentRow.modelData.cards, "card")
            note: Format.ago(recentRow.modelData.lastStudied)
            onActivated: root.app.nav.openPage(recentRow.modelData.path, "")
          }
        }
      }

      // ---- recently updated -------------------------------------------------
      Column {
        width: parent.width
        SectionLabel { divided: true; text: "Recently updated" }
        Repeater {
          model: root.index ? root.index.pages.slice().sort(function(a, b) {
            return b.updated < a.updated ? -1 : b.updated > a.updated ? 1 : 0
          }).slice(0, 8) : []
          delegate: ListRow {
            id: updatedRow
            required property var modelData
            width: col.width
            title: updatedRow.modelData.title
            topic: updatedRow.modelData.folder
            note: updatedRow.modelData.updated
            onActivated: root.app.nav.openPage(updatedRow.modelData.path, "")
          }
        }
      }

      // ---- topics -------------------------------------------------------------
      Column {
        width: parent.width
        spacing: Theme.spaceSm
        SectionLabel { divided: true; text: "Topics" }
        // Every tile as tall as a full one (its name and three pages), so the
        // grid reads as rows of equal cards, not a ragged wall. Measured off
        // this unseen copy of a full tile rather than taken as the tallest
        // tile shown: that would leave every tile short whenever no topic
        // happened to have three pages, and follows the theme's font sizes
        // without a typed height. Positioners skip an invisible item, so it
        // takes no room in the column.
        Column {
          id: fullTile
          visible: false
          spacing: Theme.spaceXs
          UiText { text: "Topic" }
          Repeater {
            model: 3
            delegate: UiText { text: "Page"; font.pixelSize: Theme.captionSize }
          }
        }
        // A tile is a hairline over its words, not a filled box: a wall of
        // fourteen bordered boxes was the loudest thing on the page. The rule
        // in the topic's colour keeps the grid readable as tiles.
        Grid {
          id: grid
          width: parent.width
          columns: Math.max(1, Math.floor((width + Theme.spaceMd) / (Theme.cardGridCellWidth * 0.75)))
          columnSpacing: Theme.spaceXl
          rowSpacing: Theme.spaceSm
          readonly property real cellWidth: (width - columnSpacing * (columns - 1)) / columns
          Repeater {
            model: root.index ? root.index.tree.folders : []
            delegate: Rectangle {
              id: topicTile
              required property var modelData
              objectName: "topic:" + topicTile.modelData.path
              width: grid.cellWidth
              height: fullTile.implicitHeight + Theme.spaceMd * 2
              color: tArea.containsMouse ? Theme.hoverFill : "transparent"
              // First child: tst_wiki measures the tile's padding off it.
              Column {
                id: tcol
                y: Theme.spaceMd
                width: parent.width
                spacing: Theme.spaceXs
                Row {
                  width: parent.width
                  spacing: Theme.spaceSm
                  UiText { text: topicTile.modelData.name; color: Theme.topicColor(topicTile.modelData.path) }
                  UiText { text: topicTile.modelData.count; font.pixelSize: Theme.captionSize; color: Theme.faint; anchors.verticalCenter: parent.verticalCenter }
                }
                Repeater {
                  model: WikiTree.collectPages(topicTile.modelData).sort(function(a, b) { return a.title < b.title ? -1 : 1 }).slice(0, 3)
                  delegate: UiText {
                    id: topicPage
                    required property var modelData
                    width: tcol.width
                    text: topicPage.modelData.title
                    elide: Text.ElideRight
                    font.pixelSize: Theme.captionSize
                    color: Theme.dim
                  }
                }
              }
              Rectangle {
                width: parent.width
                height: Theme.hairlineWidth
                color: Theme.alpha(Theme.topicColor(topicTile.modelData.path), 0.5)
              }
              MouseArea {
                id: tArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.app.nav.openFolder(topicTile.modelData.path)
              }
            }
          }
        }
      }
    }
  }
}
