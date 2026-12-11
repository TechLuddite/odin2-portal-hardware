#!/usr/bin/env python3
"""Render real Omarchy components against synthetic sysfs, outside the desktop.

Offscreen replaces only the layer-shell wrapper. --wayland-socket must refer to
a private headless compositor; it exercises the actual KeyboardPanel as well.
Neither mode installs the plugin, reads live sysfs or injects hardware input.
"""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

from fixture import tree


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--shell-dir", type=Path, default=Path("/usr/share/omarchy/shell"))
    parser.add_argument("--wayland-socket", type=Path)
    parser.add_argument("--artifacts", type=Path)
    parser.add_argument("--theme", choices=["hackerman", "catppuccin-latte", "gruvbox", "osaka-jade"])
    args = parser.parse_args()
    repo = Path(__file__).resolve().parents[1]
    if args.artifacts:
        args.artifacts = args.artifacts.resolve()
        args.artifacts.mkdir(parents=True, exist_ok=True)
    if args.wayland_socket:
        assert args.wayland_socket.is_absolute() and args.wayland_socket.is_socket()
    with tempfile.TemporaryDirectory(prefix="portal-hardware-qml-") as temp:
        root = Path(temp)
        for folder in ["home", "runtime", "config", "state", "cache", "data"]:
            (root / folder).mkdir(mode=0o700)
        for path in repo.glob("*.qml"):
            shutil.copy2(path, root / path.name)
        for path in repo.glob("*.js"):
            shutil.copy2(path, root / path.name)
        shutil.copytree(repo / "backend", root / "backend", ignore=shutil.ignore_patterns("__pycache__"))
        shutil.copytree(repo / "bin", root / "bin")
        (root / "Commons").symlink_to(args.shell_dir.resolve() / "Commons", target_is_directory=True)
        shutil.copytree(args.shell_dir / "Ui", root / "Ui")
        if not args.wayland_socket:
            hud_src = (root / "OverlayHud.qml").read_text()
            hud_src = hud_src.replace("import Quickshell.Wayland\n", "")
            hud_src = hud_src.replace("PanelWindow {", "Item {", 1)
            for prefix in ("  color: \"transparent\"\n", "  WlrLayershell.", "  exclusionMode:", "  exclusiveZone:", "  mask:"):
                hud_src = "\n".join(line for line in hud_src.splitlines() if not line.startswith(prefix.rstrip("\n"))) + "\n"
            import re as _re
            hud_src = _re.sub(r"  anchors \{[^}]*\}\n", "", hud_src)
            hud_src = _re.sub(r"  margins \{[^}]*\}\n", "", hud_src)
            (root / "OverlayHudPreview.qml").write_text(hud_src)
            (root / "Ui/KeyboardPanel.qml").write_text('''import QtQuick
Item {
  property var anchorItem: null
  property var owner: null
  property var bar: null
  property bool open: false
  property var focusTarget: null
  property real contentWidth: 480
  property real contentHeight: 600
  width: contentWidth; height: contentHeight
  visible: open
  function fittedContentWidth(v) { return v }
  function fittedContentHeight(v) { return Math.min(600, v) }
  onOpenChanged: {
    if (bar && open) bar.requestPopout(owner)
    else if (bar) bar.releasePopout(owner)
  }
}
''')
        if args.theme:
            theme = args.shell_dir.parent / "themes" / args.theme
            dest = root / "home/.local/state/omarchy/current/theme"
            dest.mkdir(parents=True)
            for name in ["colors.toml", "shell.toml"]:
                if (theme / name).exists():
                    shutil.copy2(theme / name, dest / name)
        sysroot = tree(root / "sys")
        fake_control = root / "fake-control.py"
        fake_control.write_text('''import json, sys
request = json.loads(sys.argv[-1])
assert request["op"] in {"power", "fan", "rgb", "restore", "lighting", "lights-off"}
print(json.dumps({"available": True, "owned": request["op"] != "restore", "error": "", "power_mode": request.get("mode")}))
''')
        fake_hyprctl = root / "fake-hyprctl"
        hypr_log = root / "hyprctl-calls.txt"
        fake_hyprctl.write_text(f'''#!/usr/bin/env python3
import json, pathlib, re, sys
log = pathlib.Path({str(hypr_log)!r})
args = sys.argv[1:]
if args == ["-j", "monitors"]:
    t = 1
    if log.exists():
        for line in log.read_text().splitlines():
            m = re.search(r"transform\\s*=\\s*(\\d)", line)
            if m:
                t = int(m.group(1))
    print(json.dumps([{{"name": "DSI-1", "width": 1080, "height": 1920, "refreshRate": 165.0, "x": 0, "y": 0, "scale": 1.5, "transform": t}}]))
elif len(args) == 2 and args[0] == "eval" and "hl.monitor(" in args[1] and "touchdevice" in args[1]:
    with log.open("a") as f:
        f.write(args[1] + "\\n")
    print("ok")
else:
    sys.exit(2)
''')
        fake_hyprctl.chmod(0o755)
        fake_sensor = root / "fake-sensor"
        fake_sensor.write_text('''#!/usr/bin/env python3
import sys, time
print("=== Has accelerometer (orientation: normal)", flush=True)
time.sleep(0.05)
print("Accelerometer orientation changed: bottom-up", flush=True)
time.sleep(5)
''')
        fake_sensor.chmod(0o755)
        command = ["/usr/bin/python3", "-I", "-B", str(root / "bin/odin2-portal-hardware"), "--sys-root", str(sysroot)]
        qml = '''import QtQuick
import Quickshell
import qs.Commons as Theme
import qs.Ui as Ui
ShellRoot {
  id: root
  property int stage: 0
  property int attempts: 0
  property var good: null
  property var savedForeground: null
  property var savedShellValues: null
  function check(value, message) { if (!value) throw new Error(message) }
  function enableControls() {
    service.snapshot = Object.assign({}, service.snapshot, {controls: {available: true, owned: true, rings: {}}})
  }
  function find(item, name) {
    if (item.objectName === name) return item
    for (var child of item.children || []) { var hit = find(child, name); if (hit) return hit }
    return null
  }
  function capture(name, nextStage, after) {
    root.stage = -1
    if (__ARTIFACTS__ !== "") card.grabToImage(function(result) {
      if (!result.saveToFile(__ARTIFACTS__ + "/" + name + ".png")) Qt.exit(1)
      if (after) after()
      root.stage = nextStage
    })
    else { if (after) after(); root.stage = nextStage }
  }
  QtObject {
    id: hudService
    property var snapshot: null
    property var metrics: ({cpuPct: 24, clusterPct: {}, rxBps: 128000, txBps: 32000})
    property var history: ({cpuC: [48, 52, 56, 58.2], gpuMhz: [220, 401, 680, 680], npuC: [43.2, 45.1, 46.7, 48.1],
      fanRpm: [2200, 2400, 2600, 2400], batW: [6.2, 8.1, 9.4, 9.9], ramPct: [38, 40, 42, 41], rxKbs: [12, 48, 96, 125]})
    property var controls: ({available: true, owned: true, power_mode: "performance", fan_mode: "auto", fan_percent: 40, rings: {}})
    property var lighting: ({theme_color: "blue", sides: {left: {mode: "theme", red: 0, green: 0, blue: 255, brightness: 128}, right: {mode: "theme", red: 0, green: 0, blue: 255, brightness: 128}}})
    property string overlayMode: "off"
    property string overlayCorner: "top-left"
    property bool windowOpen: false
    property bool displayAvailable: true
    property int displayTransform: 1
    property bool autoRotate: false
    property string rotationError: ""
    property bool controlling: false
    property string controlError: ""
    function setOverlayMode(m) { overlayMode = m }
    function setOverlayCorner(c) { overlayCorner = c }
    function setWindowOpen(o) { windowOpen = !!o }
    function setRotationDegrees(d) { displayTransform = d === 90 ? 0 : (d === 180 ? 3 : (d === 270 ? 2 : 1)) }
    function setAutoRotate(on) { autoRotate = !!on }
    function control(req) {}
  }
  DashboardWindow { id: cockpitPreview; service: hudService }
  Service { id: service; startupManaged: false; readerCommand: __COMMAND__; controlCommand: __CONTROL__
    monitorReadCommand: __MON_READ__; hyprctlBin: __HYPRCTL__; sensorCommand: __SENSOR__ }
  QtObject {
    id: bar
    property bool vertical: false
    property bool foregroundAnimationEnabled: false
    property string position: "top"
    property int barSize: 30
    property color barForeground: "#090f0d"
    property color foreground: Theme.Color.popups.text
    property color background: Theme.Color.popups.background
    property color urgent: Theme.Color.urgent
    property string fontFamily: Theme.Style.font.family
    property var activePopout: null
    property QtObject shell: QtObject { function serviceFor(name) { return service } }
    function requestPopout(owner) { activePopout = owner }
    function releasePopout(owner) { if (activePopout === owner) activePopout = null }
    function showTooltip(owner, text) {}
    function hideTooltip(owner) {}
  }
  FloatingWindow {
    id: window
    visible: true
    implicitWidth: 540
    implicitHeight: 700
    color: Theme.Color.popups.background
    Ui.BorderSurface {
      id: card
      x: 24; y: 24
      width: monitor.width + contentLeftInset + contentRightInset
      height: monitor.implicitHeight + contentTopInset + contentBottomInset
      padding: Theme.Style.space(14)
      color: Theme.Color.popups.background
      radius: Theme.Style.cornerRadius
      borderSpec: Theme.Border.surfaceSpec("popups", "border", Theme.Color.popups.border, Math.max(1, Theme.Style.space(2)))
      MonitorContent {
        id: monitor
        width: Math.min(Theme.Style.space(460), window.width - 80)
        x: card.contentLeftInset; y: card.contentTopInset
        service: service
      }
    }
    BarWidget { id: widget; bar: bar; width: 30; height: 30 }
    __HUD_PREVIEW__
  }
  Timer {
    interval: 100; running: true; repeat: true
    onTriggered: {
      try {
        if (++root.attempts > 100) throw new Error("fixture timeout at stage " + root.stage)
        if (root.stage < 0) return
        if (root.stage === 0) {
          if (!service.snapshot || service.busy) return
          root.check(service.supported && !service.stale, "real reader supported")
          root.check(service.snapshot.thermals.cpu_c === 95.5, "hottest sensor")
          root.good = service.snapshot
          root.savedForeground = Theme.Color.foreground
          root.savedShellValues = Theme.Color.shellValues
          widget.open()
          root.stage++
        } else if (root.stage === 1) {
          root.check(widget.opened && service.readers.length === 1, "popup requests fast readings")
          root.check(widget.panel.form.foreground.toString() === Theme.Color.popups.text.toString(), "popup text uses popup palette when transparent bar text differs")
          widget.close()
          root.check(!widget.opened && service.readers.length === 0, "popup releases fast readings")
          root.check(root.find(monitor, "fanRpm").value === "2400 RPM", "real fan readout")
          root.capture("overview", 2, function() { monitor.currentTab = "clocks" })
        } else if (root.stage === 2) {
          root.check(root.find(monitor, "gpuClock").value === "680 MHz", "GPU units")
          root.capture("clocks", 3, function() { monitor.currentTab = "sensors" })
        } else if (root.stage === 3) {
          root.capture("sensors", 4, function() { monitor.currentTab = "overview"; monitor.width = 300 })
        } else if (root.stage === 4) {
          root.check(root.find(monitor, "monitorTabs").width <= monitor.width, "narrow tabs fit")
          var updated = JSON.parse(JSON.stringify(root.good))
          updated.fan.rpm = 0; updated.battery.capacity_percent = 0
          root.capture("narrow", 5, function() { service.accept(JSON.stringify(updated)) })
        } else if (root.stage === 5) {
          root.check(root.find(monitor, "fanRpm").value === "0 RPM", "zero RPM stays zero")
          root.check(root.find(monitor, "batteryCharge").value === "0%", "zero charge stays zero")
          service.accept("broken-json")
          root.check(service.stale && service.snapshot.battery.capacity_percent === 0, "failed read retains stale values")
          root.capture("unavailable", 6, function() {
            service.accept(JSON.stringify(root.good))
            root.check(!service.stale, "valid sample recovers")
            Theme.Color.foreground = "#123456"
            Theme.Color.shellValues = {}
          })
        } else if (root.stage === 6) {
          root.check(monitor.foreground.toString() === "#123456", "live theme binding")
          root.check(widget.panel.form.foreground.toString() === "#123456", "real popup follows live theme changes independently of bar")
          Theme.Color.shellValues = {"popups.text": "#e8c070", "bar.text": "#090f0d"}
          root.check(widget.panel.form.foreground.toString() === "#e8c070", "popup surface override wins over global and bar text")
          var unknown = JSON.parse(JSON.stringify(root.good))
          unknown.supported = false; unknown.reason = "This plugin currently supports the AYN Odin 2 Portal."
          service.accept(JSON.stringify(unknown))
          root.stage++
        } else if (root.stage === 7) {
          root.check(!root.find(monitor, "monitorTabs").visible, "unsupported device has no monitor tabs")
          root.capture("unsupported", 8)
        } else if (root.stage === 8) {
          Theme.Color.foreground = root.savedForeground
          Theme.Color.shellValues = root.savedShellValues
          var controlled = JSON.parse(JSON.stringify(root.good))
          controlled.controls = {available: true, owned: false, fan_mode: "manual", fan_percent: 40, rings: {}}
          service.accept(JSON.stringify(controlled))
          monitor.width = 460
          monitor.currentTab = "overview"
          monitor.lightsOpen = false
          root.stage++
        } else if (root.stage === 9) {
          root.check(root.find(monitor, "powerPresets").enabled, "helper enables power presets on overview")
          root.check(root.find(monitor, "thermalWarning") === null, "no shifting thermal warning text on overview")
          root.find(monitor, "powerPresets").changed("saver")
          root.check(JSON.parse(service.requestPayload).op === "power", "power command")
          root.capture("controls-power", 10)
        } else if (root.stage === 10) {
          if (service.controlling) return
          root.enableControls()
          root.find(monitor, "fanModes").changed("manual")
          root.check(JSON.parse(service.requestPayload).percent === 40, "fan command percent")
          root.capture("controls-fan", 11, function() { monitor.lightsOpen = true })
        } else if (root.stage === 11) {
          if (service.controlling) return
          root.enableControls()
          root.find(monitor, "applyLights").clicked()
          root.check(JSON.parse(service.requestPayload).blue === 255, "RGB command")
          root.capture("controls-lights", 12, function() { monitor.width = 300 })
        } else if (root.stage === 12) {
          if (service.controlling) return
          root.enableControls()
          root.find(monitor, "lightModes").changed("theme")
          root.check(JSON.parse(service.requestPayload).mode === "theme", "follow theme sends explicit choice")
          root.stage = 120
        } else if (root.stage === 120) {
          if (service.controlling) return
          root.enableControls()
          service.snapshot = Object.assign({}, service.snapshot, {lighting: {theme_color: "white", sides: {
            left: {mode: "theme", red: 255, green: 255, blue: 255, brightness: 166},
            right: {mode: "theme", red: 255, green: 255, blue: 255, brightness: 166}}}})
          root.check(!root.find(monitor, "ringColors").enabled, "theme mode disables manual color picks")
          root.check(root.find(monitor, "brightnessSlider").value === 65, "saved brightness shown")
          root.find(monitor, "applyLights").clicked()
          root.check(JSON.parse(service.requestPayload).op === "lighting", "brightness preserves theme mode")
          root.stage = 121
        } else if (root.stage === 121) {
          if (service.controlling) return
          root.enableControls()
          root.find(monitor, "lightsOff").clicked()
          root.check(JSON.parse(service.requestPayload).op === "lights-off", "off preserves saved color and mode")
          root.stage = 122
        } else if (root.stage === 122) {
          if (service.controlling) return
          root.enableControls()
          root.check(root.find(monitor, "ringColors").width <= monitor.width, "narrow color buttons fit")
          root.capture("controls-narrow", 123, function() { monitor.width = 460; monitor.lightsOpen = false; monitor.currentTab = "clocks" })
        } else if (root.stage === 123) {
          if (service.controlling) return
          root.enableControls()
          var table = root.find(monitor, "presetTable")
          root.check(table.columns === monitor.presetColumns.length, "details preset table has expected columns")
          root.check(monitor.presetRows.length === 3, "details preset table has one row per level")
          root.find(monitor, "restoreHardware").clicked()
          root.check(JSON.parse(service.requestPayload).op === "restore", "restore command in details")
          root.capture("details-presets", 13)
        } else if (root.stage === 13) {
          if (service.controlling || service.busy) return
          root.enableControls()
          root.check(widget.panel.navigate({op: "section", value: "lights"}).ok, "semantic navigation to lights")
          root.check(widget.panel.form.currentTab === "overview" && widget.panel.form.lightsOpen === true, "lights navigation opens inline drawer")
          root.check(widget.panel.navigate({op: "eval", value: "Qt.quit()"}).error, "no evaluation operation")
          root.check(widget.panel.navigate({op: "section", value: "fan", command: "true"}).error, "unknown field rejected")
          root.check(widget.panel.navigate({op: "scroll", value: -999}).ok, "bounded scroll action")
          root.check(widget.panel.inspect().scroll.y === 0, "scroll clamps to zero")
          root.check(widget.panel.navigate({op: "open"}).ok, "bridge opens its own popup")
          root.stage++
        } else if (root.stage === 14) {
          if (service.busy) return
          root.enableControls()
          root.check(widget.panel.inspect().scene.nodes.length > 10, "real QML scene inspection")
          root.check(widget.panel.inspect().scene.nodes.length <= 256, "bounded QML scene")
          root.check(widget.panel.inspect().scene.nodes.some(function(node) { return node.name === "ringColors" }), "inline lights drawer in live scene")
          root.check(widget.panel.navigate({op: "section", value: "power"}).ok, "power section collapses lights drawer")
          root.check(!widget.panel.inspect().scene.nodes.some(function(node) { return node.name === "ringColors" }), "collapsed drawer excluded")
          root.check(widget.panel.navigate({op: "close"}).ok, "bridge closes its own popup")
          service.setWindowOpen(true)
          root.stage++
        } else if (root.stage === 15) {
          root.check(service.windowOpen === true, "full window cockpit opens")
          service.setWindowOpen(false)
          root.check(service.windowOpen === false, "full window cockpit closes")
          var withNpu = JSON.parse(JSON.stringify(root.good))
          withNpu.thermals.cpu_c = 58.2
          withNpu.thermals.gpu_c = 45.1
          withNpu.thermals.npu_c = 48.1
          withNpu.npu = {present: true, cdsp_state: "running", fastrpc_ready: true, dma_heap_ready: true,
            temp_c: 48.1, clients: ["voxtype-gguf-worker"], active_clients: 1}
          withNpu.network = {present: true, interface: "wlp1s0", state: "up", rx_bytes: 102400, tx_bytes: 20480}
          withNpu.memory = {ram_total_mib: 15462, ram_used_mib: 6144, zram_ratio: 3.2, cma_free_mib: 96}
          hudService.snapshot = withNpu
          hudService.overlayMode = "full"
          root.stage = 16
        } else if (root.stage === 16) {
          var hudContent = __HUD_ROOT__
          var npuHead = root.find(hudContent, "hudNpuHeadline")
          var npuDet = root.find(hudContent, "hudNpuDetail")
          var gCpu = root.find(hudContent, "hudCpuGraph")
          var gGpu = root.find(hudContent, "hudGpuGraph")
          var gNpu = root.find(hudContent, "hudNpuGraph")
          var gBat = root.find(hudContent, "hudBatGraph")
          root.check(npuHead && npuHead.visible && npuHead.text.indexOf("48.1°C · Active") !== -1, "HUD NPU headline")
          root.check(npuDet && npuDet.visible && npuDet.text === "Hexagon v73 · voxtype-gguf-worker", "HUD NPU detail")
          root.check(gCpu && gGpu && gNpu && gBat, "HUD sparklines exist")
          var cpuRight = gCpu.mapToItem(hudContent, gCpu.width, 0).x
          var gpuRight = gGpu.mapToItem(hudContent, gGpu.width, 0).x
          var npuRight = gNpu.mapToItem(hudContent, gNpu.width, 0).x
          var batRight = gBat.mapToItem(hudContent, gBat.width, 0).x
          root.check(Math.abs(gpuRight - cpuRight) < 0.5, "GPU graph aligns right with CPU graph: " + gpuRight + " vs " + cpuRight)
          root.check(Math.abs(npuRight - cpuRight) < 0.5, "NPU graph aligns right with CPU graph: " + npuRight + " vs " + cpuRight)
          root.check(Math.abs(batRight - cpuRight) < 0.5, "BAT graph aligns right with CPU graph: " + batRight + " vs " + cpuRight)
          var fullSurface = root.find(hudContent, "hudFullCard")
          root.stage = -1
          if (__ARTIFACTS__ !== "" && fullSurface) fullSurface.grabToImage(function(result) {
            if (!result.saveToFile(__ARTIFACTS__ + "/hud-full.png")) Qt.exit(1)
            hudService.overlayMode = "off"
            hudService.windowOpen = true
            root.stage = 17
          })
          else { hudService.overlayMode = "off"; hudService.windowOpen = true; root.stage = 17 }
        } else if (root.stage === 17) {
          var cRoot = cockpitPreview.contentItem
          var cMem = root.find(cRoot, "cockpitMemTile")
          var cNpu = root.find(cRoot, "cockpitNpuTile")
          var cNet = root.find(cRoot, "cockpitNetTile")
          root.check(cMem && cNpu && cNet, "cockpit summary tiles exist")
          root.check(Math.abs(cMem.height - cNpu.height) < 1.0 && Math.abs(cMem.height - cNet.height) < 1.0,
            "cockpit summary tiles equal height: " + cMem.height + " vs " + cNpu.height + " vs " + cNet.height)
          var cBody = root.find(cRoot, "cockpitBody")
          root.stage = -1
          if (__ARTIFACTS__ !== "" && cBody) cBody.grabToImage(function(result) {
            if (!result.saveToFile(__ARTIFACTS__ + "/cockpit-wide.png")) Qt.exit(1)
            hudService.windowOpen = false
            root.stage = 18
          })
          else { hudService.windowOpen = false; root.stage = 18 }
        } else if (root.stage === 18) {
          root.check(service.displayAvailable === true && service.displayName === "DSI-1", "display detected")
          root.check(service.displayTransform === 1, "initial landscape transform")
          root.check(service.setRotationDegrees(90), "manual rotate to 90 deg")
          root.check(service.displayTransform === 0, "manual transform 0 applied")
          root.check(service.setAutoRotate(true), "auto-rotate enabled")
          root.stage = 19
        } else if (root.stage === 19) {
          if (service.displayTransform !== 3) return
          root.check(service.accelAvailable === true && service.autoRotate === true, "sensor auto-rotated to bottom-up")
          root.check(service.setRotationDegrees(0), "manual override restores 0 deg")
          root.check(service.autoRotate === false && service.displayTransform === 1, "manual override disables auto-rotate")
          root.stage = 20
        } else {
          console.log("PORTAL HARDWARE QML PASS")
          Qt.quit()
        }
      } catch (error) { console.error(error); Qt.exit(1) }
    }
  }
}
'''.replace("__COMMAND__", json.dumps(command)).replace("__CONTROL__", json.dumps(["/usr/bin/python3", "-I", "-B", str(fake_control)])).replace("__MON_READ__", json.dumps([str(fake_hyprctl), "-j", "monitors"])).replace("__HYPRCTL__", json.dumps(str(fake_hyprctl))).replace("__SENSOR__", json.dumps([str(fake_sensor)])).replace("__ARTIFACTS__", json.dumps(str(args.artifacts) if args.artifacts else "")).replace("__HUD_PREVIEW__", "OverlayHudPreview { id: hudPreview; x: 24; y: 24; service: hudService }" if not args.wayland_socket else "OverlayHud { id: hudPreview; service: hudService }").replace("__HUD_ROOT__", "hudPreview" if not args.wayland_socket else "hudPreview.contentItem")
        (root / "shell.qml").write_text(qml)
        env = {**os.environ, "HOME": str(root / "home"), "XDG_RUNTIME_DIR": str(root / "runtime"),
               "XDG_CONFIG_HOME": str(root / "config"), "XDG_STATE_HOME": str(root / "state"),
               "XDG_CACHE_HOME": str(root / "cache"), "XDG_DATA_HOME": str(root / "data"),
               "DBUS_SESSION_BUS_ADDRESS": "unix:path=/nonexistent", "QT_QPA_PLATFORM": "offscreen",
               "QT_QPA_PLATFORMTHEME": "", "QT_QUICK_CONTROLS_STYLE": "Basic",
               "QT_QUICK_BACKEND": "software", "LANG": "C.UTF-8"}
        for name in ["DISPLAY", "WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE", "SWAYSOCK", "QS_CONFIG_PATH", "QS_CONFIG_NAME"]:
            env.pop(name, None)
        if args.wayland_socket:
            env.update(QT_QPA_PLATFORM="wayland", WAYLAND_DISPLAY=str(args.wayland_socket))
        proc = subprocess.run(["quickshell", "--no-color", "-p", str(root / "shell.qml")],
                              env=env, text=True, capture_output=True, timeout=20)
        output = proc.stdout + proc.stderr
        print(output, end="")
        forbidden = ["Binding loop", "recursive rearrange", "TypeError:", "ReferenceError:",
                     "Unable to assign", "Failed to load", "ERROR:"]
        if proc.returncode or "PORTAL HARDWARE QML PASS" not in output or any(s in output for s in forbidden):
            raise SystemExit(1)


if __name__ == "__main__":
    main()
