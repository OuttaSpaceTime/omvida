pragma ComponentBehavior: Bound
import QtQuick

import "CardHtml.js" as CardHtml
import "../core/Format.js" as Format
import qs.core
import qs.ui

// A card's front or back. Card text is the simple HTML authored for Anki
// (<br>, <code>, <pre>, <b>, lists), which Qt's rich text draws directly; the
// theme's stylesheet colours code and links. A <pre> block is the exception:
// Qt's rich text puts a grey bar behind each of its lines and has no way to
// colour it, so it is lifted out and drawn as a CodeBlock, highlighted as the
// wiki's code is (CodeHighlight). The language is the block's own
// (<code class="language-ruby">) or else the card's `tags`, which usually name
// it; with neither, the code stays plain.
//
// `proseLines` cuts each run of prose to that many lines, as plain text (Qt
// elides only plain text), for a face that is only a reminder (StudyCard's
// recap). It never cuts a <pre> block: a block is most often a table the
// question is about (rows of `a | b | c`), and a table cut short says as little
// as one run together into a line of plain text, which the recap was at first.
//
// Each piece is named after the face (`<objectName>Text:<i>`,
// `<objectName>Code:<i>`, i its place in the HTML), so whoever names a face
// finds its pieces and the face knows nothing of where it is shown.
Column {
  id: root

  property string html: ""
  property int size: Theme.bodySize
  property color color: Theme.ink
  // The card's tags, for a block that names no language. A face with none
  // (a code card's brief, an explanation) is as plain as before.
  property var tags: []
  property int proseLines: 0 // 0: the whole of it, as rich text

  spacing: Theme.spaceMd

  Repeater {
    model: CardHtml.split(root.html)
    delegate: Loader {
      id: piece
      required property var modelData
      required property int index
      width: root.width
      sourceComponent: piece.modelData.kind === "code" ? codeBlock : root.proseLines > 0 ? plainProse : prose

      Component {
        id: prose
        UiText {
          objectName: root.objectName + "Text:" + piece.index
          textFormat: Text.RichText
          text: Theme.richTextStyle + piece.modelData.html
          wrapMode: Text.Wrap
          font.pixelSize: root.size
          color: root.color
          lineHeight: Theme.proseLineHeight
          // Card HTML has no wiki: links (the wiki service never renders it).
          onLinkActivated: function(link) { if (Format.isExternalUrl(link)) Qt.openUrlExternally(link) }
        }
      }
      // Cut: plain text, its entities decoded.
      Component {
        id: plainProse
        UiText {
          objectName: root.objectName + "Text:" + piece.index
          text: Format.stripHtml(piece.modelData.html)
          wrapMode: Text.Wrap
          maximumLineCount: root.proseLines
          elide: Text.ElideRight
          font.pixelSize: root.size
          color: root.color
          lineHeight: Theme.proseLineHeight
        }
      }
      Component {
        id: codeBlock
        CodeBlock {
          objectName: root.objectName + "Code:" + piece.index
          html: CodeHighlight.html(piece.modelData.text, piece.modelData.lang, root.tags)
          code: piece.modelData.text
          lang: piece.modelData.lang
        }
      }
    }
  }
}
