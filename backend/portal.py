"""Portal telemetry. No sysfs writes, subprocesses, settings or root service.

CPUFreq frequencies are kHz; devfreq frequencies are Hz; thermal-zone and
hwmon temperatures are milli-Celsius; power-supply temperature is deci-Celsius.
Missing or malformed values stay None, distinct from a real zero reading.
"""
from __future__ import annotations

from datetime import datetime, timezone
import math
import os
from pathlib import Path
import re

MODEL = "AYN Odin 2 Portal"
SCHEMA_VERSION = 1


class Portal:
    def __init__(self, sys_root: Path = Path("/sys"), proc_root: Path | None = None, dev_root: Path | None = None):
        self.root = Path(sys_root)
        native = self.root == Path("/sys")
        self.proc_root = Path(proc_root) if proc_root is not None else (Path("/proc") if native else None)
        self.dev_root = Path(dev_root) if dev_root is not None else (Path("/dev") if native else None)

    @staticmethod
    def text(path: Path) -> str | None:
        try:
            with path.open(encoding="utf-8") as stream:
                value = stream.read(4097)
            return value.rstrip("\0\r\n ") if len(value) <= 4096 else None
        except (OSError, UnicodeError):
            return None

    @classmethod
    def number(cls, path: Path, divisor: float = 1) -> float | None:
        try:
            value = float(cls.text(path)) / divisor
            return value if math.isfinite(value) else None
        except (TypeError, ValueError, OverflowError):
            return None

    @classmethod
    def steps(cls, path: Path, divisor: float) -> list[float]:
        values = []
        for part in (cls.text(path) or "").split():
            try:
                value = int(part) / divisor
                if value > 0:
                    values.append(value)
            except (ValueError, OverflowError):
                continue
        return sorted(set(values))

    def cpus(self) -> list[dict]:
        result = []
        paths = self.root.joinpath("devices/system/cpu/cpufreq").glob("policy*")
        for path in sorted(paths, key=lambda p: int(p.name[6:]) if p.name[6:].isdigit() else 9999):
            if not re.fullmatch(r"policy\d+", path.name):
                continue
            result.append({
                "id": path.name,
                "cpus": (self.text(path / "affected_cpus") or "").split(),
                "driver": self.text(path / "scaling_driver"),
                "governor": self.text(path / "scaling_governor"),
                "governors": (self.text(path / "scaling_available_governors") or "").split(),
                "current_mhz": self.number(path / "scaling_cur_freq", 1000),
                "minimum_mhz": self.number(path / "scaling_min_freq", 1000),
                "maximum_mhz": self.number(path / "scaling_max_freq", 1000),
                "hardware_maximum_mhz": self.number(path / "cpuinfo_max_freq", 1000),
                "available_mhz": self.steps(path / "scaling_available_frequencies", 1000),
            })
        return result

    def gpus(self) -> list[dict]:
        result = []
        for path in sorted(self.root.joinpath("class/devfreq").glob("*")):
            if not path.name.endswith(".gpu") or not (path / "governor").is_file():
                continue
            result.append({
                "id": path.name,
                "governor": self.text(path / "governor"),
                "governors": (self.text(path / "available_governors") or "").split(),
                "current_mhz": self.number(path / "cur_freq", 1_000_000),
                "minimum_mhz": self.number(path / "min_freq", 1_000_000),
                "maximum_mhz": self.number(path / "max_freq", 1_000_000),
                "available_mhz": self.steps(path / "available_frequencies", 1_000_000),
            })
        return result

    def storage(self) -> list[dict]:
        result = []
        for path in sorted(self.root.joinpath("class/devfreq").glob("*.ufshc")):
            result.append({"id": path.name, "governor": self.text(path / "governor"),
                "governors": (self.text(path / "available_governors") or "").split(),
                "current_mhz": self.number(path / "cur_freq", 1_000_000),
                "minimum_mhz": self.number(path / "min_freq", 1_000_000),
                "maximum_mhz": self.number(path / "max_freq", 1_000_000),
                "available_mhz": self.steps(path / "available_frequencies", 1_000_000)})
        return result

    @staticmethod
    def power_presets(cpus, gpus):
        # Use the actual command planner; generating this preview has no engine,
        # journal, socket, sysfs writes, or dependency on the selected UI mode.
        from .controls import plan_power
        domains = {}
        for cpu in cpus:
            if cpu['available_mhz']:
                domains[cpu['id']] = {'steps': [round(v * 1000) for v in cpu['available_mhz']]}
        if gpus and gpus[0]['available_mhz']:
            domains['gpu'] = {'steps': [round(v * 1_000_000) for v in gpus[0]['available_mhz']]}
        result = []
        for mode in ('saver', 'balanced', 'performance'):
            commands = dict(plan_power(domains, mode))
            rows = []
            for cpu in cpus:
                key = cpu['id']
                rows.append({'id': key, 'cpus': cpu['cpus'],
                    'minimum_mhz': commands.get(key + '.min', 0) / 1000 if key + '.min' in commands else None,
                    'maximum_mhz': commands.get(key + '.max', 0) / 1000 if key + '.max' in commands else None,
                    'governor': commands.get(key + '.governor'),
                    'behavior': 'requests-ceiling' if mode == 'performance' else 'stepped-scaling',
                    'minimum_equals_maximum': commands.get(key + '.min') == commands.get(key + '.max') if key + '.min' in commands else None})
            result.append({'mode': mode, 'cpus': rows,
                'gpu_maximum_mhz': commands['gpu.max'] / 1_000_000 if 'gpu.max' in commands else None,
                'gpu_governor': 'unchanged', 'gpu_minimum': 'unchanged',
                'storage': 'unchanged', 'fan': 'unchanged', 'rgb': 'unchanged'})
        return result

    def fan(self) -> dict:
        matches = [p for p in sorted(self.root.joinpath("class/hwmon").glob("hwmon*"))
                   if self.text(p / "name") == "pwmfan"]
        if len(matches) != 1:
            return {"present": False, "reason": "ambiguous" if matches else "not-detected"}
        path = matches[0]
        pwm = self.number(path / "pwm1")
        if pwm is not None and not 0 <= pwm <= 255:
            pwm = None
        rpm = self.number(path / "fan1_input")
        return {"present": True, "driver": "pwmfan", "pwm": pwm,
                "duty_percent": round(pwm / 255 * 100, 1) if pwm is not None else None,
                "rpm": rpm if rpm is not None and rpm >= 0 else None,
                "enable_mode": self.number(path / "pwm1_enable")}

    def thermals(self) -> dict:
        sensors = []
        for path in sorted(self.root.joinpath("class/thermal").glob("thermal_zone*")):
            name = self.text(path / "type")
            value = self.number(path / "temp", 1000)
            if not name or value is None or not -40 <= value <= 180:
                continue
            group = "cpu" if re.match(r"cpu(?:ss|\d)", name) else (
                "gpu" if name.startswith(("gpuss", "gpu")) else (
                    "npu" if name.startswith(("cdsp", "nsp")) else (
                        "battery" if name == "battery" else "other")))
            sensors.append({"name": name, "group": group, "temperature_c": value})
        def hottest(group: str) -> float | None:
            return max((s["temperature_c"] for s in sensors if s["group"] == group), default=None)
        return {"cpu_c": hottest("cpu"), "gpu_c": hottest("gpu"), "npu_c": hottest("npu"),
                "battery_c": hottest("battery"), "sensors": sensors}

    def battery(self) -> dict:
        matches = [p for p in sorted(self.root.joinpath("class/power_supply").glob("*"))
                   if self.text(p / "type") == "Battery"]
        if len(matches) != 1:
            return {"present": False, "reason": "ambiguous" if matches else "not-detected"}
        path = matches[0]
        capacity = self.number(path / "capacity")
        current_a = self.number(path / "current_now", 1_000_000)
        voltage_v = self.number(path / "voltage_now", 1_000_000)
        calculated_w = round(abs(current_a * voltage_v), 2) if (
            current_a is not None and voltage_v is not None and math.isfinite(current_a * voltage_v)
        ) else None
        return {"present": True, "status": self.text(path / "status"),
                "capacity_percent": capacity if capacity is not None and 0 <= capacity <= 100 else None,
                "power_w": self.number(path / "power_now", 1_000_000),
                "calculated_power_w": calculated_w,
                "current_a": current_a,
                "voltage_v": voltage_v,
                "temperature_c": self.number(path / "temp", 10),
                "charge_limits_exposed": (path / "charge_control_end_threshold").exists(),
                "charge_limits_verified": False}

    def memory(self) -> dict:
        info = {}
        if self.proc_root is not None:
            raw = self.text(self.proc_root / "meminfo") or ""
            for line in raw.splitlines():
                parts = line.split()
                if len(parts) >= 2 and parts[0].endswith(":"):
                    try:
                        info[parts[0][:-1]] = int(parts[1]) / 1024.0
                    except ValueError:
                        continue
        total = round(info["MemTotal"], 1) if "MemTotal" in info else None
        avail = round(info["MemAvailable"], 1) if "MemAvailable" in info else None
        used = round(max(0.0, total - avail), 1) if (total is not None and avail is not None) else None
        swap_total = round(info["SwapTotal"], 1) if "SwapTotal" in info else None
        swap_free = round(info["SwapFree"], 1) if "SwapFree" in info else None
        swap_used = round(max(0.0, swap_total - swap_free), 1) if (swap_total is not None and swap_free is not None) else None
        cma_total = round(info["CmaTotal"], 1) if "CmaTotal" in info else None
        cma_free = round(info["CmaFree"], 1) if "CmaFree" in info else None
        zram_path = self.root / "block/zram0"
        zram_disk = self.number(zram_path / "disksize", 1024 * 1024)
        zram_orig = zram_compr = zram_mem = zram_ratio = None
        mm_stat = (self.text(zram_path / "mm_stat") or "").split()
        if len(mm_stat) >= 3:
            try:
                orig_b, compr_b, mem_b = int(mm_stat[0]), int(mm_stat[1]), int(mm_stat[2])
                zram_orig = round(orig_b / (1024 * 1024), 1)
                zram_compr = round(compr_b / (1024 * 1024), 1)
                zram_mem = round(mem_b / (1024 * 1024), 1)
                zram_ratio = round(orig_b / compr_b, 2) if compr_b > 0 else None
            except (ValueError, ZeroDivisionError):
                pass
        return {
            "ram_total_mib": total,
            "ram_used_mib": used,
            "ram_avail_mib": avail,
            "swap_total_mib": swap_total,
            "swap_used_mib": swap_used,
            "cma_total_mib": cma_total,
            "cma_free_mib": cma_free,
            "zram_disk_mib": round(zram_disk, 1) if zram_disk is not None else None,
            "zram_orig_mib": zram_orig,
            "zram_compr_mib": zram_compr,
            "zram_mem_mib": zram_mem,
            "zram_ratio": zram_ratio,
        }

    def cpu_ticks(self) -> dict:
        if self.proc_root is None:
            return {"total": None, "cores": {}}
        raw = self.text(self.proc_root / "stat") or ""
        total = None
        cores = {}
        for line in raw.splitlines():
            if not line.startswith("cpu"):
                break
            parts = line.split()
            if len(parts) < 5:
                continue
            try:
                nums = [int(v) for v in parts[1:9]]
            except ValueError:
                continue
            idle = nums[3] + (nums[4] if len(nums) > 4 else 0)
            pair = [sum(nums), idle]
            if parts[0] == "cpu":
                total = pair
            elif parts[0][3:].isdigit():
                cores[parts[0][3:]] = pair
        return {"total": total, "cores": cores}

    def _fastrpc_clients(self) -> list[str]:
        if self.proc_root is None:
            return []
        names: set[str] = set()
        try:
            entries = list(os.scandir(self.proc_root))
        except OSError:
            return []
        for entry in entries:
            if not entry.name.isdigit():
                continue
            proc_dir = Path(entry.path)
            try:
                with os.scandir(proc_dir / "fd") as fds:
                    hit = False
                    for fd in fds:
                        try:
                            target = os.readlink(fd.path)
                        except OSError:
                            continue
                        if target == "/dev/fastrpc-cdsp" or target.endswith("/fastrpc-cdsp"):
                            hit = True
                            break
            except OSError:
                continue
            if not hit:
                continue
            name = None
            raw_cmd = self.text(proc_dir / "cmdline")
            if raw_cmd:
                arg0 = raw_cmd.split("\0", 1)[0].strip()
                if arg0:
                    name = Path(arg0).name
            if not name:
                name = self.text(proc_dir / "comm")
            if name:
                names.add(name[:48])
                if len(names) >= 8:
                    break
        return sorted(names)

    def npu(self, thermals: dict) -> dict:
        cdsp_state = None
        for path in sorted(self.root.joinpath("class/remoteproc").glob("remoteproc*")):
            if self.text(path / "name") == "cdsp":
                cdsp_state = self.text(path / "state")
                break
        fastrpc = bool(self.dev_root is not None and (self.dev_root / "fastrpc-cdsp").exists())
        dma_heap = bool(self.dev_root is not None and (self.dev_root / "dma_heap/system").exists())
        clients = self._fastrpc_clients() if fastrpc else []
        return {
            "present": cdsp_state is not None or fastrpc,
            "cdsp_state": cdsp_state,
            "fastrpc_ready": fastrpc,
            "dma_heap_ready": dma_heap,
            "temp_c": thermals.get("npu_c"),
            "clients": clients,
            "active_clients": len(clients),
        }

    def network(self) -> dict:
        skip_prefixes = ("lo", "tailscale", "zt", "docker", "br-", "veth", "virbr", "wg")
        candidates = []
        for path in sorted(self.root.joinpath("class/net").glob("*")):
            name = path.name
            if name == "lo" or any(name.startswith(p) for p in skip_prefixes):
                continue
            state = self.text(path / "operstate") or "unknown"
            rx = self.number(path / "statistics/rx_bytes")
            tx = self.number(path / "statistics/tx_bytes")
            priority = (0 if state == "up" else 1, 0 if name.startswith("wl") else (1 if name.startswith(("en", "eth", "usb")) else 2), name)
            candidates.append((priority, {"present": True, "interface": name, "state": state,
                                          "rx_bytes": int(rx) if rx is not None and rx >= 0 else None,
                                          "tx_bytes": int(tx) if tx is not None and tx >= 0 else None}))
        if not candidates:
            return {"present": False, "interface": None, "state": None, "rx_bytes": None, "tx_bytes": None}
        candidates.sort(key=lambda item: item[0])
        return candidates[0][1]

    def snapshot(self) -> dict:
        model = self.text(self.root / "firmware/devicetree/base/model")
        supported = model == MODEL
        result = {"schema_version": SCHEMA_VERSION,
                  "sampled_at": datetime.now(timezone.utc).isoformat(),
                  "supported": supported, "model": model,
                  "access": "read-only", "controls_available": False,
                  "cpus": [], "gpus": [], "storage": [], "power_presets": [], "fan": {"present": False},
                  "thermals": {"cpu_c": None, "gpu_c": None, "npu_c": None, "battery_c": None, "sensors": []},
                  "battery": {"present": False},
                  "memory": {}, "cpu_ticks": {"total": None, "cores": {}},
                  "npu": {"present": False}, "network": {"present": False}}
        if not supported:
            result["reason"] = "This plugin currently supports the AYN Odin 2 Portal."
            return result
        cpus, gpus = self.cpus(), self.gpus()
        thermals = self.thermals()
        result.update(cpus=cpus, gpus=gpus, storage=self.storage(),
                      power_presets=self.power_presets(cpus, gpus), fan=self.fan(),
                      thermals=thermals, battery=self.battery(),
                      memory=self.memory(), cpu_ticks=self.cpu_ticks(),
                      npu=self.npu(thermals), network=self.network())
        return result
