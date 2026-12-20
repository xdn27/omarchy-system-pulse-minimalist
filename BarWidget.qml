import QtQuick
import Quickshell
import Quickshell.Io
import qs.Ui as Ui
import qs.Commons
import qs.Commons as Commons

Ui.BarWidget {
    id: root
    moduleName: "xdn27.system-pulse-minimalist"

    property var sample: null
    property bool popupOpen: false
    // "normal" (icons with values) or "meters" (small fill bars, like a stats icon)
    property string viewMode: "normal"
    readonly property bool metersView: viewMode === "meters"
    property int cpuHotStreak: 0
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/omarchy-system-pulse-minimalist"

    readonly property real memPercent: sample && sample.memTotal > 0 ? 100 * sample.memUsed / sample.memTotal : 0
    readonly property bool hot: !!sample && ((sample.cpuTemp !== null && sample.cpuTemp >= 90) || memPercent >= 90)

    readonly property color meterColor: bar ? bar.barForeground : Commons.Color.foreground
    readonly property color urgentColor: bar ? bar.urgent : Commons.Color.urgent

    // CPU spikes constantly, so it must stay at 90% for three samples (6 s) before its meter turns urgent.
    readonly property var meters: {
        var s = sample
        if (!s) return []
        var list = [
            { name: "CPU", value: s.cpu, hot: cpuHotStreak >= 3, label: pct(s.cpu) },
            { name: "RAM", value: memPercent, hot: memPercent >= 90, label: pct(memPercent) }
        ]
        if (s.gpu !== null) list.push({ name: "GPU", value: s.gpu, hot: s.gpu >= 90, label: pct(s.gpu) })
        if (s.cpuTemp !== null) list.push({ name: "Temp", value: s.cpuTemp, hot: s.cpuTemp >= 90, label: deg(s.cpuTemp) })
        return list
    }

    onSampleChanged: cpuHotStreak = sample && sample.cpu >= 90 ? cpuHotStreak + 1 : 0

    implicitWidth: vertical ? barSize : button.implicitWidth
    implicitHeight: vertical ? button.implicitHeight : barSize

    function close() { popupOpen = false }

    function pct(value) { return Commons.I18n.formatNumber(Math.round(value)) + "%" }
    function deg(value) { return value === null || value === undefined ? "—" : Commons.I18n.formatNumber(Math.round(value)) + "°C" }
    function ghz(mhz) { return Commons.I18n.formatNumber(mhz / 1000, 2) + " GHz" }
    function gib(bytes) { return Commons.I18n.formatNumber(bytes / 1073741824, 1) + " GiB" }

    function duration(seconds) {
        var d = Math.floor(seconds / 86400), h = Math.floor(seconds % 86400 / 3600), m = Math.floor(seconds % 3600 / 60)
        return (d > 0 ? d + "d " : "") + h + "h " + m + "m"
    }

    function nextMode(mode) { return mode === "meters" ? "normal" : "meters" }

    function setViewMode(value) {
        viewMode = value
        saver.command = ["/bin/sh", "-c", "mkdir -p \"$1\" && printf '%s\\n' \"$2\" > \"$1/mode\"", "sh", stateDir, value]
        saver.running = true
    }

    Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

    FileView {
        path: root.stateDir + "/mode"
        printErrors: false
        onLoaded: {
            var mode = text().trim()
            root.viewMode = mode === "meters" ? "meters" : "normal"
        }
    }

    Process { id: saver }

    Process {
        id: collector
        command: ["/usr/bin/python3", "-u", decodeURIComponent(Qt.resolvedUrl("stats.py").toString().replace(/^file:\/\//, "")), "2"]
        running: true
        stdout: SplitParser {
            onRead: data => {
                try { root.sample = JSON.parse(data) }
                catch (error) { root.sample = null }
            }
        }
        onExited: { root.sample = null; retry.restart() }
    }

    Timer {
        id: retry
        interval: 5000
        onTriggered: collector.running = true
    }

    Ui.WidgetButton {
        id: button
        anchors.fill: parent
        bar: root.bar
        pressable: true
        active: root.hot && !root.metersView
        labelVisible: !root.metersView
        hasVisualContent: true
        fixedWidth: root.metersView && !root.vertical ? meterGrid.implicitWidth + Style.space(16) : -1
        fixedHeight: root.metersView && root.vertical ? meterGrid.implicitHeight + Style.space(16) : -1
        text: {
            var s = root.sample
            var sep = root.vertical ? "\n" : "  "
            if (!s) return "󰻠 —"
            var parts = ["󰻠 " + root.pct(s.cpu), "󰍛 " + root.pct(root.memPercent)]
            if (s.gpu !== null) parts.push("󰢮 " + root.pct(s.gpu))
            if (s.cpuTemp !== null) parts.push("󰔏 " + Commons.I18n.formatNumber(Math.round(s.cpuTemp)) + "°")
            return parts.join(sep)
        }
        // Meters have no numbers of their own, so their values show on hover; the normal view needs no tooltip.
        tooltipText: root.popupOpen || !root.metersView ? "" : root.meters.map(m => m.name + " " + m.label).join("  ·  ")
        onPressed: mouseButton => {
            if (mouseButton === Qt.RightButton) root.setViewMode(root.nextMode(root.viewMode))
            else if (mouseButton === Qt.LeftButton) root.popupOpen = !root.popupOpen
        }
    }
    // Meters view: one dim track per stat, filled from the bottom (from the left on a vertical bar).
    Grid {
        id: meterGrid
        visible: root.metersView
        anchors.centerIn: parent
        scale: button.pressScale
        columns: root.vertical ? 1 : Math.max(1, root.meters.length)
        spacing: Style.space(3)

        Repeater {
            model: root.meters.length > 0 ? root.meters : [{ name: "", value: 0, hot: false }]

            Rectangle {
                id: track
                required property var modelData
                readonly property color tint: modelData.hot ? root.urgentColor : root.meterColor
                readonly property real fraction: Math.max(0, Math.min(1, modelData.value / 100))

                width: root.vertical ? Style.space(12) : Style.space(4)
                height: root.vertical ? Style.space(4) : Style.space(12)
                radius: 1
                color: Qt.rgba(tint.r, tint.g, tint.b, 0.25)

                Rectangle {
                    x: 0
                    y: root.vertical ? 0 : parent.height - height
                    width: root.vertical ? Math.max(1, Math.round(parent.width * track.fraction)) : parent.width
                    height: root.vertical ? parent.height : Math.max(1, Math.round(parent.height * track.fraction))
                    radius: 1
                    color: track.tint
                }
            }
        }
    }

    Ui.PopupCard {
        id: popup
        anchorItem: root
        bar: root.bar
        owner: root
        open: root.popupOpen
        contentWidth: popup.fittedContentWidth(Style.space(300))
        contentHeight: popup.fittedContentHeight(column.implicitHeight)

        Column {
            id: column
            width: parent.width
            spacing: Style.space(6)

            Grid {
                visible: !!root.sample
                columns: 2
                columnSpacing: Style.space(16)
                rowSpacing: Style.space(4)

                Repeater {
                    model: {
                        var s = root.sample
                        if (!s) return []
                        var rows = [[strings.t("cpu"), root.pct(s.cpu) + "  ·  " + strings.t("cores").arg(s.cpus)]]
                        var cores = s.cores || []
                        for (var c = 0; c < cores.length; c++)
                            rows.push(["   " + strings.t("core").arg(c), root.pct(cores[c].usage)
                                + (cores[c].freq !== null ? "  ·  " + root.ghz(cores[c].freq) : "")])
                        rows.push([strings.t("cpuTemp"), root.deg(s.cpuTemp)])
                        rows.push([strings.t("memory"), strings.t("usedOf").arg(root.gib(s.memUsed)).arg(root.gib(s.memTotal)) + "  (" + root.pct(root.memPercent) + ")"])
                        if (s.swapTotal > 0)
                            rows.push([strings.t("swap"), strings.t("usedOf").arg(root.gib(s.swapUsed)).arg(root.gib(s.swapTotal))])
                        if (s.gpu !== null)
                            rows.push([strings.t("gpu"), root.pct(s.gpu) + (s.gpuTemp !== null ? "  ·  " + root.deg(s.gpuTemp) : "")])
                        rows.push([strings.t("load"), s.load.map(v => Commons.I18n.formatNumber(v, 2)).join("  ")])
                        rows.push([strings.t("uptime"), root.duration(s.uptime)])
                        var flat = []
                        for (var i = 0; i < rows.length; i++) { flat.push({t: rows[i][0], k: true}); flat.push({t: rows[i][1], k: false}) }
                        return flat
                    }
                    Text {
                        required property var modelData
                        textFormat: Text.PlainText
                        text: modelData.t
                        color: Commons.Color.popups.text
                        opacity: modelData.k ? 0.7 : 1
                        font.family: Style.font.family
                        font.pixelSize: Style.font.body
                    }
                }
            }

            Text {
                visible: !root.sample
                textFormat: Text.PlainText
                text: strings.t("waiting")
                color: Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.body
            }
        }
    }
}
