import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.Commons as Theme
import qs.Ui as Ui
import "Model.js" as Model

PanelWindow {
  id: root
  property var service: null
  readonly property var snap: service?.snapshot ?? null
  readonly property var metrics: service?.metrics ?? ({cpuPct: null, clusterPct: {}, rxBps: null, txBps: null})
  readonly property var hist: service?.history ?? ({})
  readonly property var ctrl: service?.controls ?? ({})
  readonly property var mem: snap?.memory ?? ({})
  readonly property var npu: snap?.npu ?? ({})
  readonly property var net: snap?.network ?? ({})
  readonly property var inf: Model.inferenceSummary(snap)
  readonly property var batPower: Model.batteryPower(snap?.battery)
  readonly property string mode: service?.overlayMode ?? "off"
  readonly property string corner: service?.overlayCorner ?? "top-left"
  readonly property bool isFull: mode === "full"
  readonly property bool hot: (Model.temperature(snap) ?? 0) >= 85
  readonly property color fg: Theme.Color.popups.text
  readonly property color bg: Qt.rgba(Theme.Color.popups.background.r, Theme.Color.popups.background.g,
    Theme.Color.popups.background.b, 0.84)

  visible: mode !== "off" && snap?.supported === true
  color: "transparent"
  WlrLayershell.namespace: "odin2-portal-hud"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  exclusionMode: ExclusionMode.Normal
  exclusiveZone: 0
  // Empty input mask keeps the HUD strictly click-through over games and apps.
  mask: Region {}

  anchors {
    left: corner === "top-left" || corner === "bottom-left"
    right: corner === "top-right" || corner === "bottom-right"
    top: corner === "top-left" || corner === "top-right"
    bottom: corner === "bottom-left" || corner === "bottom-right"
  }
  margins {
    left: 10
    right: 10
    top: 10
    bottom: 10
  }

  implicitWidth: isFull ? fullCard.implicitWidth : compactPill.implicitWidth
  implicitHeight: isFull ? fullCard.implicitHeight : compactPill.implicitHeight

  // Compact single-row gaming & inference strip
  Ui.BorderSurface {
    id: compactPill
    visible: !root.isFull
    implicitWidth: compactRow.implicitWidth + Theme.Style.space(18)
    implicitHeight: compactRow.implicitHeight + Theme.Style.space(10)
    radius: Theme.Style.cornerRadius
    color: root.bg
    borderSpec: Theme.Border.surfaceSpec("popups", "border",
      root.hot ? Theme.Color.urgent : Theme.Color.popups.border, Theme.Style.normalBorderWidth)

    RowLayout {
      id: compactRow
      anchors.centerIn: parent
      spacing: Theme.Style.space(10)

      Text {
        text: "CPU " + Model.format(root.snap?.thermals?.cpu_c, "°", 0)
          + (root.metrics.cpuPct !== null ? " " + Model.format(root.metrics.cpuPct, "%", 0) : "")
        textFormat: Text.PlainText
        color: (root.snap?.thermals?.cpu_c ?? 0) >= 85 ? Theme.Color.urgent : root.fg
        font.family: Theme.Style.font.family
        font.pixelSize: Theme.Style.font.caption
        font.bold: true
      }
      Text {
        text: "GPU " + Model.format(root.snap?.thermals?.gpu_c, "°", 0)
          + (root.snap?.gpus?.length ? " " + Math.round(root.snap.gpus[0].current_mhz || 0) + "M" : "")
        textFormat: Text.PlainText
        color: (root.snap?.thermals?.gpu_c ?? 0) >= 85 ? Theme.Color.urgent : root.fg
        font.family: Theme.Style.font.family
        font.pixelSize: Theme.Style.font.caption
        font.bold: true
      }
      Text {
        text: "FAN " + Model.format(root.snap?.fan?.rpm, "", 0)
          + (typeof root.snap?.fan?.duty_percent === "number" ? " " + Math.round(root.snap.fan.duty_percent) + "%" : "")
        textFormat: Text.PlainText
        color: root.fg
        font.family: Theme.Style.font.family
        font.pixelSize: Theme.Style.font.caption
      }
      Text {
        visible: typeof root.mem.ram_used_mib === "number"
        text: "RAM " + Model.gib(root.mem.ram_used_mib, 1)
        textFormat: Text.PlainText
        color: root.fg
        font.family: Theme.Style.font.family
        font.pixelSize: Theme.Style.font.caption
      }
      Text {
        text: "BAT " + Model.format(root.snap?.battery?.capacity_percent, "%", 0)
          + " " + Model.format(root.batPower, "W", 1)
        textFormat: Text.PlainText
        color: (root.snap?.battery?.capacity_percent ?? 100) <= 15 ? Theme.Color.urgent : Theme.Color.accent
        font.family: Theme.Style.font.family
        font.pixelSize: Theme.Style.font.caption
        font.bold: true
      }
      Text {
        visible: root.inf.active
        text: "AI " + root.inf.label
        textFormat: Text.PlainText
        color: Theme.Color.accent
        font.family: Theme.Style.font.family
        font.pixelSize: Theme.Style.font.caption
        font.bold: true
      }
    }
  }

  // Full telemetry card with live sparklines for gaming & local AI benchmarks
  Ui.BorderSurface {
    id: fullCard
    objectName: "hudFullCard"
    visible: root.isFull
    implicitWidth: Theme.Style.space(340)
    implicitHeight: fullCol.implicitHeight + Theme.Style.space(18)
    radius: Theme.Style.cornerRadius
    color: root.bg
    borderSpec: Theme.Border.surfaceSpec("popups", "border",
      root.hot ? Theme.Color.urgent : Theme.Color.popups.border, Theme.Style.normalBorderWidth)

    ColumnLayout {
      id: fullCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Theme.Style.space(9)
      spacing: Theme.Style.space(6)

      RowLayout {
        Layout.fillWidth: true
        Text {
          Layout.fillWidth: true
          text: "PORTAL TELEMETRY HUD"
          textFormat: Text.PlainText
          color: Theme.Color.accent
          font.family: Theme.Style.font.family
          font.pixelSize: Theme.Style.font.caption
          font.bold: true
        }
        Text {
          text: (root.ctrl.power_mode ? root.ctrl.power_mode.toUpperCase() : "READ")
            + (root.ctrl.fan_mode ? " · " + root.ctrl.fan_mode.toUpperCase() : "")
          textFormat: Text.PlainText
          color: root.fg
          opacity: 0.78
          font.family: Theme.Style.font.family
          font.pixelSize: Theme.Style.font.caption
          font.bold: true
        }
      }

      // CPU row + sparkline
      RowLayout {
        Layout.fillWidth: true
        spacing: Theme.Style.space(8)
        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: 1
          Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: "CPU " + Model.format(root.snap?.thermals?.cpu_c, "°C", 1)
              + (root.metrics.cpuPct !== null ? " · " + Model.format(root.metrics.cpuPct, "%", 0) : "")
            textFormat: Text.PlainText
            color: (root.snap?.thermals?.cpu_c ?? 0) >= 85 ? Theme.Color.urgent : root.fg
            font.family: Theme.Style.font.family
            font.pixelSize: Theme.Style.font.caption
            font.bold: true
          }
          Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: Model.clusterClockLine(root.snap)
            textFormat: Text.PlainText
            color: root.fg
            opacity: 0.72
            font.family: Theme.Style.font.family
            font.pixelSize: Math.max(10, Theme.Style.font.caption - 1)
          }
        }
        Sparkline {
          objectName: "hudCpuGraph"
          Layout.preferredWidth: Theme.Style.space(78)
          Layout.minimumWidth: Theme.Style.space(78)
          Layout.maximumWidth: Theme.Style.space(78)
          Layout.preferredHeight: Theme.Style.space(22)
          Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
          values: root.hist.cpuC || []
          minValue: 30
          maxValue: 95
          lineColor: (root.snap?.thermals?.cpu_c ?? 0) >= 85 ? Theme.Color.urgent : Theme.Color.accent
        }
      }

      // GPU row + sparkline
      RowLayout {
        Layout.fillWidth: true
        spacing: Theme.Style.space(8)
        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: 1
          Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: "GPU " + Model.format(root.snap?.thermals?.gpu_c, "°C", 1)
              + (root.snap?.gpus?.length ? " · " + Model.format(root.snap.gpus[0].current_mhz, " MHz", 0) : "")
            textFormat: Text.PlainText
            color: (root.snap?.thermals?.gpu_c ?? 0) >= 85 ? Theme.Color.urgent : root.fg
            font.family: Theme.Style.font.family
            font.pixelSize: Theme.Style.font.caption
            font.bold: true
          }
          Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: root.snap?.gpus?.length
              ? "Adreno 740 · max " + Model.format(root.snap.gpus[0].maximum_mhz, " MHz", 0) : "—"
            textFormat: Text.PlainText
            color: root.fg
            opacity: 0.72
            font.family: Theme.Style.font.family
            font.pixelSize: Math.max(10, Theme.Style.font.caption - 1)
          }
        }
        Sparkline {
          objectName: "hudGpuGraph"
          Layout.preferredWidth: Theme.Style.space(78)
          Layout.minimumWidth: Theme.Style.space(78)
          Layout.maximumWidth: Theme.Style.space(78)
          Layout.preferredHeight: Theme.Style.space(22)
          Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
          values: root.hist.gpuMhz || []
          minValue: 0
          maxValue: root.snap?.gpus?.length && root.snap.gpus[0].maximum_mhz > 0 ? root.snap.gpus[0].maximum_mhz : 680
          lineColor: Theme.Color.accent
        }
      }

      // NPU row + sparkline
      RowLayout {
        visible: root.npu.present === true
        Layout.fillWidth: true
        spacing: Theme.Style.space(8)
        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: 1
          Text {
            objectName: "hudNpuHeadline"
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: "NPU " + Model.format(root.npu.temp_c, "°C", 1)
              + " · " + Model.npuStatusLabel(root.npu)
            textFormat: Text.PlainText
            color: (root.npu.temp_c ?? 0) >= 85 ? Theme.Color.urgent : root.fg
            font.family: Theme.Style.font.family
            font.pixelSize: Theme.Style.font.caption
            font.bold: true
          }
          Text {
            objectName: "hudNpuDetail"
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: Model.npuDetailLine(root.npu)
            textFormat: Text.PlainText
            color: root.fg
            opacity: 0.72
            font.family: Theme.Style.font.family
            font.pixelSize: Math.max(10, Theme.Style.font.caption - 1)
          }
        }
        Sparkline {
          objectName: "hudNpuGraph"
          Layout.preferredWidth: Theme.Style.space(78)
          Layout.minimumWidth: Theme.Style.space(78)
          Layout.maximumWidth: Theme.Style.space(78)
          Layout.preferredHeight: Theme.Style.space(22)
          Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
          values: root.hist.npuC || []
          minValue: 30
          maxValue: 95
          lineColor: (root.npu.temp_c ?? 0) >= 85 ? Theme.Color.urgent : Theme.Color.accent
        }
      }

      // Fan & Power row + wattage sparkline
      RowLayout {
        Layout.fillWidth: true
        spacing: Theme.Style.space(8)
        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: 1
          Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: "FAN " + Model.format(root.snap?.fan?.rpm, " RPM", 0)
              + " (" + Model.format(root.snap?.fan?.duty_percent, "%", 0) + ")"
            textFormat: Text.PlainText
            color: root.fg
            font.family: Theme.Style.font.family
            font.pixelSize: Theme.Style.font.caption
            font.bold: true
          }
          Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: "BAT " + Model.format(root.snap?.battery?.capacity_percent, "%", 0)
              + " · " + Model.format(root.batPower, " W", 1)
              + " · " + Model.format(root.snap?.battery?.temperature_c, "°C", 1)
            textFormat: Text.PlainText
            color: (root.snap?.battery?.capacity_percent ?? 100) <= 15 ? Theme.Color.urgent : root.fg
            opacity: 0.85
            font.family: Theme.Style.font.family
            font.pixelSize: Math.max(10, Theme.Style.font.caption - 1)
          }
        }
        Sparkline {
          objectName: "hudBatGraph"
          Layout.preferredWidth: Theme.Style.space(78)
          Layout.minimumWidth: Theme.Style.space(78)
          Layout.maximumWidth: Theme.Style.space(78)
          Layout.preferredHeight: Theme.Style.space(22)
          Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
          values: root.hist.batW || []
          minValue: 0
          lineColor: Theme.Color.accent
        }
      }

      // Memory & zram bar
      ColumnLayout {
        visible: typeof root.mem.ram_total_mib === "number"
        Layout.fillWidth: true
        spacing: 2
        RowLayout {
          Layout.fillWidth: true
          Text {
            Layout.fillWidth: true
            text: "RAM " + Model.gib(root.mem.ram_used_mib, 1) + " / " + Model.gib(root.mem.ram_total_mib, 1)
            textFormat: Text.PlainText
            color: root.fg
            font.family: Theme.Style.font.family
            font.pixelSize: Theme.Style.font.caption
            font.bold: true
          }
          Text {
            text: (typeof root.mem.zram_ratio === "number" ? "zram " + root.mem.zram_ratio.toFixed(1) + "x" : "")
              + (typeof root.mem.cma_free_mib === "number" ? " · CMA " + Model.mib(root.mem.cma_free_mib) : "")
            textFormat: Text.PlainText
            color: root.fg
            opacity: 0.72
            font.family: Theme.Style.font.family
            font.pixelSize: Math.max(10, Theme.Style.font.caption - 1)
          }
        }
        Rectangle {
          Layout.fillWidth: true
          height: 3
          radius: 1.5
          color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.16)
          Rectangle {
            width: parent.width * Math.max(0, Math.min(1,
              (root.mem.ram_total_mib || 1) > 0 ? (root.mem.ram_used_mib || 0) / root.mem.ram_total_mib : 0))
            height: parent.height
            radius: 1.5
            color: Theme.Color.accent
          }
        }
      }

      // Network footer
      RowLayout {
        visible: root.net.present === true
        Layout.fillWidth: true
        spacing: Theme.Style.space(8)
        Text {
          text: "NET " + (root.net.interface || "—")
          textFormat: Text.PlainText
          color: root.fg
          opacity: 0.78
          font.family: Theme.Style.font.family
          font.pixelSize: Math.max(10, Theme.Style.font.caption - 1)
        }
        Text {
          Layout.fillWidth: true
          horizontalAlignment: Text.AlignRight
          text: "↓" + Model.rate(root.metrics.rxBps) + " ↑" + Model.rate(root.metrics.txBps)
          textFormat: Text.PlainText
          color: root.fg
          opacity: 0.82
          font.family: Theme.Style.font.family
          font.pixelSize: Math.max(10, Theme.Style.font.caption - 1)
        }
      }

      Text {
        visible: root.inf.active
        Layout.fillWidth: true
        text: "AI · " + root.inf.label + " (" + root.inf.detail + ")"
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: Theme.Color.accent
        font.family: Theme.Style.font.family
        font.pixelSize: Theme.Style.font.caption
        font.bold: true
      }
    }
  }
}
