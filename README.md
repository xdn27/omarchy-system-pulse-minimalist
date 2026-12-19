# System Pulse Minimalist

A minimalist Omarchy bar widget that shows CPU, memory, GPU and CPU temperature at a glance, updated every two seconds.

![System Pulse Minimalist](preview.png)

```
󰻠 12%  󰍛 23%  󰢮 34%  󰔏 63°
```

- **CPU** usage, **memory** usage, **GPU** busy percentage (AMD `amdgpu`) and **CPU temperature** (`k10temp`, `zenpower` or Intel `coretemp`).
- Parts it cannot read (no AMD GPU, no temperature sensor) are simply left out.
- Turns the urgent color when the CPU reaches 90 °C or memory is 90% used.
- Works in horizontal and vertical bars.
- English and Indonesian strings; follows the Omarchy language setting live.

## Clicks

- **Left click** opens a details card: total CPU and thread count, **usage and frequency per core**, CPU temperature, memory, swap, GPU usage and temperature, load average and uptime.
- **Right click** switches between the normal view and a **compact view** that shows CPU usage only. The choice is remembered in `~/.local/state/omarchy-system-pulse-minimalist/mode`.

No settings, no network requests, no extra packages: a small Python 3 standard-library script reads `/proc` and `/sys`.

## Requirements

- Omarchy with the Quickshell-based shell (plugin `schemaVersion` 1)
- `/usr/bin/python3` (preinstalled on Omarchy)

## Install

```bash
omarchy plugin add https://github.com/xdn27/omarchy-system-pulse-minimalist.git --enable
```

It lands in the right section of the bar by default. Move it from the bar settings, or with `omarchy bar move xdn27.system-pulse-minimalist`.

## Update

```bash
omarchy plugin update xdn27.system-pulse-minimalist
```

## Remove

```bash
omarchy plugin remove xdn27.system-pulse-minimalist
```

## License

MIT
