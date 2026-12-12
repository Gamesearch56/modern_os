import QtQuick
import QtQuick.Layouts
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"

// Settings → Overview → Live stats, beyond the control panel's tiles:
// clock and temperatures, GPU memory and power, RAM and swap in GB, disk
// read/write and network down/up (Services/SystemLive).
GridLayout {
    id: root

    readonly property var v: SystemLive.v || ({})
    readonly property bool wide: root.width > Tokens.spacing.xxl * 20

    columns: root.wide ? 3 : 2
    columnSpacing: Tokens.spacing.xs
    rowSpacing: Tokens.spacing.xs
    visible: SystemLive.ready

    Component.onCompleted: SystemLive.watch(true)
    Component.onDestruction: SystemLive.watch(false)

    function gb(bytes: real): string {
        return (Number(bytes || 0) / 1073741824).toFixed(1);
    }
    function rate(bps: real): string {
        const v = Number(bps) || 0;
        if (v >= 1e9)
            return I18n.t("settings.overview.rate", { n: (v / 1e9).toFixed(1), unit: "GB" });
        if (v >= 1e6)
            return I18n.t("settings.overview.rate", { n: (v / 1e6).toFixed(1), unit: "MB" });
        return I18n.t("settings.overview.rate", { n: Math.round(v / 1e3), unit: "KB" });
    }
    function pct(a: real, b: real): real {
        return b > 0 ? Math.min(100, a / b * 100) : 0;
    }

    MPercentTile {
        Layout.fillWidth: true
        titleKey: "settings.overview.live.clock"
        valueText: root.v.cpuMHz ? (root.v.cpuMHz / 1000).toFixed(2) + " GHz" : "–"
        percent: root.pct(root.v.cpuMHz || 0, (Diagnostics.details.cpu || {}).maxMHz || 0)
        showTrack: ((Diagnostics.details.cpu || {}).maxMHz || 0) > 0
    }
    MPercentTile {
        Layout.fillWidth: true
        titleKey: "settings.overview.live.cpuTemp"
        valueText: root.v.cpuTemp ? I18n.t("performance.tempValue", { c: root.v.cpuTemp }) : "–"
        percent: Math.min(100, root.v.cpuTemp || 0)
    }
    MPercentTile {
        visible: (root.v.gpuTemp || 0) > 0
        Layout.fillWidth: true
        titleKey: "settings.overview.live.gpuTemp"
        valueText: I18n.t("performance.tempValue", { c: root.v.gpuTemp || 0 })
        percent: Math.min(100, root.v.gpuTemp || 0)
    }
    MPercentTile {
        visible: (root.v.vramTotal || 0) > 0
        Layout.fillWidth: true
        titleKey: "settings.overview.live.vram"
        valueText: root.gb(root.v.vramUsed) + " / " + I18n.t("units.gb", { n: Math.round((root.v.vramTotal || 0) / 1073741824) })
        detailText: root.v.gpuPower ? I18n.t("settings.overview.live.watts", { n: root.v.gpuPower }) : ""
        percent: root.pct(root.v.vramUsed || 0, root.v.vramTotal || 0)
    }
    MPercentTile {
        Layout.fillWidth: true
        titleKey: "settings.overview.live.ram"
        valueText: root.gb(root.v.ramUsed) + " / " + I18n.t("units.gb", { n: root.gb(root.v.ramTotal) })
        percent: root.pct(root.v.ramUsed || 0, root.v.ramTotal || 0)
    }
    MPercentTile {
        visible: (root.v.swapTotal || 0) > 0
        Layout.fillWidth: true
        titleKey: "settings.overview.live.swap"
        valueText: root.gb(root.v.swapUsed) + " / " + I18n.t("units.gb", { n: root.gb(root.v.swapTotal) })
        percent: root.pct(root.v.swapUsed || 0, root.v.swapTotal || 0)
    }
    MPercentTile {
        Layout.fillWidth: true
        titleKey: "settings.overview.live.diskRead"
        valueText: root.rate(root.v.diskRead)
        showTrack: false
    }
    MPercentTile {
        Layout.fillWidth: true
        titleKey: "settings.overview.live.diskWrite"
        valueText: root.rate(root.v.diskWrite)
        showTrack: false
    }
    MPercentTile {
        Layout.fillWidth: true
        titleKey: "settings.overview.live.netDown"
        valueText: root.rate(root.v.netDown)
        showTrack: false
    }
    MPercentTile {
        Layout.fillWidth: true
        titleKey: "settings.overview.live.netUp"
        valueText: root.rate(root.v.netUp)
        showTrack: false
    }
    MPercentTile {
        Layout.fillWidth: true
        titleKey: "settings.overview.live.load"
        valueText: Number(root.v.load || 0).toFixed(2)
        percent: root.pct(root.v.load || 0, (Diagnostics.details.cpu || {}).threads || 0)
    }
}
