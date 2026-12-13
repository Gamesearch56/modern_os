import QtQuick
import QtQuick.Layouts
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"

// Settings → Overview → Live stats, one card per part: processor,
// graphics, memory, storage, network. Load and usage from SystemStats
// (the control panel's reader), the rest from Services/SystemLive while
// this page is open.
GridLayout {
    id: root

    readonly property var v: SystemLive.v || ({})
    readonly property var cpuInfo: Diagnostics.details.cpu || ({})
    readonly property bool hasGpu: (Config.widgets.performance?.showGpu ?? true)
        && (SystemStats.gpuPercent > 0 || (root.v.gpuTemp || 0) > 0 || (root.v.vramTotal || 0) > 0)

    columns: 2
    columnSpacing: Tokens.spacing.xs
    rowSpacing: Tokens.spacing.xs

    Component.onCompleted: SystemLive.watch(true)
    Component.onDestruction: SystemLive.watch(false)

    function pctText(p: real): string {
        return Math.round(Number(p) || 0) + " %";
    }
    function temp(c: real): string {
        return c > 0 ? I18n.t("performance.tempValue", { c: Math.round(c) }) : "";
    }
    function gbPair(used: real, total: real): string {
        if (!(total > 0))
            return "";
        return (used / 1073741824).toFixed(1) + " / " + I18n.t("units.gb", { n: (total / 1073741824).toFixed(1) });
    }
    function rate(bps: real): string {
        if (!SystemLive.ready)
            return "";
        const v = Number(bps) || 0;
        if (v >= 1e9)
            return I18n.t("settings.overview.rate", { n: (v / 1e9).toFixed(1), unit: "GB" });
        if (v >= 1e6)
            return I18n.t("settings.overview.rate", { n: (v / 1e6).toFixed(1), unit: "MB" });
        return I18n.t("settings.overview.rate", { n: Math.round(v / 1e3), unit: "KB" });
    }

    // One heading per drive (the overview's disks: 1 GB and up) with its
    // read and write; just the system drive's while the list is unknown.
    function diskRows(): var {
        const known = Diagnostics.details.disks || [];
        const live = root.v.disks || {};
        if (!known.length)
            return [
                { key: "settings.overview.live.read", value: root.rate(root.v.diskRead) },
                { key: "settings.overview.live.write", value: root.rate(root.v.diskWrite) }
            ];
        let rows = [];
        for (const d of known) {
            const r = live[d.name] || {};
            if (known.length > 1)
                rows.push({ heading: true, label: d.model || d.name });
            rows.push({ key: "settings.overview.live.read", value: root.rate(r.read) });
            rows.push({ key: "settings.overview.live.write", value: root.rate(r.write) });
        }
        return rows;
    }

    LiveGroup {
        titleKey: "settings.overview.live.cpu"
        valueText: root.pctText(SystemStats.cpuPercent)
        percent: SystemStats.cpuPercent
        rows: [
            { key: "settings.overview.live.temp", value: root.temp(root.v.cpuTemp || SystemStats.cpuTemp) },
            { key: "settings.overview.live.clock", value: root.v.cpuMHz ? (root.v.cpuMHz / 1000).toFixed(2) + " GHz" : "" },
            { key: "settings.overview.live.load", value: SystemLive.ready ? Number(root.v.load || 0).toFixed(2) : "" }
        ]
    }
    LiveGroup {
        visible: root.hasGpu
        titleKey: "settings.overview.live.gpu"
        valueText: root.pctText(SystemStats.gpuPercent)
        percent: SystemStats.gpuPercent
        rows: [
            { key: "settings.overview.live.temp", value: root.temp(root.v.gpuTemp) },
            { key: "settings.overview.live.vram", value: root.gbPair(root.v.vramUsed || 0, root.v.vramTotal || 0) },
            { key: "settings.overview.live.power", value: root.v.gpuPower ? I18n.t("settings.overview.live.watts", { n: root.v.gpuPower }) : "" }
        ]
    }
    LiveGroup {
        titleKey: "settings.overview.live.ram"
        valueText: root.pctText(SystemStats.ramPercent)
        percent: SystemStats.ramPercent
        rows: [
            { key: "settings.overview.live.used", value: root.gbPair(root.v.ramUsed || 0, root.v.ramTotal || 0) },
            { key: "settings.overview.live.swap", value: root.gbPair(root.v.swapUsed || 0, root.v.swapTotal || 0) }
        ]
    }
    LiveGroup {
        titleKey: "settings.overview.live.disk"
        valueText: root.pctText(SystemStats.diskPercent)
        percent: SystemStats.diskPercent
        rows: root.diskRows()
    }
    // Five cards: the last takes the whole row. Without the GPU card
    // there are four and it stays beside storage.
    LiveGroup {
        Layout.columnSpan: root.hasGpu ? 2 : 1
        titleKey: "settings.overview.live.net"
        showTrack: false
        rows: [
            { key: "settings.overview.live.down", value: root.rate(root.v.netDown) },
            { key: "settings.overview.live.up", value: root.rate(root.v.netUp) }
        ]
    }
}
