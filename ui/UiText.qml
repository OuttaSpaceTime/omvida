import QtQuick
import qs.core

// Text in the app's face: body size and ink unless told otherwise. Every
// label and line of prose uses it, so the font is set in one place.
//
// Plain text unless told otherwise, too. Qt's default, AutoText, guesses rich
// text from anything that looks like a tag, and much of what the app shows is
// card text with its entities decoded (Format.stripHtml): a card asking about
// `<a href="/about">` became a link from there to the end of the line. Every
// label that means markup (the grade line, the chart's legend, a card face)
// says so with its own textFormat.
Text {
  font.family: Theme.fontFamily
  font.pixelSize: Theme.bodySize
  color: Theme.ink
  textFormat: Text.PlainText
}
