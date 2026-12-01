import QtQuick
import Quickshell
import Quickshell.Io
import qs.Ui
import qs.Commons

// Live CPU / memory / temperature / fan readout for the bar.
// Each figure is drawn in the theme's foreground, yellow, or red as it climbs.
// left = open btop · right = toggle compact (CPU + temp only)
BarWidget {
  id: root
  moduleName: "ynuwng.system-monitor"

  // Seconds between readings.
  property int interval: 2
  // [yellow from, red from] for each figure.
  property var cpuLevels:  [60, 85]    // % busy
  property var memLevels:  [70, 90]    // % used
  property var tempLevels: [70, 85]    // °C
  property var fanLevels:  [50, 85]    // % of the fan's max speed
  property var fanRpmLevels: [3000, 4500]  // used when the fan reports no max
  property bool compact: false

  property int cpuPercent: -1
  property real prevIdle: -1
  property real prevTotal: -1
  property int memPercent: -1
  property string memUsed: ""
  property string memTotal: ""
  property int cpuTemp: -1
  property int gpuTemp: -1
  property var fans: []   // [{ name, rpm, max }]
  property real prevRx: -1
  property real prevTx: -1
  property real prevNetTime: 0
  property real rxRate: -1   // bytes per second
  property real txRate: -1

  readonly property int fanRpm: fans.reduce((m, f) => Math.max(m, f.rpm), 0)
  // Busiest fan as a percentage of its own max speed, or -1 when none report a max.
  readonly property int fanPercent: fans.reduce((m, f) => f.max > 0 ? Math.max(m, Math.round(100 * f.rpm / f.max)) : m, -1)
  readonly property int hottest: Math.max(cpuTemp, gpuTemp)

  // 0 = normal, 1 = busy (yellow), 2 = flat out (red)
  function level(value, limits) {
    if (value < 0) return 0
    return value >= limits[1] ? 2 : (value >= limits[0] ? 1 : 0)
  }
  readonly property int fanLevel: fanPercent >= 0 ? level(fanPercent, fanLevels) : level(fanRpm, fanRpmLevels)

  // Theme palette, re-read when the theme changes.
  property color yellow: "#e6db74"
  property color red: "#f92672"
  readonly property color normal: bar ? bar.barForeground : Color.foreground
  function levelColor(l) { return l === 2 ? red : (l === 1 ? yellow : normal) }

  FileView {
    id: themeColors
    path: Quickshell.env("HOME") + "/.local/state/omarchy/current/theme/colors.toml"
    watchChanges: true
    onFileChanged: reload()
    onLoaded: {
      const t = text()
      const pick = key => {
        const m = t.match(new RegExp("^\\s*" + key + "\\s*=\\s*\"(#[0-9a-fA-F]{6,8})\"", "m"))
        return m ? m[1] : ""
      }
      root.yellow = pick("yellow") || "#e6db74"
      root.red = pick("red") || "#f92672"
    }
  }
  readonly property string scriptPath: decodeURIComponent(Qt.resolvedUrl("stats.sh").toString().replace(/^file:\/\//, ""))

  function parse(text) {
    const fans = []
    let cpuTemp = -1, gpuTemp = -1
    for (const line of String(text).split("\n")) {
      const p = line.split("\t")
      switch (p[0]) {
      case "cpu": {
        const idle = Number(p[1]), total = Number(p[2])
        // iowait, counted as idle, can step backwards; such a sample says nothing.
        if (root.prevTotal >= 0 && total > root.prevTotal && idle >= root.prevIdle) {
          const busy = 1 - (idle - root.prevIdle) / (total - root.prevTotal)
          root.cpuPercent = Math.max(0, Math.min(100, Math.round(100 * busy)))
        }
        root.prevIdle = idle
        root.prevTotal = total
        break
      }
      case "mem":
        root.memPercent = Number(p[1])
        root.memUsed = p[2]
        root.memTotal = p[3]
        break
      case "cputemp": cpuTemp = Number(p[1]); break
      case "gputemp": gpuTemp = Number(p[1]); break
      case "net": {
        const rx = Number(p[1]), tx = Number(p[2]), now = Date.now()
        const secs = (now - root.prevNetTime) / 1000
        if (root.prevRx >= 0 && secs > 0 && rx >= root.prevRx && tx >= root.prevTx) {
          root.rxRate = (rx - root.prevRx) / secs
          root.txRate = (tx - root.prevTx) / secs
        }
        root.prevRx = rx
        root.prevTx = tx
        root.prevNetTime = now
        break
      }
      case "fan":
        fans.push({ name: p[1], rpm: Number(p[2]) || 0, max: Number(p[3]) || 0 })
        break
      }
    }
    root.cpuTemp = cpuTemp
    root.gpuTemp = gpuTemp
    root.fans = fans
  }

  // Bytes/s as a short, fixed-width figure: "  0K", " 12K", "1.4M", " 23M".
  function rate(bps) {
    if (bps < 0) return "  --"
    const k = Math.round(bps / 1024)
    if (k < 1000) return (k + "K").padStart(4)
    const m = bps / 1048576
    if (m < 9.95) return m.toFixed(1) + "M"
    if (Math.round(m) < 1000) return (Math.round(m) + "M").padStart(4)
    return (Math.round(m / 1024) + "G").padStart(4)
  }

  function fullRate(bps) {
    if (bps < 0) return "--"
    if (bps < 1024 * 1024) return (bps / 1024).toFixed(1) + " KB/s"
    return (bps / 1048576).toFixed(2) + " MB/s"
  }

  readonly property string cpuText: "󰍛 " + (cpuPercent < 0 ? "--" : cpuPercent) + "%"
  readonly property string memText: "󰘚 " + memPercent + "%"
  // The hotter of CPU and GPU, so the figure and its color always agree; the
  // tooltip names which is which.
  readonly property string tempText: "󰔏 " + hottest + "°C"
  readonly property string fanText: "󰈐 " + fanRpm
  readonly property string netText: "󰇚" + rate(rxRate) + " 󰕒" + rate(txRate)

  function tooltip() {
    const lines = []
    lines.push("CPU: " + (cpuPercent < 0 ? "--" : cpuPercent) + "%")
    if (memPercent >= 0) lines.push("Memory: " + memUsed + " / " + memTotal + " GiB (" + memPercent + "%)")
    if (cpuTemp >= 0) lines.push("CPU temp: " + cpuTemp + "°C")
    if (gpuTemp >= 0) lines.push("GPU temp: " + gpuTemp + "°C")
    fans.forEach((f, i) => lines.push("Fan " + (i + 1) + " (" + f.name + "): " + f.rpm + " RPM"
                                       + (f.max > 0 ? " / " + f.max + " (" + Math.round(100 * f.rpm / f.max) + "%)" : "")))
    lines.push("Download: " + fullRate(rxRate))
    lines.push("Upload: " + fullRate(txRate))
    return lines.join("\n")
  }

  Process {
    id: proc
    command: ["bash", root.scriptPath]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.parse(text)
    }
  }

  Timer {
    interval: Math.max(1, root.interval) * 1000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: if (!proc.running) proc.running = true
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  // The button supplies the hover, tooltip and clicks; the colored figures are
  // drawn on top of it, since its own label takes a single color.
  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    labelVisible: false
    hasVisualContent: true
    fixedWidth: root.vertical ? -1 : row.implicitWidth + scaledHorizontalMargin * 2
    tooltipText: root.tooltip()
    onPressed: function(b) {
      if (b === Qt.RightButton) root.compact = !root.compact
      else if (root.bar) root.bar.run("omarchy-launch-or-focus-tui --app-id=TUI.btop btop")
    }

    // Fixed items rather than a Repeater over a fresh array, so each tick only
    // updates text and color and the color change can fade.
    Row {
      id: row
      anchors.centerIn: parent
      spacing: Style.spaceReal(10)
      scale: button.pressScale

      Segment { text: root.cpuText; level: root.level(root.cpuPercent, root.cpuLevels) }
      Segment { text: root.memText; level: root.level(root.memPercent, root.memLevels); visible: !root.compact && root.memPercent >= 0 }
      Segment { text: root.tempText; level: root.level(root.hottest, root.tempLevels); visible: root.hottest >= 0 }
      Segment { text: root.fanText; level: root.fanLevel; visible: !root.compact && root.fanRpm > 0 }
      Segment { text: root.netText; level: 0; visible: !root.compact }
    }
  }

  component Segment: Text {
    property int level: 0
    textFormat: Text.PlainText
    color: root.levelColor(level)
    font.family: button.fontFamily
    font.pixelSize: button.fontSize
    renderType: Text.NativeRendering
    Behavior on color { ColorAnimation { duration: Style.duration(160) } }
  }
}
