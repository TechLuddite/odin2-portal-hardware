import QtQuick
import QtQuick.Layouts
import qs.Commons as Theme
import qs.Ui as Ui
import "Model.js" as Model

ColumnLayout {
  id: root
  property var service: null
  property color foreground: Theme.Color.popups.text
  property bool lightsCustomOpen: false
  property string side: "both"
  property int fanPercent: 40
  property bool fanDragging: false
  property int brightness: 50
  property string colorName: "blue"
  property var colors: ({red: [255,0,0], green: [0,255,0], blue: [0,0,255], purple: [180,0,255], white: [255,255,255]})
  readonly property var savedLights: service?.lighting?.sides ?? ({})
  readonly property string lightMode: root.side === "both"
    ? (root.savedLights.left?.mode === root.savedLights.right?.mode ? (root.savedLights.left?.mode || "manual") : "mixed")
    : (root.savedLights[root.side]?.mode || "manual")
  property string lastSelection: ""
  readonly property var state: service?.controls ?? ({available: false})
  readonly property bool ready: state.available === true && !state.occupied && !state.recovering && !service?.controlling
  readonly property bool kernelFan: state.fan_owner === "kernel"
  spacing: Theme.Style.space(10)

  function syncFan() {
    if (root.fanDragging) return
    var reported = root.state?.fan_percent
    if (typeof reported === "number" && isFinite(reported) && reported >= 30 && reported <= 100)
      root.fanPercent = Math.round(reported)
  }
  function selection() {
    var saved = root.savedLights[root.side === "both" ? "left" : root.side]
    var key = root.side + JSON.stringify(saved)
    if (key === root.lastSelection) return
    root.lastSelection = key
    if (!saved) return
    root.brightness = Math.round(saved.brightness / 255 * 100)
    for (var name in root.colors) {
      var c = root.colors[name]
      if (saved.red === c[0] && saved.green === c[1] && saved.blue === c[2]) root.colorName = name
    }
  }
  onSavedLightsChanged: root.selection()
  onSideChanged: root.selection()
  onStateChanged: root.syncFan()
  Component.onCompleted: { root.selection(); root.syncFan() }

  function send(request) { if (root.ready && root.service) root.service.control(request) }
  function lights(off) {
    if (off) { root.send({op: "lights-off", side: root.side}); return }
    if (root.lightMode === "theme") {
      root.send({op: "lighting", side: root.side, mode: "theme", brightness: Math.round(root.brightness * 255 / 100)})
      return
    }
    var rgb = root.colors[root.colorName]
    root.send({op: "rgb", side: root.side, red: rgb[0], green: rgb[1], blue: rgb[2],
      brightness: Math.round(root.brightness * 255 / 100)})
  }

  Text {
    Layout.fillWidth: true
    text: root.service?.controlError || root.state.error || (root.state.occupied ? "Another panel controls this device." : "")
    visible: text !== ""
    textFormat: Text.PlainText
    wrapMode: Text.Wrap
    color: Theme.Color.urgent
    font.family: Theme.Style.font.family
    font.pixelSize: Theme.Style.font.caption
  }

  Text {
    objectName: "thermalWarning"
    Layout.fillWidth: true
    visible: (Model.temperature(root.service?.snapshot) ?? 0) >= 85
    text: "Hot: " + Model.format(Model.temperature(root.service?.snapshot), "°C", 1) + ". Fan "
      + Model.format(root.service?.snapshot?.fan?.duty_percent, "%", 0) + " · "
      + Model.format(root.service?.snapshot?.fan?.rpm, " RPM", 0) + ". Consider reducing load or lowering power level."
    textFormat: Text.PlainText
    wrapMode: Text.Wrap
    color: Theme.Color.urgent
    font.family: Theme.Style.font.family
    font.pixelSize: Theme.Style.font.caption
  }

  Text {
    Layout.fillWidth: true
    visible: !root.state.available
    text: "Monitoring only. Install the separate Portal hardware helper to enable controls; see the README."
    textFormat: Text.PlainText
    wrapMode: Text.Wrap
    color: root.foreground
    opacity: 0.78
    font.family: Theme.Style.font.family
    font.pixelSize: Theme.Style.font.caption
  }

  // Power preset controls
  ColumnLayout {
    Layout.fillWidth: true
    spacing: Theme.Style.space(6)
    Ui.PanelSectionHeader { text: "POWER LEVEL"; foreground: root.foreground }
    Ui.ButtonGroup {
      objectName: "powerPresets"
      Layout.fillWidth: true
      enabled: root.ready
      foreground: root.foreground
      options: [{value: "saver", label: "Save"}, {value: "balanced", label: "Balanced"}, {value: "performance", label: "Full"}]
      value: root.state.power_mode || ""
      onChanged: function(value) { root.send({op: "power", mode: value}) }
    }
  }

  Ui.PanelSeparator { Layout.fillWidth: true; foreground: root.foreground }

  // Fan controls
  ColumnLayout {
    Layout.fillWidth: true
    spacing: Theme.Style.space(6)
    Ui.PanelSectionHeader { text: "COOLING FAN"; foreground: root.foreground }
    Text {
      objectName: "kernelFanNote"
      visible: root.kernelFan
      Layout.fillWidth: true
      text: "Kernel thermal zones drive the fan. Manual fan modes are unavailable."
      textFormat: Text.PlainText
      wrapMode: Text.Wrap
      color: root.foreground
      opacity: 0.72
      font.family: Theme.Style.font.family
      font.pixelSize: Theme.Style.font.caption
    }
    Ui.ButtonGroup {
      objectName: "fanModes"
      visible: !root.kernelFan
      Layout.fillWidth: true
      enabled: root.ready
      foreground: root.foreground
      options: [{value: "auto", label: "Auto"}, {value: "manual", label: "Manual"}, {value: "max", label: "Max"}]
      value: root.state.fan_mode || ""
      onChanged: function(value) { root.send({op: "fan", mode: value, percent: root.fanPercent}) }
    }
    RowLayout {
      visible: !root.kernelFan && root.state.fan_mode === "manual"
      Layout.fillWidth: true
      spacing: Theme.Style.space(8)
      Text {
        text: root.fanPercent + "%"
        textFormat: Text.PlainText
        color: Theme.Color.accent
        font.family: Theme.Style.font.family
        font.pixelSize: Theme.Style.font.caption
        font.bold: true
        Layout.preferredWidth: Theme.Style.space(38)
      }
      Ui.PanelSlider {
        objectName: "fanSlider"
        Layout.fillWidth: true
        enabled: root.ready
        minimum: 30; maximum: 100; integer: true; step: 5
        value: root.fanPercent
        onMoved: function(value) { root.fanDragging = true; root.fanPercent = Math.round(value) }
        onReleased: function(value) { root.fanDragging = false; root.fanPercent = Math.round(value); root.send({op: "fan", mode: "manual", percent: Math.round(value)}) }
      }
    }
    StatRow {
      Layout.fillWidth: true
      label: "Live fan"
      value: Model.format(root.service?.snapshot?.fan?.rpm, " RPM", 0) + " · " + Model.format(root.service?.snapshot?.fan?.duty_percent, "%", 0)
      foreground: root.foreground
    }
  }

  Ui.PanelSeparator { Layout.fillWidth: true; foreground: root.foreground }

  // Joystick ring lighting controls
  ColumnLayout {
    Layout.fillWidth: true
    spacing: Theme.Style.space(6)
    Ui.PanelSectionHeader { text: "JOYSTICK RINGS"; foreground: root.foreground }
    RowLayout {
      Layout.fillWidth: true
      spacing: Theme.Style.space(6)
      Ui.Button {
        Layout.fillWidth: true
        text: "Theme"
        foreground: root.foreground
        bordered: true
        selected: root.savedLights.left?.mode === "theme" && root.savedLights.right?.mode === "theme"
        enabled: root.ready
        onClicked: root.send({op: "lighting", side: "both", mode: "theme"})
      }
      Ui.Button {
        Layout.fillWidth: true
        text: "Off"
        foreground: root.foreground
        bordered: true
        enabled: root.ready
        onClicked: root.send({op: "lights-off", side: "both"})
      }
      Ui.Button {
        Layout.fillWidth: true
        text: root.lightsCustomOpen ? "Custom ▴" : "Custom ▾"
        foreground: root.foreground
        bordered: true
        selected: root.lightsCustomOpen
        onClicked: root.lightsCustomOpen = !root.lightsCustomOpen
      }
    }

    ColumnLayout {
      visible: root.lightsCustomOpen
      Layout.fillWidth: true
      spacing: Theme.Style.space(6)
      Ui.ButtonGroup {
        Layout.fillWidth: true
        foreground: root.foreground
        options: [{value: "both", label: "Both"}, {value: "left", label: "Left"}, {value: "right", label: "Right"}]
        value: root.side
        onChanged: function(value) { root.side = value }
      }
      Ui.ButtonGroup {
        objectName: "lightModes"
        Layout.fillWidth: true
        foreground: root.foreground
        enabled: root.ready
        options: [{value: "manual", label: "Manual"}, {value: "theme", label: "Follow theme"}]
        value: root.lightMode
        onChanged: function(value) { root.send({op: "lighting", side: root.side, mode: value}) }
      }
      Ui.ButtonGroup {
        objectName: "ringColors"
        Layout.fillWidth: true
        enabled: root.lightMode !== "theme"
        foreground: root.foreground
        options: [{value: "red", label: "Red"}, {value: "green", label: "Green"}, {value: "blue", label: "Blue"}]
        value: root.colorName
        onChanged: function(value) { root.colorName = value }
      }
      Ui.ButtonGroup {
        Layout.fillWidth: true
        enabled: root.lightMode !== "theme"
        foreground: root.foreground
        options: [{value: "purple", label: "Purple"}, {value: "white", label: "White"}]
        value: root.colorName
        onChanged: function(value) { root.colorName = value }
      }
      RowLayout {
        Layout.fillWidth: true
        spacing: Theme.Style.space(8)
        Text {
          text: root.brightness + "%"
          textFormat: Text.PlainText
          color: Theme.Color.accent
          font.family: Theme.Style.font.family
          font.pixelSize: Theme.Style.font.caption
          font.bold: true
          Layout.preferredWidth: Theme.Style.space(38)
        }
        Ui.PanelSlider {
          objectName: "brightnessSlider"
          Layout.fillWidth: true
          minimum: 0; maximum: 100; integer: true; step: 5
          value: root.brightness
          onMoved: function(value) { root.brightness = Math.round(value) }
        }
      }
      RowLayout {
        Layout.fillWidth: true
        spacing: Theme.Style.space(6)
        Ui.Button {
          objectName: "applyLights"
          Layout.fillWidth: true
          text: root.lightMode === "theme" ? "Apply brightness" : "Apply color"
          foreground: root.foreground
          bordered: true
          focusable: true
          enabled: root.ready
          onClicked: root.lights(false)
        }
        Ui.Button {
          objectName: "lightsOff"
          text: "Lights off"
          foreground: root.foreground
          bordered: true
          focusable: true
          enabled: root.ready
          onClicked: root.lights(true)
        }
      }
    }

    StatRow { Layout.fillWidth: true; label: "Left ring"; value: Model.ringSummary(root.state.rings, "l"); foreground: root.foreground }
    StatRow { Layout.fillWidth: true; label: "Right ring"; value: Model.ringSummary(root.state.rings, "r"); foreground: root.foreground }
  }

  Ui.PanelSeparator {
    visible: root.service?.displayAvailable === true
    Layout.fillWidth: true
    foreground: root.foreground
  }

  // Screen rotation controls (manual + auto-rotate)
  ColumnLayout {
    visible: root.service?.displayAvailable === true
    Layout.fillWidth: true
    spacing: Theme.Style.space(6)
    Ui.PanelSectionHeader { text: "SCREEN ROTATION"; foreground: root.foreground }
    Ui.ButtonGroup {
      objectName: "cockpitRotationModes"
      Layout.fillWidth: true
      foreground: root.foreground
      options: [
        {value: "0", label: "0°"},
        {value: "90", label: "90°"},
        {value: "180", label: "180°"},
        {value: "270", label: "270°"}
      ]
      value: String(Model.transformToDegrees(root.service?.displayTransform ?? 1))
      onChanged: function(value) { if (root.service) root.service.setRotationDegrees(Number(value)) }
    }
    RowLayout {
      Layout.fillWidth: true
      spacing: Theme.Style.space(8)
      Ui.Button {
        objectName: "cockpitAutoRotateButton"
        text: root.service?.autoRotate ? "Auto-rotate: On" : "Auto-rotate: Off"
        foreground: root.foreground
        bordered: true
        selected: root.service?.autoRotate === true
        focusable: true
        onClicked: if (root.service) root.service.setAutoRotate(!root.service.autoRotate)
      }
      Text {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignRight
        text: Model.rotationLabel(root.service?.displayTransform ?? 1)
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: root.foreground
        opacity: 0.72
        font.family: Theme.Style.font.family
        font.pixelSize: Theme.Style.font.caption
      }
    }
    Text {
      visible: (root.service?.rotationError || "") !== ""
      Layout.fillWidth: true
      text: root.service?.rotationError || ""
      textFormat: Text.PlainText
      wrapMode: Text.Wrap
      color: Theme.Color.urgent
      font.family: Theme.Style.font.family
      font.pixelSize: Theme.Style.font.caption
    }
  }

  Ui.PanelSeparator { Layout.fillWidth: true; foreground: root.foreground }

  ColumnLayout {
    Layout.fillWidth: true
    spacing: Theme.Style.space(4)
    Text {
      Layout.fillWidth: true
      text: "Auto fan follows the hottest CPU or GPU reading (30% min). High temps or missing sensors force full speed."
      textFormat: Text.PlainText
      wrapMode: Text.Wrap
      color: root.foreground
      opacity: 0.68
      font.family: Theme.Style.font.family
      font.pixelSize: Math.max(10, Theme.Style.font.caption - 1)
    }
    Ui.Button {
      objectName: "restoreHardware"
      Layout.fillWidth: true
      Layout.topMargin: Theme.Style.space(4)
      text: "Restore previous settings"
      foreground: root.foreground
      bordered: true
      focusable: true
      enabled: root.state.available && !root.state.occupied && !root.service?.controlling
      onClicked: if (root.service) root.service.control({op: "restore"})
    }
  }
}
