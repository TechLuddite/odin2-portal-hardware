.pragma library

function format(value, unit, digits) {
  if (typeof value !== "number" || !isFinite(value)) return "—"
  return value.toFixed(digits === undefined ? 0 : digits) + (unit || "")
}

function governor(value) {
  return {performance: "Performance", powersave: "Power saver", schedutil: "Schedutil",
    ondemand: "On demand", simple_ondemand: "On demand", userspace: "Userspace"}[value] || value || "—"
}

function temperature(snapshot) {
  var values = [snapshot?.thermals?.cpu_c, snapshot?.thermals?.gpu_c, snapshot?.thermals?.npu_c]
    .filter(function(v) { return typeof v === "number" && isFinite(v) })
  return values.length ? Math.max.apply(Math, values) : null
}


function mhz(value) { return format(value, " MHz", value % 1 ? 1 : 0) }
function range(minimum, maximum) { return mhz(minimum) + " – " + mhz(maximum) }
function ceiling(value, unit) {
  if (value === null || value === undefined) return "—"
  return unit === "GHz" ? (value / 1000).toFixed(2) : String(Math.round(value))
}
// One row per level: CPU cluster ceilings in GHz, then the GPU ceiling in MHz.
// Levels leave UFS storage alone, so its column shows the live ceiling.
function presetTable(presets, storage) {
  var labels = {saver: "Save", balanced: "Balanced", performance: "Full"}
  var ufs = (storage || [])[0]
  return (presets || []).map(function(plan) {
    return {mode: plan.mode, label: labels[plan.mode] || plan.mode,
      cells: (plan.cpus || []).map(function(cpu) { return ceiling(cpu.maximum_mhz, "GHz") })
        .concat([ceiling(plan.gpu_maximum_mhz, "MHz")])
        .concat(ufs ? [ceiling(ufs.maximum_mhz, "MHz")] : [])}
  })
}
function presetColumns(presets, storage) {
  var first = (presets || [])[0]
  return ["Level"].concat((first?.cpus || []).map(function(cpu) {
    var ids = cpu.cpus || []
    return "CPU " + (ids.length > 1 ? ids[0] + "–" + ids[ids.length - 1] : ids[0])
  })).concat(["GPU"]).concat((storage || []).length ? ["UFS"] : [])
}
function liveClocks(snapshot) {
  var lines = []
  for (var cpu of snapshot?.cpus || [])
    lines.push("CPU " + (cpu.cpus || []).join(", ") + ": " + governor(cpu.governor) + " · " + mhz(cpu.current_mhz))
  for (var gpu of snapshot?.gpus || []) lines.push("GPU: " + governor(gpu.governor) + " · " + mhz(gpu.current_mhz))
  for (var storage of snapshot?.storage || []) lines.push("UFS: " + governor(storage.governor) + " · " + mhz(storage.current_mhz))
  return lines.join("\n")
}

function batteryPower(battery) {
  if (!battery) return null
  if (typeof battery.calculated_power_w === "number" && isFinite(battery.calculated_power_w))
    return battery.calculated_power_w
  if (typeof battery.power_w === "number" && isFinite(battery.power_w))
    return battery.power_w
  return null
}

function gib(mibValue, digits) {
  if (typeof mibValue !== "number" || !isFinite(mibValue)) return "—"
  return (mibValue / 1024).toFixed(digits === undefined ? 1 : digits) + " GiB"
}

function mib(mibValue) {
  if (typeof mibValue !== "number" || !isFinite(mibValue)) return "—"
  return Math.round(mibValue) + " MiB"
}

function ghz(mhzValue) {
  if (typeof mhzValue !== "number" || !isFinite(mhzValue)) return "—"
  return mhzValue >= 1000 ? (mhzValue / 1000).toFixed(2) + " GHz" : Math.round(mhzValue) + " MHz"
}

function rate(bytesPerSec) {
  if (typeof bytesPerSec !== "number" || !isFinite(bytesPerSec) || bytesPerSec < 0) return "—"
  if (bytesPerSec >= 1024 * 1024) return (bytesPerSec / (1024 * 1024)).toFixed(1) + " MB/s"
  if (bytesPerSec >= 1024) return Math.round(bytesPerSec / 1024) + " KB/s"
  return Math.round(bytesPerSec) + " B/s"
}

function clusterShort(cpu) {
  if (!cpu) return "CPU"
  if (cpu.id === "policy0") return "A510"
  if (cpu.id === "policy3") return "Big"
  if (cpu.id === "policy7") return "Prime"
  return "CPU " + (cpu.cpus || []).join(",")
}

function clusterClockLine(snapshot) {
  return (snapshot?.cpus || []).map(function(c) {
    var v = typeof c.current_mhz === "number" && isFinite(c.current_mhz)
      ? (c.current_mhz >= 1000 ? (c.current_mhz / 1000).toFixed(2) + "G" : Math.round(c.current_mhz) + "M")
      : "—"
    return clusterShort(c) + " " + v
  }).join(" · ")
}

function clusterTitle(cpu) {
  if (!cpu) return "CPU"
  var ids = (cpu.cpus || []).join(", ")
  if (cpu.id === "policy0") return "EFFICIENCY · CPUS " + ids
  if (cpu.id === "policy3") return "PERFORMANCE · CPUS " + ids
  if (cpu.id === "policy7") return "PRIME · CPU " + ids
  return "CPUS " + ids
}

function sortedSensors(snapshot) {
  var list = (snapshot?.thermals?.sensors || []).slice()
  list.sort(function(a, b) {
    var av = typeof a.temperature_c === "number" ? a.temperature_c : -999
    var bv = typeof b.temperature_c === "number" ? b.temperature_c : -999
    return bv - av
  })
  return list
}

function thermalLevel(tempC) {
  if (typeof tempC !== "number" || !isFinite(tempC)) return "none"
  if (tempC >= 85) return "hot"
  if (tempC >= 70) return "warm"
  return "cool"
}

function shortModelName(name) {
  if (!name) return ""
  var text = String(name)
  var slash = text.lastIndexOf("/")
  if (slash >= 0) text = text.slice(slash + 1)
  return text.length > 26 ? text.slice(0, 25) + "…" : text
}

function npuStatusLabel(npu) {
  if (!npu || !npu.present) return "Off"
  var count = typeof npu.active_clients === "number" ? npu.active_clients : (Array.isArray(npu.clients) ? npu.clients.length : 0)
  if (count > 1) return count + " active"
  if (count === 1) return "Active"
  if (npu.cdsp_state === "running" && npu.fastrpc_ready) return "Ready"
  if (npu.cdsp_state === "running") return "Running"
  return npu.cdsp_state || "Off"
}

function npuDetailLine(npu) {
  if (!npu || !npu.present) return "—"
  var clients = Array.isArray(npu.clients) ? npu.clients : []
  if (clients.length > 0) {
    var first = shortModelName(clients[0])
    return "Hexagon v73 · " + first + (clients.length > 1 ? " +" + (clients.length - 1) : "")
  }
  if (npu.fastrpc_ready && npu.dma_heap_ready) return "Hexagon v73 · FastRPC + DMA-heap"
  if (npu.fastrpc_ready) return "Hexagon v73 · FastRPC ready"
  return "Hexagon v73 · CDSP " + (npu.cdsp_state || "offline")
}

function ringSummary(rings, prefix) {
  var first = rings?.[prefix + "1"]
  if (!first) return "—"
  for (var i = 2; i <= 4; i++) {
    var next = rings[prefix + i]
    if (!next || JSON.stringify(next) !== JSON.stringify(first)) return "Mixed groups"
  }
  if (first.brightness === 0) return "Off"
  var c = first.channels
  var hex = [c.red, c.green, c.blue].map(function(value) { return value.toString(16).padStart(2, "0") }).join("")
  return "#" + hex + " · " + Math.round(first.brightness / 255 * 100) + "%"
}

// Portal DSI-1 is a native portrait panel mounted 90 deg CCW (Hyprland transform 1 = normal landscape).
function transformToDegrees(transform) {
  var t = Number(transform)
  if (t === 1) return 0
  if (t === 0) return 90
  if (t === 3) return 180
  if (t === 2) return 270
  return 0
}

function degreesToTransform(degrees) {
  var d = ((Number(degrees) % 360) + 360) % 360
  if (d === 0) return 1
  if (d === 90) return 0
  if (d === 180) return 3
  if (d === 270) return 2
  return 1
}

function rotationLabel(transform) {
  var d = transformToDegrees(transform)
  if (d === 0) return "Landscape (0°)"
  if (d === 90) return "Portrait (90°)"
  if (d === 180) return "Flipped (180°)"
  if (d === 270) return "Portrait (270°)"
  return "Landscape (0°)"
}

function sensorOrientationToTransform(orientation) {
  var key = String(orientation || "").trim().toLowerCase()
  if (key === "normal") return 1
  if (key === "right-up") return 0
  if (key === "bottom-up") return 3
  if (key === "left-up") return 2
  return -1
}

function parseSensorLine(line) {
  var text = String(line || "").trim()
  if (text.indexOf("No accelerometer") !== -1) return {kind: "none"}
  var hasMatch = text.match(/Has accelerometer\s*\(orientation:\s*([a-z-]+)\)/i)
  if (hasMatch) return {kind: "orientation", orientation: hasMatch[1].toLowerCase()}
  var chgMatch = text.match(/Accelerometer orientation changed:\s*([a-z-]+)/i)
  if (chgMatch) return {kind: "orientation", orientation: chgMatch[1].toLowerCase()}
  return null
}

function inferenceSummary(snapshot) {
  var inf = snapshot?.inference
  if (!inf) return {active: false, label: "Standby", detail: "Router idle"}
  if (inf.loading && inf.loading.length > 0)
    return {active: true, label: "Loading", detail: shortModelName(inf.loading[0])}
  if (inf.loaded && inf.loaded.length > 0)
    return {active: true, label: shortModelName(inf.loaded[0]), detail: inf.loaded.length > 1 ? "+" + (inf.loaded.length - 1) + " more" : (inf.source || "Active")}
  if (inf.router_up)
    return {active: false, label: "Router ready", detail: (inf.router_count || 0) + " presets"}
  return {active: false, label: "Idle", detail: "No server"}
}
