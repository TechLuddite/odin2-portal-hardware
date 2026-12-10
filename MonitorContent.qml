import QtQuick
import QtQuick.Layouts
import qs.Commons as Theme
import qs.Ui as Ui
import "Model.js" as Model

FocusScope {
  id: root
  property var service: null
  property color foreground: Theme.Color.popups.text
  property string currentTab: "overview"
  readonly property var readings: service?.snapshot ?? null
  readonly property bool supported: readings?.supported === true
  readonly property var controlsView: hardwareControls
  readonly property var ctrl: service?.controls ?? ({available: false})
  readonly property bool ctrlReady: ctrl.available === true && !ctrl.occupied && !ctrl.recovering && !service?.controlling
  readonly property bool kernelFan: ctrl.fan_owner === "kernel"
  readonly property var metrics: service?.metrics ?? ({cpuPct: null, clusterPct: {}, rxBps: null, txBps: null})
  readonly property var hist: service?.history ?? ({})
  readonly property var mem: readings?.memory ?? ({})
  readonly property var npu: readings?.npu ?? ({})
  readonly property var net: readings?.network ?? ({})
  readonly property var inf: Model.inferenceSummary(readings)
  readonly property var batPower: Model.batteryPower(readings?.battery)
  readonly property string hudMode: service?.overlayMode ?? "off"
  readonly property bool compactWidth: width < Theme.Style.space(360)
  property int quickFanPercent: 40
  property bool quickFanDragging: false
  signal closeRequested()
  implicitHeight: body.implicitHeight
  Keys.onEscapePressed: root.closeRequested()

  function syncQuickFan() {
    if (root.quickFanDragging) return
    var reported = root.ctrl?.fan_percent
    if (typeof reported === "number" && isFinite(reported) && reported >= 30 && reported <= 100)
      root.quickFanPercent = Math.round(reported)
  }
  onCtrlChanged: root.syncQuickFan()
  Component.onCompleted: root.syncQuickFan()

  function sendQuick(request) {
    if (root.ctrlReady && root.service) root.service.control(request)
  }

  ColumnLayout {
    id: body
    width: parent.width
    spacing: Theme.Style.space(10)

    RowLayout {
      Layout.fillWidth: true
      spacing: Theme.Style.space(6)
      Text {
        Layout.fillWidth: true
        text: "Portal Hardware"
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: root.foreground
        font.family: Theme.Style.font.family
        font.pixelSize: Theme.Style.font.body
        font.bold: true
      }
      Ui.Button {
        objectName: "hudCycleButton"
        visible: root.supported
        text: root.hudMode === "off" ? "HUD" : (root.hudMode === "compact" ? "HUD: Mini" : "HUD: Full")
        foreground: root.foreground
        bordered: true
        selected: root.hudMode !== "off"
        focusable: true
        onClicked: if (root.service) root.service.cycleOverlay()
      }
      Ui.Button {
        objectName: "openWindowButton"
        visible: root.supported
        text: root.service?.windowOpen ? "Window ✓" : "Window"
        foreground: root.foreground
        bordered: true
        selected: root.service?.windowOpen === true
        focusable: true
        onClicked: {
          if (!root.service) return
          var opening = !root.service.windowOpen
          root.service.toggleWindow()
          if (opening) root.closeRequested()
        }
      }
      Ui.PanelActionButton {
        foreground: root.foreground
        iconText: "󰅖"
        tooltipText: "Close"
        focusable: true
        onClicked: root.closeRequested()
      }
    }

    Text {
      Layout.fillWidth: true
      visible: !root.readings || !root.supported || root.service?.lastError !== ""
      text: root.service?.lastError || (root.readings
        ? root.readings.reason || "Unsupported device" : "Reading hardware…")
      textFormat: Text.PlainText
      wrapMode: Text.Wrap
      color: root.service?.lastError ? Theme.Color.urgent : root.foreground
      font.family: Theme.Style.font.family
      font.pixelSize: Theme.Style.font.body
    }
    Text {
      Layout.fillWidth: true
      visible: root.service?.stale === true && root.readings !== null
      text: "Showing the last available readings."
      textFormat: Text.PlainText
      wrapMode: Text.Wrap
      color: Theme.Color.urgent
      font.family: Theme.Style.font.family
      font.pixelSize: Theme.Style.font.caption
    }
    Text {
      Layout.fillWidth: true
      visible: root.supported && root.currentTab === "overview" && (root.service?.controlError || "") !== ""
      text: root.service?.controlError || ""
      textFormat: Text.PlainText
      wrapMode: Text.Wrap
      color: Theme.Color.urgent
      font.family: Theme.Style.font.family
      font.pixelSize: Theme.Style.font.caption
    }

    Ui.ButtonGroup {
      objectName: "monitorTabs"
      visible: root.supported
      Layout.fillWidth: true
      options: [{value: "overview", label: "Overview"},
        {value: "controls", label: "Tuning"}, {value: "clocks", label: "Details"}]
      value: root.currentTab === "sensors" ? "clocks" : root.currentTab
      foreground: root.foreground
      onChanged: function(value) { root.currentTab = value }
    }

    ControlsContent {
      id: hardwareControls
      objectName: "hardwareControls"
      visible: root.supported && root.currentTab === "controls"
      Layout.fillWidth: true
      service: root.service
      foreground: root.foreground
    }

    Ui.ButtonGroup {
      visible: root.supported && (root.currentTab === "clocks" || root.currentTab === "sensors")
      Layout.fillWidth: true
      foreground: root.foreground
      options: [{value: "clocks", label: "Clocks & Silicon"}, {value: "sensors", label: "Sensors"}]
      value: root.currentTab
      onChanged: function(value) { root.currentTab = value }
    }

    ColumnLayout {
      visible: root.supported && root.currentTab === "overview"
      Layout.fillWidth: true
      spacing: Theme.Style.space(10)

      // Quick-access hardware controls right on the main page.
      Ui.BorderSurface {
        visible: root.ctrl.available === true
        Layout.fillWidth: true
        implicitHeight: quickControls.implicitHeight + Theme.Style.space(16)
        radius: Theme.Style.cornerRadius
        color: Qt.tint(Theme.Color.popups.background, Qt.rgba(Theme.Color.accent.r, Theme.Color.accent.g, Theme.Color.accent.b, 0.05))
        borderSpec: Theme.Border.surfaceSpec("popups", "border", Theme.Color.popups.border, Theme.Style.normalBorderWidth)
        ColumnLayout {
          id: quickControls
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.margins: Theme.Style.space(8)
          spacing: Theme.Style.space(6)

          RowLayout {
            Layout.fillWidth: true
            spacing: Theme.Style.space(8)
            Text {
              text: "POWER"
              textFormat: Text.PlainText
              color: root.foreground
              opacity: 0.72
              font.family: Theme.Style.font.family
              font.pixelSize: Theme.Style.font.caption
              font.bold: true
              Layout.preferredWidth: Theme.Style.space(48)
            }
            Ui.ButtonGroup {
              objectName: "quickPowerPresets"
              Layout.fillWidth: true
              enabled: root.ctrlReady
              foreground: root.foreground
              options: [{value: "saver", label: "Save"}, {value: "balanced", label: "Balanced"}, {value: "performance", label: "Full"}]
              value: root.ctrl.power_mode || ""
              onChanged: function(value) { root.sendQuick({op: "power", mode: value}) }
            }
          }

          RowLayout {
            visible: !root.kernelFan
            Layout.fillWidth: true
            spacing: Theme.Style.space(8)
            Text {
              text: "FAN"
              textFormat: Text.PlainText
              color: root.foreground
              opacity: 0.72
              font.family: Theme.Style.font.family
              font.pixelSize: Theme.Style.font.caption
              font.bold: true
              Layout.preferredWidth: Theme.Style.space(48)
            }
            Ui.ButtonGroup {
              objectName: "quickFanModes"
              Layout.fillWidth: true
              enabled: root.ctrlReady
              foreground: root.foreground
              options: [{value: "auto", label: "Auto"}, {value: "manual", label: "Manual"}, {value: "max", label: "Max"}]
              value: root.ctrl.fan_mode || ""
              onChanged: function(value) { root.sendQuick({op: "fan", mode: value, percent: root.quickFanPercent}) }
            }
          }

          RowLayout {
            visible: !root.kernelFan && root.ctrl.fan_mode === "manual"
            Layout.fillWidth: true
            spacing: Theme.Style.space(8)
            Text {
              text: root.quickFanPercent + "%"
              textFormat: Text.PlainText
              color: Theme.Color.accent
              font.family: Theme.Style.font.family
              font.pixelSize: Theme.Style.font.caption
              font.bold: true
              Layout.preferredWidth: Theme.Style.space(48)
            }
            Ui.PanelSlider {
              Layout.fillWidth: true
              enabled: root.ctrlReady
              minimum: 30; maximum: 100; integer: true; step: 5
              value: root.quickFanPercent
              onMoved: function(value) { root.quickFanDragging = true; root.quickFanPercent = Math.round(value) }
              onReleased: function(value) {
                root.quickFanDragging = false
                root.quickFanPercent = Math.round(value)
                root.sendQuick({op: "fan", mode: "manual", percent: Math.round(value)})
              }
            }
          }

          RowLayout {
            Layout.fillWidth: true
            spacing: Theme.Style.space(8)
            Text {
              text: "RINGS"
              textFormat: Text.PlainText
              color: root.foreground
              opacity: 0.72
              font.family: Theme.Style.font.family
              font.pixelSize: Theme.Style.font.caption
              font.bold: true
              Layout.preferredWidth: Theme.Style.space(48)
            }
            RowLayout {
              Layout.fillWidth: true
              spacing: Theme.Style.space(6)
              Ui.Button {
                Layout.fillWidth: true
                text: "Theme"
                foreground: root.foreground
                bordered: true
                selected: root.service?.lighting?.sides?.left?.mode === "theme"
                enabled: root.ctrlReady
                onClicked: root.sendQuick({op: "lighting", side: "both", mode: "theme"})
              }
              Ui.Button {
                Layout.fillWidth: true
                text: "Off"
                foreground: root.foreground
                bordered: true
                enabled: root.ctrlReady
                onClicked: root.sendQuick({op: "lights-off", side: "both"})
              }
              Ui.Button {
                Layout.fillWidth: true
                text: "Tune…"
                foreground: root.foreground
                bordered: true
                onClicked: {
                  root.currentTab = "controls"
                  hardwareControls.section = "lights"
                }
              }
            }
          }
        }
      }

      // Live 2x3 Vitals Tile Grid
      GridLayout {
        Layout.fillWidth: true
        columns: root.compactWidth ? 1 : 2
        columnSpacing: Theme.Style.space(8)
        rowSpacing: Theme.Style.space(8)

        MeterTile {
          Layout.fillWidth: true
          title: "CPU"
          value: Model.format(root.readings?.thermals?.cpu_c, "°C", 1)
          badge: root.metrics.cpuPct !== null ? Model.format(root.metrics.cpuPct, "%", 0) : ""
          ratio: root.metrics.cpuPct !== null ? root.metrics.cpuPct / 100 : -1
          history: root.hist.cpuC || []
          minHistory: 30
          maxHistory: 95
          foreground: root.foreground
          alert: (root.readings?.thermals?.cpu_c ?? 0) >= 85
          detail: {
            var list = root.readings?.cpus || []
            if (!list.length) return "—"
            var top = list[list.length - 1]
            return Model.clusterShort(top) + " " + Model.ghz(top.current_mhz) + " · " + Model.governor(top.governor)
          }
        }

        MeterTile {
          Layout.fillWidth: true
          title: "GPU"
          value: Model.format(root.readings?.thermals?.gpu_c, "°C", 1)
          badge: root.readings?.gpus?.length ? Model.format(root.readings.gpus[0].current_mhz, " MHz", 0) : ""
          ratio: root.readings?.gpus?.length && root.readings.gpus[0].maximum_mhz > 0
            ? (root.readings.gpus[0].current_mhz || 0) / root.readings.gpus[0].maximum_mhz : -1
          history: root.hist.gpuMhz || []
          minHistory: 0
          maxHistory: root.readings?.gpus?.length && root.readings.gpus[0].maximum_mhz > 0 ? root.readings.gpus[0].maximum_mhz : 680
          foreground: root.foreground
          alert: (root.readings?.thermals?.gpu_c ?? 0) >= 85
          detail: root.readings?.gpus?.length
            ? "Max " + Model.format(root.readings.gpus[0].maximum_mhz, " MHz", 0) + " · " + Model.governor(root.readings.gpus[0].governor)
            : "—"
        }

        MeterTile {
          objectName: "fanRpm"
          Layout.fillWidth: true
          title: "FAN"
          value: Model.format(root.readings?.fan?.rpm, " RPM")
          badge: Model.format(root.readings?.fan?.duty_percent, "%", 0)
          ratio: typeof root.readings?.fan?.duty_percent === "number" ? root.readings.fan.duty_percent / 100 : -1
          history: root.hist.fanRpm || []
          minHistory: 0
          foreground: root.foreground
          detail: root.kernelFan ? "Kernel thermal curve"
            : ("Mode: " + (root.ctrl.fan_mode ? root.ctrl.fan_mode.toUpperCase() : "Read-only"))
        }

        MeterTile {
          objectName: "batteryCharge"
          Layout.fillWidth: true
          title: "BATTERY"
          value: Model.format(root.readings?.battery?.capacity_percent, "%")
          badge: Model.format(root.batPower, " W", 1)
          ratio: typeof root.readings?.battery?.capacity_percent === "number" ? root.readings.battery.capacity_percent / 100 : -1
          history: root.hist.batW || []
          minHistory: 0
          foreground: root.foreground
          alert: (root.readings?.battery?.capacity_percent ?? 100) <= 15 || (root.readings?.battery?.temperature_c ?? 0) >= 45
          detail: (root.readings?.battery?.status || "—") + " · " + Model.format(root.readings?.battery?.temperature_c, "°C", 1)
        }

        MeterTile {
          Layout.fillWidth: true
          visible: typeof root.mem.ram_total_mib === "number"
          title: "MEMORY & ZRAM"
          value: Model.gib(root.mem.ram_used_mib, 1)
          badge: typeof root.mem.ram_total_mib === "number" && root.mem.ram_total_mib > 0
            ? Math.round((root.mem.ram_used_mib || 0) * 100 / root.mem.ram_total_mib) + "%" : ""
          ratio: typeof root.mem.ram_total_mib === "number" && root.mem.ram_total_mib > 0
            ? (root.mem.ram_used_mib || 0) / root.mem.ram_total_mib : -1
          history: root.hist.ramPct || []
          minHistory: 0
          maxHistory: 100
          foreground: root.foreground
          detail: "of " + Model.gib(root.mem.ram_total_mib, 1)
            + (typeof root.mem.zram_ratio === "number" ? " · zram " + root.mem.zram_ratio.toFixed(1) + "x" : "")
        }

        MeterTile {
          Layout.fillWidth: true
          visible: root.npu.present === true || root.net.present === true
          title: root.inf.active ? "LOCAL AI · NPU" : "NPU & NETWORK"
          value: root.inf.active ? root.inf.label
            : (root.npu.present ? ("CDSP " + (root.npu.cdsp_state === "running" ? "Ready" : (root.npu.cdsp_state || "—"))) : (root.net.interface || "—"))
          badge: typeof root.npu.temp_c === "number" ? Model.format(root.npu.temp_c, "°C", 0) : ""
          foreground: root.foreground
          detail: root.inf.active ? root.inf.detail
            : (root.net.present
              ? (root.net.interface + " ↓" + Model.rate(root.metrics.rxBps) + " ↑" + Model.rate(root.metrics.txBps))
              : (root.npu.fastrpc_ready ? "FastRPC + DMA-heap ready" : "Hexagon v73"))
        }
      }
    }

    ColumnLayout {
      visible: root.supported && root.currentTab === "clocks"
      Layout.fillWidth: true
      spacing: Theme.Style.space(8)
      Repeater {
        model: root.readings?.cpus ?? []
        ColumnLayout {
          required property var modelData
          Layout.fillWidth: true
          spacing: Theme.Style.space(3)
          Ui.PanelSectionHeader { text: Model.clusterTitle(parent.modelData); foreground: root.foreground }
          StatRow {
            Layout.fillWidth: true
            label: "Current clock"
            value: Model.format(parent.modelData.current_mhz, " MHz")
              + (typeof root.metrics.clusterPct?.[parent.modelData.id] === "number"
                ? " · " + Model.format(root.metrics.clusterPct[parent.modelData.id], "%", 0) : "")
            foreground: root.foreground
          }
          Rectangle {
            Layout.fillWidth: true
            height: 4
            radius: 2
            color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.14)
            Rectangle {
              width: parent.width * Math.max(0, Math.min(1,
                (parent.parent.modelData.maximum_mhz || 1) > 0
                  ? (parent.parent.modelData.current_mhz || 0) / parent.parent.modelData.maximum_mhz : 0))
              height: parent.height
              radius: 2
              color: Theme.Color.accent
            }
          }
          StatRow { Layout.fillWidth: true; label: "Ceiling"; value: Model.format(parent.modelData.maximum_mhz, " MHz"); foreground: root.foreground }
          StatRow { Layout.fillWidth: true; label: "Governor"; value: Model.governor(parent.modelData.governor); foreground: root.foreground }
          Ui.PanelSeparator { Layout.fillWidth: true; foreground: root.foreground }
        }
      }
      Repeater {
        model: root.readings?.gpus ?? []
        ColumnLayout {
          required property var modelData
          Layout.fillWidth: true
          spacing: Theme.Style.space(3)
          Ui.PanelSectionHeader { text: "GPU · ADRENO 740"; foreground: root.foreground }
          StatRow { objectName: "gpuClock"; Layout.fillWidth: true; label: "Current clock"; value: Model.format(parent.modelData.current_mhz, " MHz"); foreground: root.foreground }
          Rectangle {
            Layout.fillWidth: true
            height: 4
            radius: 2
            color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.14)
            Rectangle {
              width: parent.width * Math.max(0, Math.min(1,
                (parent.parent.modelData.maximum_mhz || 1) > 0
                  ? (parent.parent.modelData.current_mhz || 0) / parent.parent.modelData.maximum_mhz : 0))
              height: parent.height
              radius: 2
              color: Theme.Color.accent
            }
          }
          StatRow { Layout.fillWidth: true; label: "Ceiling"; value: Model.format(parent.modelData.maximum_mhz, " MHz"); foreground: root.foreground }
          StatRow { Layout.fillWidth: true; label: "Governor"; value: Model.governor(parent.modelData.governor); foreground: root.foreground }
        }
      }
      Repeater {
        model: root.readings?.storage ?? []
        ColumnLayout {
          required property var modelData
          Layout.fillWidth: true
          spacing: Theme.Style.space(3)
          Ui.PanelSeparator { Layout.fillWidth: true; foreground: root.foreground }
          Ui.PanelSectionHeader { text: "UFS STORAGE"; foreground: root.foreground }
          StatRow { Layout.fillWidth: true; label: "Current clock"; value: Model.format(parent.modelData.current_mhz, " MHz"); foreground: root.foreground }
          StatRow { Layout.fillWidth: true; label: "Governor"; value: Model.governor(parent.modelData.governor); foreground: root.foreground }
        }
      }
      ColumnLayout {
        visible: root.npu.present === true
        Layout.fillWidth: true
        spacing: Theme.Style.space(3)
        Ui.PanelSeparator { Layout.fillWidth: true; foreground: root.foreground }
        Ui.PanelSectionHeader { text: "HEXAGON V73 NPU · INFERENCE"; foreground: root.foreground }
        StatRow { Layout.fillWidth: true; label: "CDSP remoteproc"; value: root.npu.cdsp_state || "—"; foreground: root.foreground }
        StatRow { Layout.fillWidth: true; label: "NPU hottest"; value: Model.format(root.npu.temp_c, "°C", 1); foreground: root.foreground }
        StatRow { Layout.fillWidth: true; label: "FastRPC / DMA-heap"; value: (root.npu.fastrpc_ready ? "OK" : "Off") + " / " + (root.npu.dma_heap_ready ? "OK" : "Off"); foreground: root.foreground }
        StatRow { Layout.fillWidth: true; label: "Inference"; value: root.inf.label + " · " + root.inf.detail; foreground: root.foreground }
      }
      ColumnLayout {
        visible: root.net.present === true
        Layout.fillWidth: true
        spacing: Theme.Style.space(3)
        Ui.PanelSeparator { Layout.fillWidth: true; foreground: root.foreground }
        Ui.PanelSectionHeader { text: "NETWORK"; foreground: root.foreground }
        StatRow { Layout.fillWidth: true; label: "Interface"; value: (root.net.interface || "—") + " · " + (root.net.state || "—"); foreground: root.foreground }
        StatRow { Layout.fillWidth: true; label: "Download / Upload"; value: "↓ " + Model.rate(root.metrics.rxBps) + " · ↑ " + Model.rate(root.metrics.txBps); foreground: root.foreground }
      }
    }

    ColumnLayout {
      visible: root.supported && root.currentTab === "sensors"
      Layout.fillWidth: true
      spacing: Theme.Style.space(5)
      Repeater {
        model: Model.sortedSensors(root.readings)
        ColumnLayout {
          required property var modelData
          Layout.fillWidth: true
          spacing: 2
          StatRow {
            Layout.fillWidth: true
            label: parent.modelData.name.replace(/-thermal$/, "")
            value: Model.format(parent.modelData.temperature_c, "°C", 1)
            foreground: (parent.modelData.temperature_c ?? 0) >= 85 ? Theme.Color.urgent : root.foreground
          }
          Rectangle {
            Layout.fillWidth: true
            height: 3
            radius: 1.5
            color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.12)
            Rectangle {
              width: parent.width * Math.max(0, Math.min(1, ((parent.parent.modelData.temperature_c ?? 0) - 20) / 80))
              height: parent.height
              radius: 1.5
              color: (parent.parent.modelData.temperature_c ?? 0) >= 85 ? Theme.Color.urgent : Theme.Color.accent
            }
          }
        }
      }
    }
  }
}
