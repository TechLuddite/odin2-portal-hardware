import QtQuick
import Quickshell
import Quickshell.Io
import "Model.js" as Model

Item {
  id: root
  property var shell: null
  property var panelRoot: null
  property var manifest: null
  property var snapshot: null
  property string lastError: ""
  property var readers: []
  property double sampledAt: 0
  readonly property double instanceEpoch: Date.now()
  property bool timedOut: false
  property string sessionToken: "portal_" + Date.now().toString(36) + "_" + Math.random().toString(36).slice(2) + "_panel"
  property var controls: snapshot?.controls ?? ({available: false})
  property string controlError: ""
  property bool controlling: writer.running || startup.running || bootstrap.running || lightSync.running
  property bool lightingManaged: startupManaged
  property var lighting: snapshot?.lighting ?? ({sides: {}})
  property var lightingCommand: root.controlCommand.concat(["--sync-lights", "--session", root.sessionToken])
  property bool lightingFailed: false
  property bool startupManaged: true
  property bool handoffManaged: true
  property var handoffCommand: root.controlCommand.concat(["--adopt-session"])
  property bool startupSuppressed: false
  property bool startupReady: false
  property var startupCommand: root.controlCommand.concat(["--startup", "--session", root.sessionToken])
  property string requestPayload: ""
  property double leaseTouchedAt: 0
  property var controlCommand: ["/usr/bin/python3", "-I", "-B",
    Qt.resolvedUrl("bin/odin2-portal-hardware").toString().replace(/^file:\/\//, "")]
  readonly property bool busy: reader.running
  readonly property bool supported: snapshot?.supported === true
  readonly property bool stale: lastError !== ""
  property string overlayMode: "off"
  property string overlayCorner: "top-left"
  property bool windowOpen: false
  property string displayName: "DSI-1"
  property int displayTransform: 1
  property double displayScale: 1.5
  property int displayX: 0
  property int displayY: 0
  property bool displayAvailable: false
  property bool autoRotate: false
  property bool accelAvailable: false
  property string rotationError: ""
  property var monitorReadCommand: ["/usr/bin/hyprctl", "-j", "monitors"]
  property var hyprctlBin: "/usr/bin/hyprctl"
  property var sensorCommand: ["/usr/bin/monitor-sensor", "--accel"]
  property var rotateCommand: []
  property var metrics: ({cpuPct: null, clusterPct: {}, rxBps: null, txBps: null})
  property var history: ({cpuC: [], gpuC: [], npuC: [], cpuPct: [], fanRpm: [], fanPct: [], batW: [], gpuMhz: [], ramPct: [], rxKbs: [], txKbs: []})
  property var lastCpuTicks: null
  property var lastNetSample: null
  readonly property int maxHistory: 60
  // An explicit argv also lets the isolated fixture run a fake sysfs tree.
  property var readerCommand: ["/usr/bin/python3", "-I", "-B",
    Qt.resolvedUrl("bin/odin2-portal-hardware").toString().replace(/^file:\/\//, ""), "--session", root.sessionToken]

  function setOverlayMode(mode) {
    if (mode !== "off" && mode !== "compact" && mode !== "full") return false
    root.overlayMode = mode
    if (mode !== "off") root.refresh()
    return true
  }
  function cycleOverlay() {
    var next = root.overlayMode === "off" ? "compact" : (root.overlayMode === "compact" ? "full" : "off")
    root.setOverlayMode(next)
    return next
  }
  function setOverlayCorner(corner) {
    if (corner !== "top-left" && corner !== "top-right" && corner !== "bottom-left" && corner !== "bottom-right") return false
    root.overlayCorner = corner
    return true
  }
  function setWindowOpen(open) {
    root.windowOpen = !!open
    if (root.windowOpen) { root.refresh(); root.refreshDisplay() }
    return root.windowOpen
  }
  function toggleWindow() { return root.setWindowOpen(!root.windowOpen) }

  function refreshDisplay() {
    if (!monitorReader.running && root.monitorReadCommand.length > 0) monitorReader.running = true
  }
  function applyDisplayTransform(transform, fromSensor) {
    var t = Number(transform)
    if (t !== 0 && t !== 1 && t !== 2 && t !== 3) return false
    if (!fromSensor && root.autoRotate) root.setAutoRotate(false)
    if (!/^[A-Za-z0-9._-]+$/.test(root.displayName)) return false
    var scale = (typeof root.displayScale === "number" && isFinite(root.displayScale) && root.displayScale > 0)
      ? root.displayScale : 1.5
    var pos = String(Math.round(root.displayX)) + "x" + String(Math.round(root.displayY))
    var lua = "hl.monitor({ output = \"" + root.displayName + "\", mode = \"preferred\", position = \"" + pos
      + "\", scale = " + String(scale) + ", transform = " + String(t) + " }); "
      + "hl.config({ input = { touchdevice = { output = \"" + root.displayName + "\", transform = " + String(t) + " } } })"
    root.rotationError = ""
    root.displayTransform = t
    root.rotateCommand = [root.hyprctlBin, "eval", lua]
    if (rotator.running) rotator.running = false
    rotator.running = true
    return true
  }
  function setRotationDegrees(degrees) {
    return root.applyDisplayTransform(Model.degreesToTransform(degrees), false)
  }
  function stepRotation(deltaDeg) {
    var cur = Model.transformToDegrees(root.displayTransform)
    return root.setRotationDegrees((cur + deltaDeg + 360) % 360)
  }
  function setAutoRotate(enabled) {
    var on = !!enabled
    root.autoRotate = on
    root.rotationError = ""
    if (on) {
      if (!sensorWatcher.running && root.sensorCommand.length > 0) sensorWatcher.running = true
    } else {
      if (sensorWatcher.running) sensorWatcher.signal(15)
    }
    return root.autoRotate
  }
  function acceptMonitors(text) {
    if (text.length > 65536) return
    try {
      var list = JSON.parse(text)
      if (!Array.isArray(list) || list.length === 0) return
      var chosen = null
      for (var i = 0; i < list.length; i++) {
        if (list[i] && list[i].name === "DSI-1") { chosen = list[i]; break }
      }
      if (!chosen) chosen = list[0]
      if (!chosen || typeof chosen.name !== "string") return
      root.displayName = chosen.name
      if (typeof chosen.transform === "number" && chosen.transform >= 0 && chosen.transform <= 3)
        root.displayTransform = chosen.transform
      if (typeof chosen.scale === "number" && isFinite(chosen.scale) && chosen.scale > 0)
        root.displayScale = chosen.scale
      if (typeof chosen.x === "number" && isFinite(chosen.x)) root.displayX = Math.round(chosen.x)
      if (typeof chosen.y === "number" && isFinite(chosen.y)) root.displayY = Math.round(chosen.y)
      root.displayAvailable = true
    } catch (error) {}
  }
  function handleSensorLine(line) {
    if (String(line || "").length > 512) return
    var parsed = Model.parseSensorLine(line)
    if (!parsed) return
    if (parsed.kind === "none") {
      root.accelAvailable = false
      root.autoRotate = false
      root.rotationError = "No accelerometer detected (iio-sensor-proxy)."
      if (sensorWatcher.running) sensorWatcher.signal(15)
      return
    }
    if (parsed.kind === "orientation") {
      root.accelAvailable = true
      root.rotationError = ""
      var target = Model.sensorOrientationToTransform(parsed.orientation)
      if (root.autoRotate && target >= 0 && target !== root.displayTransform)
        root.applyDisplayTransform(target, true)
    }
  }

  function pushPoint(list, value) {
    var next = (list || []).slice()
    if (typeof value === "number" && isFinite(value)) {
      next.push(value)
      if (next.length > root.maxHistory) next.shift()
    }
    return next
  }
  function tickPct(prev, curr) {
    if (!prev || !curr || prev.length < 2 || curr.length < 2) return null
    var dt = curr[0] - prev[0]
    var di = curr[1] - prev[1]
    if (dt <= 0) return null
    return Math.max(0, Math.min(100, Math.round((dt - di) * 1000 / dt) / 10))
  }
  function updateDerived(value, nowMs) {
    var nextMetrics = {cpuPct: root.metrics.cpuPct, clusterPct: Object.assign({}, root.metrics.clusterPct),
      rxBps: root.metrics.rxBps, txBps: root.metrics.txBps}
    var ticks = value.cpu_ticks
    if (ticks && Array.isArray(ticks.total)) {
      if (root.lastCpuTicks && Array.isArray(root.lastCpuTicks.total)) {
        var totalPct = root.tickPct(root.lastCpuTicks.total, ticks.total)
        if (totalPct !== null) nextMetrics.cpuPct = totalPct
        var prevCores = root.lastCpuTicks.cores || ({})
        var currCores = ticks.cores || ({})
        var clusters = {}
        for (var i = 0; i < (value.cpus || []).length; i++) {
          var cpu = value.cpus[i]
          var sumDt = 0
          var sumDi = 0
          for (var j = 0; j < (cpu.cpus || []).length; j++) {
            var cid = String(cpu.cpus[j])
            var p = prevCores[cid]
            var c = currCores[cid]
            if (p && c && c[0] > p[0]) {
              sumDt += (c[0] - p[0])
              sumDi += Math.max(0, c[1] - p[1])
            }
          }
          if (sumDt > 0) clusters[cpu.id] = Math.max(0, Math.min(100, Math.round((sumDt - sumDi) * 1000 / sumDt) / 10))
        }
        nextMetrics.clusterPct = clusters
      }
      root.lastCpuTicks = ticks
    }
    var net = value.network
    if (net && net.present && typeof net.rx_bytes === "number" && typeof net.tx_bytes === "number") {
      if (root.lastNetSample && root.lastNetSample.iface === net.interface && nowMs > root.lastNetSample.at) {
        var dtSec = (nowMs - root.lastNetSample.at) / 1000
        if (dtSec > 0.1 && net.rx_bytes >= root.lastNetSample.rx && net.tx_bytes >= root.lastNetSample.tx) {
          nextMetrics.rxBps = Math.round((net.rx_bytes - root.lastNetSample.rx) / dtSec)
          nextMetrics.txBps = Math.round((net.tx_bytes - root.lastNetSample.tx) / dtSec)
        }
      }
      root.lastNetSample = {iface: net.interface, rx: net.rx_bytes, tx: net.tx_bytes, at: nowMs}
    } else {
      nextMetrics.rxBps = null
      nextMetrics.txBps = null
      root.lastNetSample = null
    }
    root.metrics = nextMetrics

    var bat = value.battery || ({})
    var batW = (typeof bat.calculated_power_w === "number" && isFinite(bat.calculated_power_w))
      ? bat.calculated_power_w : ((typeof bat.power_w === "number" && isFinite(bat.power_w)) ? bat.power_w : null)
    var mem = value.memory || ({})
    var ramPct = (typeof mem.ram_used_mib === "number" && typeof mem.ram_total_mib === "number" && mem.ram_total_mib > 0)
      ? Math.round(mem.ram_used_mib * 1000 / mem.ram_total_mib) / 10 : null
    var gpuMhz = (value.gpus && value.gpus.length > 0) ? value.gpus[0].current_mhz : null
    root.history = {
      cpuC: root.pushPoint(root.history.cpuC, value.thermals?.cpu_c),
      gpuC: root.pushPoint(root.history.gpuC, value.thermals?.gpu_c),
      npuC: root.pushPoint(root.history.npuC, value.thermals?.npu_c),
      cpuPct: root.pushPoint(root.history.cpuPct, nextMetrics.cpuPct),
      fanRpm: root.pushPoint(root.history.fanRpm, value.fan?.rpm),
      fanPct: root.pushPoint(root.history.fanPct, value.fan?.duty_percent),
      batW: root.pushPoint(root.history.batW, batW),
      gpuMhz: root.pushPoint(root.history.gpuMhz, gpuMhz),
      ramPct: root.pushPoint(root.history.ramPct, ramPct),
      rxKbs: root.pushPoint(root.history.rxKbs, nextMetrics.rxBps !== null ? nextMetrics.rxBps / 1024 : null),
      txKbs: root.pushPoint(root.history.txKbs, nextMetrics.txBps !== null ? nextMetrics.txBps / 1024 : null)
    }
  }

  // Each child is read in chunks and killed once its output passes the limit,
  // so the shell process never holds more than outputLimit characters of it.
  readonly property int outputLimit: 65536
  function take(proc, chunk) {
    if (proc.over) return
    if (proc.out.length + chunk.length <= root.outputLimit) proc.out += chunk
    else { proc.over = true; proc.out = ""; proc.signal(9) }
  }

  function control(request) {
    if (root.controlling) return
    root.lightingFailed = false
    if (request.op === "restore") root.startupSuppressed = true
    request.token = root.sessionToken
    root.requestPayload = JSON.stringify(request)
    root.leaseTouchedAt = Date.now()
    root.controlError = ""
    writer.running = true
  }

  function refresh() {
    if (!reader.running && !bootstrap.running) {
      root.timedOut = false
      reader.running = true
      deadline.restart()
    }
  }
  function watch(client, active) {
    var next = root.readers.filter(function(item) { return item !== client })
    if (active) next.push(client)
    root.readers = next
    if (active) { root.refresh(); root.refreshDisplay() }
  }
  function accept(text) {
    if (text.length > 65536) {
      root.lastError = "Hardware response was too large."
      return
    }
    try {
      var value = JSON.parse(text)
      if (value.schema_version !== 1 || typeof value.supported !== "boolean"
          || !Array.isArray(value.cpus) || !Array.isArray(value.gpus)
          || !Array.isArray(value.thermals?.sensors)
          || !value.fan || !value.battery) throw new Error("schema")
      var nowMs = Date.now()
      root.snapshot = value
      root.sampledAt = nowMs
      root.lastError = ""
      if (value.supported) root.updateDerived(value, nowMs)
      if (root.startupManaged && !root.startupSuppressed && value.supported && value.controls?.available
          && !writer.running && !startup.running) {
        // A kernel thermal zone may own the fan (mainline Linux); power alone is then the restored state.
        if (!value.controls.owned || !value.controls.power_mode
            || (value.controls.fan_owner !== "kernel" && !value.controls.fan_mode)) {
          root.startupReady = false
          if (!value.controls.occupied && !value.controls.recovering) startup.running = true
        } else root.startupReady = true
      }
      if (root.lightingManaged && !root.startupSuppressed && root.startupReady && !root.controlling
          && !root.lightingFailed && value.lighting?.needs_sync) lightSync.running = true
    } catch (error) {
      root.lastError = "Hardware readings are unavailable."
    }
  }
  Timer {
    interval: (root.overlayMode !== "off" || root.windowOpen) ? 1000
      : ((root.startupManaged && !root.startupSuppressed && !root.startupReady)
        || root.controls?.owned || Date.now() - root.leaseTouchedAt < 15000 || root.readers.length ? 3000 : 15000)
    running: true
    repeat: true
    onTriggered: root.refresh()
  }
  Loader {
    id: overlayLoader
    active: root.overlayMode !== "off"
    source: active ? Qt.resolvedUrl("OverlayHud.qml") : ""
    onLoaded: if (item) item.service = root
  }
  Loader {
    id: windowLoader
    active: root.windowOpen
    source: active ? Qt.resolvedUrl("DashboardWindow.qml") : ""
    onLoaded: if (item) item.service = root
  }
  Process {
    id: bootstrap
    command: root.handoffCommand
    property string out: ""
    property bool over: false
    onStarted: { out = ""; over = false }
    stdout: SplitParser { splitMarker: ""; onRead: function(chunk) { root.take(bootstrap, chunk) } }
    onExited: {
      try {
        var value = JSON.parse(bootstrap.out)
        if (value.adopted && typeof value.token === "string" && /^[A-Za-z0-9_-]{20,100}$/.test(value.token))
          root.sessionToken = value.token
      } catch (error) {}
      root.refresh()
    }
  }
  Process {
    id: startup
    command: root.startupCommand
    property string out: ""
    property bool over: false
    onStarted: { out = ""; over = false }
    stdout: SplitParser { splitMarker: ""; onRead: function(chunk) { root.take(startup, chunk) } }
    onExited: {
      try {
        var result = JSON.parse(startup.out)
        root.startupReady = result.startup === "ready"
        root.controlError = result.error || (root.startupReady ? "" : "Waiting to restore saved power/fan settings")
        if (root.snapshot) root.snapshot = Object.assign({}, root.snapshot, {controls: result})
      } catch (error) { root.controlError = "Could not initialize power/fan settings" }
      if (root.startupReady) root.refresh()
    }
  }
  Process {
    id: lightSync
    command: root.lightingCommand
    property string out: ""
    property bool over: false
    onStarted: { out = ""; over = false }
    stdout: SplitParser { splitMarker: ""; onRead: function(chunk) { root.take(lightSync, chunk) } }
    onExited: function(code, status) {
      try {
        var result = JSON.parse(lightSync.out)
        root.lightingFailed = !!result.error
        root.controlError = result.error || ""
      } catch (error) { root.lightingFailed = true; root.controlError = "Could not restore LED settings" }
      if (code !== 0 || status !== 0) { root.lightingFailed = true; root.controlError = "LED synchronization failed" }
      root.refresh()
    }
  }
  Timer {
    id: deadline
    interval: 5000
    onTriggered: {
      root.lastError = "Hardware reader timed out."
      root.timedOut = true
      reader.signal(15)
    }
  }
  Process {
    id: writer
    command: root.controlCommand.concat(["--request", root.requestPayload])
    property string out: ""
    property bool over: false
    onStarted: { out = ""; over = false }
    stdout: SplitParser { splitMarker: ""; onRead: function(chunk) { root.take(writer, chunk) } }
    onExited: function(code, status) {
      try {
        if (writer.over) throw new Error("size")
        var result = JSON.parse(writer.out)
        root.controlError = result.error || result.preference_error || ""
        if (root.snapshot) root.snapshot = Object.assign({}, root.snapshot, {controls: result})
      } catch (error) { root.controlError = "Invalid response from hardware helper." }
      if (code !== 0 || status !== 0) root.controlError = "Hardware control request failed."
      root.refresh()
    }
  }
  Process {
    id: reader
    command: root.readerCommand
    property string out: ""
    property bool over: false
    onStarted: { out = ""; over = false }
    stdout: SplitParser { splitMarker: ""; onRead: function(chunk) { root.take(reader, chunk) } }
    onExited: function(code, status) {
      deadline.stop()
      if (reader.over) root.lastError = "Hardware response was too large."
      else if (!root.timedOut) root.accept(reader.out)
      if ((code !== 0 || status !== 0) && root.lastError === "")
        root.lastError = "Hardware reader stopped unexpectedly."
    }
  }
  Process {
    id: monitorReader
    command: root.monitorReadCommand
    property string out: ""
    property bool over: false
    onStarted: { out = ""; over = false }
    stdout: SplitParser { splitMarker: ""; onRead: function(chunk) { root.take(monitorReader, chunk) } }
    onExited: function(code, status) {
      if (!monitorReader.over && code === 0 && status === 0) root.acceptMonitors(monitorReader.out)
    }
  }
  Process {
    id: rotator
    command: root.rotateCommand
    property string out: ""
    property bool over: false
    onStarted: { out = ""; over = false }
    stdout: SplitParser { splitMarker: ""; onRead: function(chunk) { root.take(rotator, chunk) } }
    onExited: function(code, status) {
      if (code !== 0 || status !== 0 || rotator.out.indexOf("ok") === -1)
        root.rotationError = "Could not apply display rotation."
      else root.refreshDisplay()
    }
  }
  Process {
    id: sensorWatcher
    command: root.sensorCommand
    stdout: SplitParser { onRead: function(line) { root.handleSensorLine(line) } }
    onExited: function(code, status) {
      if (root.autoRotate) {
        root.autoRotate = false
        root.accelAvailable = false
        if (root.rotationError === "")
          root.rotationError = "Auto-rotate requires iio-sensor-proxy and an active accelerometer."
      }
    }
  }
  IpcHandler {
    target: "odin2-portal-hardware"
    function refresh(): void { root.refresh() }
    function status(): string {
      return JSON.stringify({supported: root.supported, access: root.snapshot?.access ?? "read-only",
        sampled: root.sampledAt > 0, stale: root.stale, busy: root.busy,
        error: root.lastError, controls_available: root.controls?.available === true,
        controls: root.controls, control_error: root.controlError, startup_ready: root.startupReady,
        lighting: root.lighting,
        overlay_mode: root.overlayMode, overlay_corner: root.overlayCorner, window_open: root.windowOpen,
        display: {name: root.displayName, available: root.displayAvailable, transform: root.displayTransform,
          degrees: Model.transformToDegrees(root.displayTransform), auto_rotate: root.autoRotate,
          accel_available: root.accelAvailable, error: root.rotationError},
        metrics: root.metrics,
        instance_epoch: root.instanceEpoch})
    }
    function rotate(action: string): string {
      var cmd = String(action || "").trim().toLowerCase()
      if (cmd === "0" || cmd === "landscape") root.setRotationDegrees(0)
      else if (cmd === "90" || cmd === "portrait") root.setRotationDegrees(90)
      else if (cmd === "180" || cmd === "landscape-flipped" || cmd === "flipped") root.setRotationDegrees(180)
      else if (cmd === "270" || cmd === "portrait-flipped") root.setRotationDegrees(270)
      else if (cmd === "cw") root.stepRotation(90)
      else if (cmd === "ccw") root.stepRotation(-90)
      else if (cmd === "auto" || cmd === "on") root.setAutoRotate(true)
      else if (cmd === "off" || cmd === "manual" || cmd === "lock") root.setAutoRotate(false)
      else if (cmd === "toggle-auto") root.setAutoRotate(!root.autoRotate)
      else return JSON.stringify({ok: false, error: "Expected 0, 90, 180, 270, cw, ccw, auto, off, or toggle-auto"})
      return JSON.stringify({ok: true, display: root.displayName, transform: root.displayTransform,
        degrees: Model.transformToDegrees(root.displayTransform), auto_rotate: root.autoRotate,
        accel_available: root.accelAvailable, error: root.rotationError})
    }
    function overlay(action: string): string {
      var cmd = String(action || "cycle").trim().toLowerCase()
      if (cmd === "toggle" || cmd === "cycle") return JSON.stringify({ok: true, mode: root.cycleOverlay(), corner: root.overlayCorner})
      if (cmd === "off" || cmd === "compact" || cmd === "full") {
        root.setOverlayMode(cmd)
        return JSON.stringify({ok: true, mode: root.overlayMode, corner: root.overlayCorner})
      }
      if (cmd === "top-left" || cmd === "top-right" || cmd === "bottom-left" || cmd === "bottom-right") {
        root.setOverlayCorner(cmd)
        return JSON.stringify({ok: true, mode: root.overlayMode, corner: root.overlayCorner})
      }
      return JSON.stringify({ok: false, error: "Expected off, compact, full, cycle, or corner name"})
    }
    function window(action: string): string {
      var cmd = String(action || "toggle").trim().toLowerCase()
      if (cmd === "toggle") return JSON.stringify({ok: true, open: root.toggleWindow()})
      if (cmd === "open") return JSON.stringify({ok: true, open: root.setWindowOpen(true)})
      if (cmd === "close") return JSON.stringify({ok: true, open: root.setWindowOpen(false)})
      return JSON.stringify({ok: false, error: "Expected toggle, open, or close"})
    }
    function control(request: string): void {
      try { root.control(JSON.parse(request)) }
      catch (error) { root.controlError = "Invalid hardware control request." }
    }
    function inspect(): string {
      var result = root.panelRoot ? root.panelRoot.inspect() : {schema_version: 1, panel: "hardware", open: false, error: "Panel is not loaded"}
      result.sampled_at = root.sampledAt
      result.stale = root.stale
      result.error = result.error || root.lastError || root.controlError
      result.controls = root.controls
      return JSON.stringify(result)
    }
    function navigate(request: string): string {
      try {
        if (request.length > 2048) return JSON.stringify({error: "Navigation request too large"})
        return JSON.stringify(root.panelRoot ? root.panelRoot.navigate(JSON.parse(request)) : {error: "Panel is not loaded"})
      } catch (error) { return JSON.stringify({error: "Invalid navigation request"}) }
    }
  }
  Component.onCompleted: { if (startupManaged && handoffManaged) bootstrap.running = true; else refresh(); refreshDisplay() }
}
