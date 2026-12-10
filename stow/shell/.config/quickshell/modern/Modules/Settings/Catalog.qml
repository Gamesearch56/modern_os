// Runtime search index mirroring sections/*/section.json.
import QtQuick
import "../../Commons"
import "../../Services"
import "../../Commons/settingsIndex.js" as Index

QtObject {
    id: root

    readonly property var ids: Index.ids

    readonly property var groupOrder: Index.groupOrder

    function icon(id) {
        return root._byId[id]?.icon ?? "preferences-system";
    }

    function order(id) {
        return root._byId[id]?.order ?? 99;
    }

    function group(id) {
        return root._byId[id]?.group ?? "general";
    }

    function keywords(id) {
        return root._byId[id]?.keywords ?? [];
    }

    function restorePaths(id) {
        return root._byId[id]?.restore ?? [];
    }

    function adminOnly(id: string): bool {
        return !!(root._byId[id]?.adminOnly);
    }

    function filtered(needle) {
        void Passwd.canManage;
        const n = (needle || "").trim().toLowerCase();
        const items = [];
        for (let i = 0; i < root.ids.length; i++) {
            const id = root.ids[i];
            if (root.adminOnly(id) && !Passwd.canManage)
                continue;
            if (n.length === 0 || root._matches(id, n))
                items.push(id);
        }
        items.sort((a, b) => root.order(a) - root.order(b));
        const out = [];
        let lastGroup = "";
        for (let j = 0; j < items.length; j++) {
            const id = items[j];
            const g = root.group(id);
            if (g !== lastGroup) {
                out.push({ kind: "group", id: g, key: "settings.nav." + g });
                lastGroup = g;
            }
            out.push({ kind: "item", id: id });
        }
        return out;
    }

    function _matches(id, n) {
        return Index.matches(id, n, I18n.t("settings.sections." + id));
    }

    readonly property var _byId: Index.byId
}
