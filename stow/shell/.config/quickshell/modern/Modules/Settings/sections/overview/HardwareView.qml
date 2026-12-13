import QtQuick
import QtQuick.Layouts
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"

// Settings → Overview → Hardware: each part with what the machine reports
// about it (Diagnostics.details from scripts/lib/hw_info.py).
ColumnLayout {
    id: root

    readonly property var d: Diagnostics.details || ({})
    readonly property var cpu: root.d.cpu || ({})
    readonly property var gpu: (root.d.gpus || [])[0] || ({})
    readonly property var mem: root.d.memory || ({})
    readonly property var board: root.d.board || ({})

    spacing: Tokens.spacing.md

    // "Samsung" + "990 PRO" → "Samsung 990 PRO"; a name that already
    // starts with the maker (or its long firmware name) keeps one copy.
    function withBrand(b: string, name: string, longName: string): string {
        let n = String(name || "");
        if (longName && n.toLowerCase().startsWith(longName.toLowerCase()))
            n = n.slice(longName.length).trim();
        if (!b)
            return longName && !n.length ? longName : (longName && n !== name ? longName + " " + n : n);
        return n.toLowerCase().startsWith(b.toLowerCase()) ? n : (b + " " + n).trim();
    }
    function join(parts: var): string {
        return parts.filter(p => String(p || "").length).join(" · ");
    }
    function size(bytes: real): string {
        const v = Number(bytes) || 0;
        if (v >= 0.95e12)
            return I18n.t("units.tb", { n: (v / 1e12).toFixed(v / 1e12 >= 10 ? 0 : 1).replace(/\.0$/, "") });
        if (v >= 1e9)
            return I18n.t("units.gb", { n: Math.round(v / 1e9) });
        return I18n.t("units.mb", { n: Math.round(v / 1e6) });
    }
    function rate(bps: real): string {
        const v = Number(bps) || 0;
        return v >= 1e9 ? (v / 1e9).toFixed(1) + " GB/s" : Math.round(v / 1e6) + " MB/s";
    }
    function gib(bytes: real): string {
        return I18n.t("units.gb", { n: Math.round((Number(bytes) || 0) / 1073741824) });
    }

    FactRow {
        labelKey: "settings.overview.cpu"
        value: Diagnostics.cpu
        detail: root.join([
            root.cpu.cores ? I18n.t("settings.overview.coresThreads", { cores: root.cpu.cores, threads: root.cpu.threads }) : "",
            root.cpu.maxMHz ? I18n.t("settings.overview.upTo", { ghz: (root.cpu.maxMHz / 1000).toFixed(1) }) : ""
        ])
    }
    FactRow {
        labelKey: "settings.overview.gpu"
        value: Diagnostics.gpu
        detail: root.join([
            root.gpu.vramBytes ? I18n.t("settings.overview.vram", { size: root.gib(root.gpu.vramBytes) }) : "",
            root.gpu.driver ? I18n.t("settings.overview.driver", { name: root.gpu.driver }) : ""
        ])
    }
    FactRow {
        labelKey: "settings.overview.memory"
        value: [Diagnostics.memory, root.mem.type].filter(p => String(p || "").length).join(" ")
        detail: root.join([
            root.mem.speedMTs ? I18n.t("settings.overview.mts", { n: root.mem.configuredMTs || root.mem.speedMTs }) : "",
            root.mem.configuredMTs && root.mem.speedMTs && root.mem.configuredMTs !== root.mem.speedMTs
                ? I18n.t("settings.overview.mtsRated", { n: root.mem.speedMTs }) : "",
            root.mem.slots ? I18n.t("settings.overview.slots", { used: root.mem.slotsUsed, slots: root.mem.slots }) : "",
            root.withBrand(root.mem.brand || "",
                Array.from(new Set((root.mem.modules || []).map(m => String(m.part || "").trim()).filter(p => p.length))).join(", "), "")
        ])
    }
    FactRow {
        labelKey: "settings.overview.board"
        value: root.withBrand(root.board.brand || "", Diagnostics.board, root.board.vendor || "")
        detail: root.board.bios ? I18n.t("settings.overview.bios", { version: root.board.bios, date: root.board.biosDate || "" }).replace(/ \(\)$/, "") : ""
    }

    // Every disk; the one with the system shows how full it is.
    Repeater {
        model: (root.d.disks || []).length || (Diagnostics.disk.length ? 1 : 0)
        FactRow {
            required property int index
            readonly property var disk: (root.d.disks || [])[index] || null
            labelKey: index === 0 ? "settings.overview.disk" : ""
            value: disk ? root.withBrand(disk.brand || "", disk.model || disk.name, "") : Diagnostics.disk
            detail: disk ? root.join([
                I18n.t("settings.overview.diskKind." + disk.kind),
                root.size(disk.sizeBytes),
                disk.bus ? I18n.t("settings.overview.diskLink", { bus: disk.bus, speed: root.rate(disk.maxBytes) }) : "",
                disk.system ? I18n.t("settings.overview.systemDisk", { used: Diagnostics.disk }) : ""
            ]) : ""
        }
    }

    Repeater {
        model: (root.d.displays || []).length
        FactRow {
            required property int index
            readonly property var mon: root.d.displays[index]
            labelKey: index === 0 ? "settings.overview.display" : ""
            value: mon.model || mon.name
            detail: root.join([
                mon.width + " × " + mon.height,
                mon.refresh ? mon.refresh + " Hz" : "",
                Number(mon.scale) !== 1 ? I18n.t("settings.overview.scale", { n: Number(mon.scale).toFixed(2).replace(/\.?0+$/, "") }) : "",
                mon.name
            ])
        }
    }
}
