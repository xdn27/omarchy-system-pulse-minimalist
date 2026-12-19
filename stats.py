"""Print one JSON line of system stats every interval seconds: CPU (total and per core), memory, temps, GPU, load."""

import json
import os
import sys
import time
from pathlib import Path


def cpu_times():
    """Return {"cpu": [...], "cpu0": [...], ...} of jiffy counters from /proc/stat."""
    result = {}
    with open("/proc/stat") as f:
        for line in f:
            if not line.startswith("cpu"):
                break
            name, *parts = line.split()
            # user nice system idle iowait irq softirq steal (guest is already in user)
            result[name] = [int(v) for v in parts[:8]]
    return result


def cpu_usage(old, new):
    """Busy percent between two counter lists (idle + iowait count as idle)."""
    delta = [max(n - o, 0) for n, o in zip(new, old)]
    idle = delta[3] + delta[4]
    return max(0.0, min(100.0, 100.0 * (1 - idle / max(sum(delta), 1))))


def frequency(name):
    """Current MHz of a core (cpuN), or None without cpufreq."""
    value = read_int(f"/sys/devices/system/cpu/{name}/cpufreq/scaling_cur_freq")
    return value / 1000 if value is not None else None


def memory():
    info = {}
    with open("/proc/meminfo") as f:
        for line in f:
            key, _, rest = line.partition(":")
            info[key] = int(rest.split()[0]) * 1024
    total = info.get("MemTotal", 0)
    available = info.get("MemAvailable", 0)
    swap_total = info.get("SwapTotal", 0)
    swap_used = swap_total - info.get("SwapFree", 0)
    return total, total - available, swap_total, swap_used


def read_int(path):
    try:
        return int(Path(path).read_text().strip())
    except (OSError, ValueError):
        return None


def sensors():
    """Return (cpu_temp, gpu_temp) from hwmon; None where absent."""
    cpu_temp = gpu_temp = None
    for hw in Path("/sys/class/hwmon").glob("hwmon*"):
        try:
            name = (hw / "name").read_text().strip()
        except OSError:
            continue
        if name in ("k10temp", "coretemp", "zenpower") and cpu_temp is None:
            # Tctl/Tdie on AMD, "Package id 0" on Intel; fall back to temp1.
            best = None
            for label in sorted(hw.glob("temp*_label")):
                try:
                    text = label.read_text().strip()
                except OSError:
                    continue
                if text in ("Tctl", "Tdie", "Package id 0"):
                    best = label.with_name(label.name.replace("_label", "_input"))
                    break
            value = read_int(best or hw / "temp1_input")
            if value is not None:
                cpu_temp = value / 1000
        elif name == "amdgpu":
            value = read_int(hw / "temp1_input")
            if value is not None:
                gpu_temp = value / 1000
    return cpu_temp, gpu_temp


def gpu_busy():
    for path in sorted(Path("/sys/class/drm").glob("card*/device/gpu_busy_percent")):
        value = read_int(path)
        if value is not None:
            return value
    return None


def main():
    interval = float(sys.argv[1]) if len(sys.argv) > 1 else 2.0
    times0 = cpu_times()
    cpus = os.cpu_count() or 1
    while True:
        time.sleep(interval)
        times1 = cpu_times()
        core_names = sorted((n for n in times1 if n != "cpu" and n in times0), key=lambda n: int(n[3:]))
        cores = [{"usage": cpu_usage(times0[n], times1[n]), "freq": frequency(n)} for n in core_names]
        cpu = cpu_usage(times0["cpu"], times1["cpu"])
        times0 = times1
        mem_total, mem_used, swap_total, swap_used = memory()
        cpu_temp, gpu_temp = sensors()
        load = os.getloadavg()
        with open("/proc/uptime") as f:
            uptime = float(f.read().split()[0])
        print(json.dumps({
            "cpu": cpu,
            "cpus": cpus,
            "cores": cores,
            "memTotal": mem_total,
            "memUsed": mem_used,
            "swapTotal": swap_total,
            "swapUsed": swap_used,
            "cpuTemp": cpu_temp,
            "gpuTemp": gpu_temp,
            "gpu": gpu_busy(),
            "load": list(load),
            "uptime": uptime,
        }), flush=True)


if __name__ == "__main__":
    try:
        main()
    except (BrokenPipeError, KeyboardInterrupt):
        pass
