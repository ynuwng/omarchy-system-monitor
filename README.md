# Omarchy System Monitor

A live system readout for the [Omarchy](https://omarchy.org) bar: CPU, memory,
temperature, fan speed, and network throughput. Each figure turns yellow or red
as it climbs.

![System monitor in the Omarchy bar](docs/screenshot.png)

```
󰍛 3%  󰘚 36%  󰔏 69°C  󰈐 5031  󰇚  3K 󰕒  2K
```

## Features

- **CPU usage**, from `/proc/stat` deltas (guest time is not double-counted, and iowait jitter is ignored)
- **Memory usage**, as used / total GiB
- **Temperature**, the hotter of CPU and GPU. It reads Intel `coretemp`, AMD `k10temp` / `zenpower` (Tdie in preference to Tctl), and `amdgpu` / `nouveau` / `radeon`
- **Fan speed**, from any hwmon fan, including the `applesmc` fans on Intel and T2 Macs. When the fan reports a max speed, the color is based on percent of max
- **Network speed**, down / up across all physical interfaces. Loopback, Docker, Tailscale, WireGuard, and similar virtual interfaces are left out so traffic isn't counted twice
- **Colors follow load**: the bar foreground normally, then the theme's `yellow` and `red` from the current Omarchy theme. Colors update when you switch themes
- **Battery-friendly**: a suspended discrete GPU is never woken just to read its sensors
- **Tolerates broken sensors**: if one sensor can't be read, the others still come through

## Interactions

| Action | Effect |
|---|---|
| Hover | Detailed tooltip: memory in GiB, CPU and GPU temperatures, every fan with % of max, exact KB/s or MB/s |
| Left click | Opens `btop` (or focuses an open one) |
| Right click | Toggles compact mode (CPU and temperature only) |

## Requirements

- Omarchy with the Quickshell-based `omarchy-shell` bar
- `bash`, `awk`, and `btop` (all shipped with Omarchy)
- A Nerd Font in the bar, which Omarchy uses by default

## Install

```bash
omarchy plugin add https://github.com/ynuwng/omarchy-system-monitor.git --enable
```

You'll be asked which bar section to put it in. To move it later:

```bash
omarchy bar move ynuwng.system-monitor --section right
```

Update with `omarchy plugin update ynuwng.system-monitor`. Remove with
`omarchy plugin remove ynuwng.system-monitor`.

### Optional: give btop a bigger window

A left click opens btop under the app id `TUI.btop`. Without a window rule,
Hyprland tiles that window like a normal terminal. To have it float at a size
where btop has room to draw (it needs at least 80×22 cells), add this to
`~/.config/hypr/hyprland.lua`:

```lua
o.window("TUI.btop", { float = true })
o.window("TUI.btop", { center = true })
o.window("TUI.btop", { size = { 1100, 700 } })
```

Omarchy's own `org.omarchy.btop` window gets the shared 875×600 float. With
larger terminal fonts that is narrower than 80 columns, which is why btop
sometimes shows "Terminal size too small". You can point `Super + Shift + T` at
the same window in `~/.config/hypr/bindings.lua`:

```lua
o.rebind("SUPER + SHIFT + T", "Activity", "omarchy-launch-or-focus-tui --app-id=TUI.btop btop")
```

## Configuration

The settings are properties at the top of `SystemMonitor.qml`. Each level pair
is `[yellow from, red from]`.

| Property | Default | Meaning |
|---|---|---|
| `interval` | `2` | Seconds between readings |
| `cpuLevels` | `[60, 85]` | CPU busy % |
| `memLevels` | `[70, 90]` | Memory used % |
| `tempLevels` | `[70, 85]` | °C, hotter of CPU and GPU |
| `fanLevels` | `[50, 85]` | % of the fan's max speed |
| `fanRpmLevels` | `[3000, 4500]` | RPM, used when a fan reports no max |

After editing, run `omarchy restart shell` if the bar doesn't pick up the change.

## How it works

```
stats.sh          reads /proc and /sys/class/hwmon, prints tab-separated readings
SystemMonitor.qml runs stats.sh on a timer, turns counters into rates, draws the segments
manifest.json     declares the bar widget to omarchy-shell
```

`stats.sh` only reads files and runs no privileged commands. You can run it on
its own to see what the widget sees:

```bash
bash ~/.config/omarchy/plugins/ynuwng.system-monitor/stats.sh
```

## Troubleshooting

- **No temperature or fan**: run `stats.sh` and check for `cputemp`, `gputemp`, and `fan` lines. The widget hides any figure your hardware doesn't expose through hwmon. On T2 Macs the fans need the `applesmc` module.
- **GPU temperature comes and goes**: this is expected. While the discrete GPU is runtime-suspended, its sensors are skipped instead of waking it.
- **Edits don't show up**: `omarchy restart shell`.

## 中文说明

这是给 Omarchy 状态栏用的实时系统监控插件，显示 CPU、内存、温度、风扇转速和网速。数值平时用状态栏默认颜色，偏高时变黄，满载时变红；黄色和红色取自当前主题。

- 安装：`omarchy plugin add https://github.com/ynuwng/omarchy-system-monitor.git --enable`
- 鼠标悬停显示详细信息；左键打开 btop；右键切换精简模式。
- 变色阈值在 `SystemMonitor.qml` 顶部修改。
- btop 窗口太小（显示 "Terminal size too small"）的解决方法，见上面的 “Optional: give btop a bigger window”。

## License

[MIT](LICENSE)
