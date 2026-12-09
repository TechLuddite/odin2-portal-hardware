import QtQuick
import qs.Commons as Theme

Canvas {
  id: root
  property var values: []
  property color lineColor: Theme.Color.accent
  property real fillAlpha: 0.18
  property real minValue: NaN
  property real maxValue: NaN
  property bool showDot: true
  implicitWidth: 120
  implicitHeight: 28
  antialiasing: true

  onValuesChanged: requestPaint()
  onLineColorChanged: requestPaint()
  onWidthChanged: requestPaint()
  onHeightChanged: requestPaint()

  onPaint: {
    var ctx = getContext("2d")
    ctx.reset()
    var w = width
    var h = height
    if (w <= 4 || h <= 4) return

    var pts = []
    var src = root.values || []
    for (var i = 0; i < src.length; i++) {
      var v = src[i]
      if (typeof v === "number" && isFinite(v)) pts.push(v)
    }
    if (pts.length === 0) return

    var lo = isFinite(root.minValue) ? root.minValue : pts[0]
    var hi = isFinite(root.maxValue) ? root.maxValue : pts[0]
    for (var j = 0; j < pts.length; j++) {
      if (!isFinite(root.minValue) && pts[j] < lo) lo = pts[j]
      if (!isFinite(root.maxValue) && pts[j] > hi) hi = pts[j]
    }
    if (hi - lo < 0.001) {
      lo -= 1
      hi += 1
    }

    var padTop = 3
    var padBottom = 3
    var padRight = root.showDot ? 4 : 1
    var usableW = Math.max(1, w - padRight - 1)
    var usableH = Math.max(1, h - padTop - padBottom)
    var step = pts.length > 1 ? usableW / (pts.length - 1) : 0

    function mapY(val) {
      var t = Math.max(0, Math.min(1, (val - lo) / (hi - lo)))
      return padTop + (1 - t) * usableH
    }

    if (pts.length === 1) {
      var y0 = mapY(pts[0])
      ctx.strokeStyle = root.lineColor
      ctx.lineWidth = 1.5
      ctx.beginPath()
      ctx.moveTo(1, y0)
      ctx.lineTo(usableW, y0)
      ctx.stroke()
      if (root.showDot) {
        ctx.fillStyle = root.lineColor
        ctx.beginPath()
        ctx.arc(usableW, y0, 2.5, 0, Math.PI * 2)
        ctx.fill()
      }
      return
    }

    ctx.beginPath()
    ctx.moveTo(1, h - 1)
    for (var k = 0; k < pts.length; k++) {
      ctx.lineTo(1 + k * step, mapY(pts[k]))
    }
    ctx.lineTo(1 + (pts.length - 1) * step, h - 1)
    ctx.closePath()
    ctx.fillStyle = Qt.rgba(root.lineColor.r, root.lineColor.g, root.lineColor.b, root.fillAlpha)
    ctx.fill()

    ctx.beginPath()
    for (var m = 0; m < pts.length; m++) {
      var px = 1 + m * step
      var py = mapY(pts[m])
      if (m === 0) ctx.moveTo(px, py)
      else ctx.lineTo(px, py)
    }
    ctx.strokeStyle = root.lineColor
    ctx.lineWidth = 1.6
    ctx.lineJoin = "round"
    ctx.lineCap = "round"
    ctx.stroke()

    if (root.showDot) {
      var lastX = 1 + (pts.length - 1) * step
      var lastY = mapY(pts[pts.length - 1])
      ctx.fillStyle = root.lineColor
      ctx.beginPath()
      ctx.arc(lastX, lastY, 2.5, 0, Math.PI * 2)
      ctx.fill()
    }
  }
}
