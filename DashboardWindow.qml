import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons as Theme
import qs.Ui as Ui
import "Model.js" as Model

FloatingWindow {
  id: root
  property var service: null
  readonly property var snap: service?.snapshot ?? null
  readonly property var metrics: service?.metrics ?? ({cpuPct: null, clusterPct: {}, rxBps: null, txBps: null})
  readonly property var hist: service?.history ?? ({})
  readonly property var ctrl: service?.controls ?? ({available: false})
  readonly property var mem: snap?.memory ?? ({})
  readonly property var npu: snap?.npu ?? ({})
  readonly property var net: snap?.network ?? ({})
  readonly property var inf: Model.inferenceSummary(snap)
  readonly property var batPower: Model.batteryPower(snap?.battery)
  readonly property var presetRows: Model.presetTable(snap?.power_presets, snap?.storage)
  readonly property var presetColumns: Model.presetColumns(snap?.power_presets, snap?.storage)
  readonly property color fg: Theme.Color.popups.text

  title: "Odin2 Portal Hardware"
  visible: service?.windowOpen === true
  implicitWidth: 1080
  implicitHeight: 620
  minimumSize: Qt.size(460, 440)
  color: Theme.Color.popups.background

  readonly property bool compactWidth: root.width < Theme.Style.space(860)
  readonly property bool narrowWidth: root.width < Theme.Style.space(520)
  property string compactTab: "telemetry"

  onVisibleChanged: {
    if (!visible && service && service.windowOpen) service.setWindowOpen(false)
  }

  Rectangle {
    objectName: "cockpitBody"
    anchors.fill: parent
    color: Theme.Color.popups.background
    ColumnLayout {
      anchors.fill: parent
      anchors.margins: Theme.Style.space(14)
      spacing: Theme.Style.space(10)

    // Top cockpit toolbar (single row on wide screens, wraps cleanly on half-screen tiles)
    ColumnLayout {
      Layout.fillWidth: true
      spacing: Theme.Style.space(8)

      RowLayout {
        Layout.fillWidth: true
        spacing: Theme.Style.space(10)

        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: 2
          Text {
            Layout.fillWidth: true
            text: "Odin2 Portal Hardware Cockpit"
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: root.fg
            font.family: Theme.Style.font.family
            font.pixelSize: Theme.Style.font.title
            font.bold: true
          }
          Text {
            text: (root.snap?.model || "AYN Odin 2 Portal")
              + " · Live 1s telemetry · "
              + (root.ctrl.power_mode ? "Power " + root.ctrl.power_mode : "Read-only")
              + (root.ctrl.fan_mode ? " · Fan " + root.ctrl.fan_mode : "")
              + (root.npu.present ? " · NPU " + Model.npuStatusLabel(root.npu) : "")
              + (root.inf.active ? " · AI " + root.inf.label : "")
            textFormat: Text.PlainText
            elide: Text.ElideRight
            Layout.fillWidth: true
            color: root.fg
            opacity: 0.72
            font.family: Theme.Style.font.family
            font.pixelSize: Theme.Style.font.caption
          }
        }

        Text {
          visible: !root.compactWidth
          text: "HUD"
          textFormat: Text.PlainText
          color: root.fg
          opacity: 0.72
          font.family: Theme.Style.font.family
          font.pixelSize: Theme.Style.font.caption
          font.bold: true
        }
        Ui.ButtonGroup {
          visible: !root.compactWidth
          foreground: root.fg
          options: [{value: "off", label: "Off"}, {value: "compact", label: "Mini"}, {value: "full", label: "Full"}]
          value: root.service?.overlayMode ?? "off"
          onChanged: function(value) { if (root.service) root.service.setOverlayMode(value) }
        }
        Ui.ButtonGroup {
          visible: !root.compactWidth && (root.service?.overlayMode ?? "off") !== "off"
          foreground: root.fg
          options: [
            {value: "top-left", label: "TL"},
            {value: "top-right", label: "TR"},
            {value: "bottom-left", label: "BL"},
            {value: "bottom-right", label: "BR"}
          ]
          value: root.service?.overlayCorner ?? "top-left"
          onChanged: function(value) { if (root.service) root.service.setOverlayCorner(value) }
        }
        Ui.Button {
          text: "Close"
          foreground: root.fg
          bordered: true
          onClicked: if (root.service) root.service.setWindowOpen(false)
        }
      }

      Flow {
        visible: root.compactWidth
        Layout.fillWidth: true
        spacing: Theme.Style.space(8)

        Ui.ButtonGroup {
          objectName: "compactViewTabs"
          foreground: root.fg
          options: [{value: "telemetry", label: "Telemetry"}, {value: "controls", label: "Controls"}]
          value: root.compactTab
          onChanged: function(value) { root.compactTab = value }
        }

        Row {
          spacing: Theme.Style.space(6)
          Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "HUD"
            textFormat: Text.PlainText
            color: root.fg
            opacity: 0.72
            font.family: Theme.Style.font.family
            font.pixelSize: Theme.Style.font.caption
            font.bold: true
          }
          Ui.ButtonGroup {
            foreground: root.fg
            options: [{value: "off", label: "Off"}, {value: "compact", label: "Mini"}, {value: "full", label: "Full"}]
            value: root.service?.overlayMode ?? "off"
            onChanged: function(value) { if (root.service) root.service.setOverlayMode(value) }
          }
        }

        Ui.ButtonGroup {
          visible: (root.service?.overlayMode ?? "off") !== "off"
          foreground: root.fg
          options: [
            {value: "top-left", label: "TL"},
            {value: "top-right", label: "TR"},
            {value: "bottom-left", label: "BL"},
            {value: "bottom-right", label: "BR"}
          ]
          value: root.service?.overlayCorner ?? "top-left"
          onChanged: function(value) { if (root.service) root.service.setOverlayCorner(value) }
        }
      }
    }

    Ui.PanelSeparator { Layout.fillWidth: true; foreground: root.fg }

    // Two-column cockpit body on wide screens, tabbed full-width body on half-screen tiles
    RowLayout {
      Layout.fillWidth: true
      Layout.fillHeight: true
      spacing: Theme.Style.space(12)

      // Left column: Full interactive controls (Power, Fan, Lights, Restore)
      Ui.BorderSurface {
        visible: !root.compactWidth || root.compactTab === "controls"
        Layout.preferredWidth: root.compactWidth ? -1 : Theme.Style.space(350)
        Layout.fillWidth: root.compactWidth
        Layout.fillHeight: true
        Layout.minimumWidth: 0
        radius: Theme.Style.cornerRadius
        color: Qt.tint(Theme.Color.popups.background, Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.03))
        borderSpec: Theme.Border.surfaceSpec("popups", "border", Theme.Color.popups.border, Theme.Style.normalBorderWidth)

        Flickable {
          anchors.fill: parent
          anchors.margins: Theme.Style.space(10)
          clip: true
          contentWidth: width
          contentHeight: leftControls.implicitHeight
          boundsBehavior: Flickable.StopAtBounds
          ControlsContent {
            id: leftControls
            width: parent.width
            service: root.service
            foreground: root.fg
          }
        }
      }

      // Right column: Rolling 60s charts, clocks, memory/zram, NPU/AI, network, hottest sensors
      Flickable {
        visible: !root.compactWidth || root.compactTab === "telemetry"
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumWidth: 0
        clip: true
        contentWidth: width
        contentHeight: telemetryCol.implicitHeight
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
          id: telemetryCol
          width: parent.width
          spacing: Theme.Style.space(10)

          // 2x2 Rolling History Sparkline Cards
          GridLayout {
            Layout.fillWidth: true
            columns: root.narrowWidth ? 1 : 2
            columnSpacing: Theme.Style.space(10)
            rowSpacing: Theme.Style.space(10)

            MeterTile {
              objectName: "cockpitCpuTile"
              Layout.fillWidth: true
              Layout.fillHeight: true
              Layout.preferredWidth: 1
              Layout.minimumWidth: 0
              title: "CPU THERMAL & LOAD"
              value: Model.format(root.snap?.thermals?.cpu_c, "°C", 1)
              badge: root.metrics.cpuPct !== null ? Model.format(root.metrics.cpuPct, "% load", 0) : ""
              ratio: root.metrics.cpuPct !== null ? root.metrics.cpuPct / 100 : -1
              history: root.hist.cpuC || []
              minHistory: 30
              maxHistory: 95
              foreground: root.fg
              alert: (root.snap?.thermals?.cpu_c ?? 0) >= 85
              detail: (root.snap?.cpus || []).map(function(c) {
                return Model.clusterShort(c) + " " + Model.ghz(c.current_mhz)
              }).join(" · ")
            }

            MeterTile {
              objectName: "cockpitGpuTile"
              Layout.fillWidth: true
              Layout.fillHeight: true
              Layout.preferredWidth: 1
              Layout.minimumWidth: 0
              title: "GPU THERMAL & CLOCK"
              value: Model.format(root.snap?.thermals?.gpu_c, "°C", 1)
              badge: root.snap?.gpus?.length ? Model.format(root.snap.gpus[0].current_mhz, " MHz", 0) : ""
              ratio: root.snap?.gpus?.length && root.snap.gpus[0].maximum_mhz > 0
                ? (root.snap.gpus[0].current_mhz || 0) / root.snap.gpus[0].maximum_mhz : -1
              history: root.hist.gpuMhz || []
              minHistory: 0
              maxHistory: root.snap?.gpus?.length && root.snap.gpus[0].maximum_mhz > 0 ? root.snap.gpus[0].maximum_mhz : 680
              foreground: root.fg
              alert: (root.snap?.thermals?.gpu_c ?? 0) >= 85
              detail: root.snap?.gpus?.length
                ? "Adreno 740 · max " + Model.format(root.snap.gpus[0].maximum_mhz, " MHz", 0)
                  + " · " + Model.governor(root.snap.gpus[0].governor) : "—"
            }

            MeterTile {
              objectName: "cockpitFanTile"
              Layout.fillWidth: true
              Layout.fillHeight: true
              Layout.preferredWidth: 1
              Layout.minimumWidth: 0
              title: "COOLING FAN"
              value: Model.format(root.snap?.fan?.rpm, " RPM", 0)
              badge: Model.format(root.snap?.fan?.duty_percent, "% PWM", 0)
              ratio: typeof root.snap?.fan?.duty_percent === "number" ? root.snap.fan.duty_percent / 100 : -1
              history: root.hist.fanRpm || []
              minHistory: 0
              foreground: root.fg
              detail: root.ctrl.fan_owner === "kernel" ? "Kernel thermal zone fan curve"
                : ("Mode " + (root.ctrl.fan_mode || "—") + " · PWM " + Model.format(root.snap?.fan?.pwm, "", 0) + "/255")
            }

            MeterTile {
              objectName: "cockpitBatTile"
              Layout.fillWidth: true
              Layout.fillHeight: true
              Layout.preferredWidth: 1
              Layout.minimumWidth: 0
              title: "BATTERY & POWER DRAW"
              value: Model.format(root.batPower, " W", 1)
              badge: Model.format(root.snap?.battery?.capacity_percent, "%", 0)
              ratio: typeof root.snap?.battery?.capacity_percent === "number" ? root.snap.battery.capacity_percent / 100 : -1
              history: root.hist.batW || []
              minHistory: 0
              foreground: root.fg
              alert: (root.snap?.battery?.capacity_percent ?? 100) <= 15 || (root.snap?.battery?.temperature_c ?? 0) >= 45
              detail: (root.snap?.battery?.status || "—")
                + " · " + Model.format(root.snap?.battery?.voltage_v, " V", 2)
                + " · " + Model.format(root.snap?.battery?.current_a, " A", 2)
                + " · " + Model.format(root.snap?.battery?.temperature_c, "°C", 1)
            }
          }

          // Per-cluster CPU + GPU + UFS live bars
          Ui.BorderSurface {
            Layout.fillWidth: true
            implicitHeight: siliconCol.implicitHeight + Theme.Style.space(16)
            radius: Theme.Style.cornerRadius
            color: Qt.tint(Theme.Color.popups.background, Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.03))
            borderSpec: Theme.Border.surfaceSpec("popups", "border", Theme.Color.popups.border, Theme.Style.normalBorderWidth)
            ColumnLayout {
              id: siliconCol
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.margins: Theme.Style.space(8)
              spacing: Theme.Style.space(6)
              Ui.PanelSectionHeader { text: "SILICON CLOCKS & LOAD"; foreground: root.fg }
              Repeater {
                model: root.snap?.cpus ?? []
                RowLayout {
                  required property var modelData
                  Layout.fillWidth: true
                  spacing: Theme.Style.space(8)
                  Text {
                    Layout.preferredWidth: Theme.Style.space(root.narrowWidth ? 76 : 96)
                    elide: Text.ElideRight
                    text: Model.clusterShort(parent.modelData) + " (" + parent.modelData.cpus.join(",") + ")"
                    textFormat: Text.PlainText
                    color: root.fg
                    font.family: Theme.Style.font.family
                    font.pixelSize: Theme.Style.font.caption
                    font.bold: true
                  }
                  Rectangle {
                    Layout.fillWidth: true
                    Layout.minimumWidth: Theme.Style.space(36)
                    height: 6
                    radius: 3
                    color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.14)
                    Rectangle {
                      width: parent.width * Math.max(0, Math.min(1,
                        (parent.parent.modelData.maximum_mhz || 1) > 0
                          ? (parent.parent.modelData.current_mhz || 0) / parent.parent.modelData.maximum_mhz : 0))
                      height: parent.height
                      radius: 3
                      color: Theme.Color.accent
                    }
                  }
                  Text {
                    Layout.preferredWidth: Theme.Style.space(root.narrowWidth ? 132 : 176)
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignRight
                    text: Model.ghz(parent.modelData.current_mhz) + " / " + Model.ghz(parent.modelData.maximum_mhz)
                      + (typeof root.metrics.clusterPct?.[parent.modelData.id] === "number"
                        ? " · " + Model.format(root.metrics.clusterPct[parent.modelData.id], "%", 0) : "")
                    textFormat: Text.PlainText
                    color: root.fg
                    font.family: Theme.Style.font.family
                    font.pixelSize: Theme.Style.font.caption
                  }
                }
              }
              Repeater {
                model: root.snap?.gpus ?? []
                RowLayout {
                  required property var modelData
                  Layout.fillWidth: true
                  spacing: Theme.Style.space(8)
                  Text {
                    Layout.preferredWidth: Theme.Style.space(root.narrowWidth ? 76 : 96)
                    elide: Text.ElideRight
                    text: "GPU (A740)"
                    textFormat: Text.PlainText
                    color: root.fg
                    font.family: Theme.Style.font.family
                    font.pixelSize: Theme.Style.font.caption
                    font.bold: true
                  }
                  Rectangle {
                    Layout.fillWidth: true
                    Layout.minimumWidth: Theme.Style.space(36)
                    height: 6
                    radius: 3
                    color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.14)
                    Rectangle {
                      width: parent.width * Math.max(0, Math.min(1,
                        (parent.parent.modelData.maximum_mhz || 1) > 0
                          ? (parent.parent.modelData.current_mhz || 0) / parent.parent.modelData.maximum_mhz : 0))
                      height: parent.height
                      radius: 3
                      color: Theme.Color.accent
                    }
                  }
                  Text {
                    Layout.preferredWidth: Theme.Style.space(root.narrowWidth ? 132 : 176)
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignRight
                    text: Model.format(parent.modelData.current_mhz, " MHz", 0) + " / " + Model.format(parent.modelData.maximum_mhz, " MHz", 0)
                    textFormat: Text.PlainText
                    color: root.fg
                    font.family: Theme.Style.font.family
                    font.pixelSize: Theme.Style.font.caption
                  }
                }
              }
              Repeater {
                model: root.snap?.storage ?? []
                RowLayout {
                  required property var modelData
                  Layout.fillWidth: true
                  spacing: Theme.Style.space(8)
                  Text {
                    Layout.preferredWidth: Theme.Style.space(root.narrowWidth ? 76 : 96)
                    elide: Text.ElideRight
                    text: "UFS"
                    textFormat: Text.PlainText
                    color: root.fg
                    font.family: Theme.Style.font.family
                    font.pixelSize: Theme.Style.font.caption
                    font.bold: true
                  }
                  Rectangle {
                    Layout.fillWidth: true
                    Layout.minimumWidth: Theme.Style.space(36)
                    height: 6
                    radius: 3
                    color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.14)
                    Rectangle {
                      width: parent.width * Math.max(0, Math.min(1,
                        (parent.parent.modelData.maximum_mhz || 1) > 0
                          ? (parent.parent.modelData.current_mhz || 0) / parent.parent.modelData.maximum_mhz : 0))
                      height: parent.height
                      radius: 3
                      color: Theme.Color.accent
                    }
                  }
                  Text {
                    Layout.preferredWidth: Theme.Style.space(root.narrowWidth ? 132 : 176)
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignRight
                    text: Model.format(parent.modelData.current_mhz, " MHz", 0) + " · " + Model.governor(parent.modelData.governor)
                    textFormat: Text.PlainText
                    color: root.fg
                    font.family: Theme.Style.font.family
                    font.pixelSize: Theme.Style.font.caption
                  }
                }
              }
            }
          }

          // Memory/zram, Hexagon NPU/AI, and Network row (uniform height with live sparklines)
          GridLayout {
            id: summaryGrid
            Layout.fillWidth: true
            columns: root.narrowWidth ? 1 : (telemetryCol.width < Theme.Style.space(620) ? 2 : 3)
            columnSpacing: Theme.Style.space(8)
            rowSpacing: Theme.Style.space(8)

            MeterTile {
              objectName: "cockpitMemTile"
              Layout.fillWidth: true
              Layout.fillHeight: true
              Layout.preferredWidth: 1
              Layout.minimumWidth: 0
              title: "MEMORY & ZRAM"
              value: Model.gib(root.mem.ram_used_mib, 1)
              badge: typeof root.mem.zram_ratio === "number" ? root.mem.zram_ratio.toFixed(1) + "x" : ""
              ratio: typeof root.mem.ram_total_mib === "number" && root.mem.ram_total_mib > 0
                ? (root.mem.ram_used_mib || 0) / root.mem.ram_total_mib : -1
              history: root.hist.ramPct || []
              minHistory: 0
              maxHistory: 100
              foreground: root.fg
              detail: "of " + Model.gib(root.mem.ram_total_mib, 1)
                + " · CMA " + Model.mib(root.mem.cma_free_mib)
            }

            MeterTile {
              objectName: "cockpitNpuTile"
              Layout.fillWidth: true
              Layout.fillHeight: true
              Layout.preferredWidth: 1
              Layout.minimumWidth: 0
              title: "HEXAGON NPU · AI"
              value: root.inf.active ? root.inf.label
                : Model.format(root.npu.temp_c, "°C", 1)
              badge: root.inf.active
                ? (typeof root.npu.temp_c === "number" ? Model.format(root.npu.temp_c, "°C", 1) : "")
                : Model.npuStatusLabel(root.npu)
              history: root.hist.npuC || []
              minHistory: 30
              maxHistory: 95
              foreground: root.fg
              alert: (root.npu.temp_c ?? 0) >= 85
              detail: root.inf.active ? root.inf.detail : Model.npuDetailLine(root.npu)
            }

            MeterTile {
              objectName: "cockpitNetTile"
              Layout.fillWidth: true
              Layout.fillHeight: true
              Layout.preferredWidth: 1
              Layout.minimumWidth: 0
              Layout.columnSpan: summaryGrid.columns === 2 ? 2 : 1
              title: "NETWORK"
              value: root.net.present ? ("↓ " + Model.rate(root.metrics.rxBps)) : "Offline"
              badge: root.net.interface || ""
              history: root.hist.rxKbs || []
              minHistory: 0
              foreground: root.fg
              detail: root.net.present ? ("↑ " + Model.rate(root.metrics.txBps) + " · " + (root.net.state || "—")) : "No active link"
            }
          }

          // Power preset ceilings reference
          Ui.BorderSurface {
            visible: root.presetRows.length > 0
            Layout.fillWidth: true
            implicitHeight: presetCol.implicitHeight + Theme.Style.space(16)
            radius: Theme.Style.cornerRadius
            color: Qt.tint(Theme.Color.popups.background, Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.03))
            borderSpec: Theme.Border.surfaceSpec("popups", "border", Theme.Color.popups.border, Theme.Style.normalBorderWidth)
            ColumnLayout {
              id: presetCol
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.margins: Theme.Style.space(8)
              spacing: Theme.Style.space(6)
              Ui.PanelSectionHeader { text: "POWER PRESET CEILINGS · CPU GHz · GPU & UFS MHz"; foreground: root.fg }
              GridLayout {
                Layout.fillWidth: true
                columns: root.presetColumns.length
                columnSpacing: Theme.Style.space(8)
                rowSpacing: Theme.Style.space(4)
                Repeater {
                  model: root.presetColumns
                  Text {
                    required property string modelData
                    Layout.fillWidth: true
                    text: modelData
                    textFormat: Text.PlainText
                    color: root.fg
                    opacity: 0.7
                    font.family: Theme.Style.font.family
                    font.pixelSize: Theme.Style.font.caption
                  }
                }
                Repeater {
                  model: root.presetRows.reduce(function(cells, row) {
                    return cells.concat([{text: row.label, active: row.mode === root.ctrl.power_mode}].concat(
                      row.cells.map(function(cell) { return {text: cell, active: row.mode === root.ctrl.power_mode} })))
                  }, [])
                  Text {
                    required property var modelData
                    Layout.fillWidth: true
                    text: modelData.text
                    textFormat: Text.PlainText
                    color: modelData.active ? Theme.Color.accent : root.fg
                    font.bold: modelData.active
                    font.family: Theme.Style.font.family
                    font.pixelSize: Theme.Style.font.caption
                  }
                }
              }
            }
          }

          // Top 8 Hottest Thermal Sensors
          Ui.BorderSurface {
            Layout.fillWidth: true
            implicitHeight: hotCol.implicitHeight + Theme.Style.space(16)
            radius: Theme.Style.cornerRadius
            color: Qt.tint(Theme.Color.popups.background, Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.03))
            borderSpec: Theme.Border.surfaceSpec("popups", "border", Theme.Color.popups.border, Theme.Style.normalBorderWidth)
            ColumnLayout {
              id: hotCol
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.margins: Theme.Style.space(8)
              spacing: Theme.Style.space(6)
              Ui.PanelSectionHeader { text: "HOTTEST THERMAL ZONES"; foreground: root.fg }
              GridLayout {
                Layout.fillWidth: true
                columns: root.narrowWidth ? 1 : 2
                columnSpacing: Theme.Style.space(14)
                rowSpacing: Theme.Style.space(4)
                Repeater {
                  model: Model.sortedSensors(root.snap).slice(0, 8)
                  StatRow {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.minimumWidth: 0
                    label: modelData.name.replace(/-thermal$/, "")
                    value: Model.format(modelData.temperature_c, "°C", 1)
                    foreground: (modelData.temperature_c ?? 0) >= 85 ? Theme.Color.urgent : root.fg
                  }
                }
              }
            }
          }
        }
      }
    }
  }
  }
}
