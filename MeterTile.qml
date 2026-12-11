import QtQuick
import QtQuick.Layouts
import qs.Commons as Theme
import qs.Ui as Ui

Ui.BorderSurface {
  id: root
  property string title: ""
  property string value: "—"
  property string badge: ""
  property string detail: ""
  property real ratio: -1
  property var history: []
  property real minHistory: NaN
  property real maxHistory: NaN
  property color foreground: Theme.Color.popups.text
  property color accentColor: Theme.Color.accent
  property bool alert: false

  readonly property color tone: root.alert ? Theme.Color.urgent : root.accentColor
  implicitHeight: content.implicitHeight + Theme.Style.space(16)
  radius: Theme.Style.cornerRadius
  color: Qt.tint(Theme.Color.popups.background,
    Qt.rgba(root.tone.r, root.tone.g, root.tone.b, root.alert ? 0.14 : 0.05))
  borderSpec: Theme.Border.surfaceSpec("popups", "border",
    root.alert ? Theme.Color.urgent : Theme.Color.popups.border, Theme.Style.normalBorderWidth)

  ColumnLayout {
    id: content
    anchors.fill: parent
    anchors.margins: Theme.Style.space(8)
    spacing: Theme.Style.space(4)

    RowLayout {
      Layout.fillWidth: true
      spacing: Theme.Style.space(4)
      Text {
        Layout.fillWidth: true
        text: root.title
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: root.foreground
        opacity: 0.72
        font.family: Theme.Style.font.family
        font.pixelSize: Theme.Style.font.caption
        font.bold: true
      }
      Text {
        visible: root.badge !== ""
        text: root.badge
        textFormat: Text.PlainText
        color: root.tone
        font.family: Theme.Style.font.family
        font.pixelSize: Theme.Style.font.caption
        font.bold: true
      }
    }

    Text {
      Layout.fillWidth: true
      text: root.value
      textFormat: Text.PlainText
      elide: Text.ElideRight
      color: root.alert ? Theme.Color.urgent : root.foreground
      font.family: Theme.Style.font.family
      font.pixelSize: Theme.Style.font.title
      font.bold: true
    }

    Rectangle {
      visible: root.ratio >= 0
      Layout.fillWidth: true
      height: 4
      radius: 2
      color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.14)
      Rectangle {
        width: Math.max(0, Math.min(1, root.ratio)) * parent.width
        height: parent.height
        radius: 2
        color: root.tone
      }
    }

    Sparkline {
      visible: (root.history || []).length >= 2
      Layout.fillWidth: true
      implicitHeight: Theme.Style.space(22)
      values: root.history
      lineColor: root.tone
      minValue: root.minHistory
      maxValue: root.maxHistory
    }

    Item {
      Layout.fillHeight: true
      implicitHeight: 0
    }

    Text {
      visible: root.detail !== ""
      Layout.fillWidth: true
      text: root.detail
      textFormat: Text.PlainText
      elide: Text.ElideRight
      color: root.foreground
      opacity: 0.72
      font.family: Theme.Style.font.family
      font.pixelSize: Theme.Style.font.caption
    }
  }
}
