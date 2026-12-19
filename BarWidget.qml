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
    property bool compact: false
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/omarchy-system-pulse-minimalist"

    readonly property real memPercent: sample && sample.memTotal > 0 ? 100 * sample.memUsed / sample.memTotal : 0
    readonly property bool hot: !!sample && ((sample.cpuTemp !== null && sample.cpuTemp >= 90) || memPercent >= 90)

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

    function setCompact(value) {
        compact = value
        saver.command = ["/bin/sh", "-c", "mkdir -p \"$1\" && printf '%s\\n' \"$2\" > \"$1/mode\"", "sh", stateDir, value ? "compact" : "normal"]
        saver.running = true
    }

    Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

    FileView {
        path: root.stateDir + "/mode"
        printErrors: false
        onLoaded: root.compact = text().trim() === "compact"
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
        active: root.hot
        text: {
            var s = root.sample
            var sep = root.vertical ? "\n" : "  "
            if (!s) return "󰻠 —"
            var parts = ["󰻠 " + root.pct(s.cpu)]
            if (!root.compact) {
                parts.push("󰍛 " + root.pct(root.memPercent))
                if (s.gpu !== null) parts.push("󰢮 " + root.pct(s.gpu))
                if (s.cpuTemp !== null) parts.push("󰔏 " + Commons.I18n.formatNumber(Math.round(s.cpuTemp)) + "°")
            }
            return parts.join(sep)
        }
        tooltipText: root.popupOpen ? "" : (root.compact ? strings.t("tooltip.toNormal") : strings.t("tooltip.toCompact"))
        onPressed: mouseButton => {
            if (mouseButton === Qt.RightButton) root.setCompact(!root.compact)
            else if (mouseButton === Qt.LeftButton) root.popupOpen = !root.popupOpen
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

            Text {
                textFormat: Text.PlainText
                text: strings.t("title")
                color: Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.subtitle
                font.bold: true
            }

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
