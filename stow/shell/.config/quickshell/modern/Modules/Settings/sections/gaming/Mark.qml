import QtQuick
import QtQuick.Layouts
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"

ColumnLayout {
    id: root
    Layout.fillWidth: true
    spacing: Tokens.spacing.sm

    property string query: ""

    readonly property var _raw: GameMatch.candidates(Hypr.toplevelList) || []
    readonly property var shown: root._rows(root._raw, root.query)

    MSectionHeader {
        key: "settings.gaming.rememberTitle"
        topMargin: Tokens.spacing.xl
    }
    MHint { key: "settings.hints.gameRemember"; Layout.fillWidth: true }

    MSearchField {
        Layout.fillWidth: true
        visible: root._raw.length > 6 || root.query.length > 0
        placeholderKey: "settings.gaming.rememberSearch"
        onTextEdited: root.query = text
    }

    Repeater {
        model: root.shown.length
        MListItem {
            required property int index
            readonly property var row: root.shown[index] || ({})

            Layout.fillWidth: true
            hoverHighlight: false
            tintIcon: false
            preferSymbolic: false
            iconName: row.iconName || ""
            iconSource: row.iconSource || ""
            titleValue: row.title || ""
            subtitleValue: row.subtitle || ""
            titleAccessory: MTag {
                key: row.extra ? "settings.gaming.remembered" : ""
                tone: "muted"
            }

            MIconButton {
                visible: !row.extra
                iconName: "list-add-symbolic"
                key: "settings.gaming.remember"
                size: Tokens.spacing.xl
                iconSize: Tokens.icon.xs
                onClicked: root._remember(String(row.className || ""))
            }
            MIconButton {
                visible: !!row.extra
                close: true
                iconName: "window-close-symbolic"
                key: "settings.gaming.forget"
                size: Tokens.spacing.xl
                iconSize: Tokens.icon.xs
                onClicked: root._forget(String(row.className || ""))
            }
        }
    }

    MEmptyState {
        readonly property bool searching: root.query.length > 0

        visible: root.shown.length === 0
        Layout.fillWidth: true
        Layout.preferredHeight: Tokens.spacing.xxl * 4
        iconName: searching ? "edit-find-symbolic" : "view-pages-overview"
        titleKey: searching ? "settings.gaming.rememberNone" : "settings.gaming.rememberEmpty"
    }

    function _pretty(cls: string): string {
        const parts = String(cls || "").split(/[-_.]+/);
        const words = [];
        for (let i = 0; i < parts.length; i++) {
            const p = parts[i];
            if (!p.length || p.toLowerCase() === "default")
                continue;
            words.push(p.charAt(0).toUpperCase() + p.slice(1));
        }
        return words.join(" ");
    }

    function _icon(hint: string): var {
        const icon = String(Apps.resolveIcon(hint) || "");
        const file = icon.charAt(0) === "/" || icon.indexOf("://") !== -1;
        return { name: file ? "" : icon, source: file ? icon : "" };
    }

    function _rows(raw: var, query: string): var {
        const q = String(query || "").trim().toLowerCase();
        const out = [];
        for (let i = 0; i < raw.length; i++) {
            const row = raw[i] || ({});
            const cls = String(row.className || "");
            if (!cls.length)
                continue;
            const named = String(Apps.displayNameForHint(cls) || "");
            const title = (named.length && named !== cls) ? named : root._pretty(cls);
            const windowTitle = String(row.label || "");
            let subtitle = "";
            if (windowTitle.length && windowTitle !== title && windowTitle !== cls
                    && windowTitle !== "~")
                subtitle = windowTitle;
            else if (title !== cls)
                subtitle = cls;
            const blob = (title + "\n" + subtitle + "\n" + cls).toLowerCase();
            if (q.length && blob.indexOf(q) < 0)
                continue;
            const icon = root._icon(cls);
            out.push({
                className: cls,
                title: title,
                subtitle: subtitle,
                extra: !!row.extra,
                game: !!row.game,
                iconName: icon.name,
                iconSource: icon.source
            });
        }
        out.sort((a, b) => {
            if (!!a.extra !== !!b.extra)
                return a.extra ? -1 : 1;
            return String(a.title).localeCompare(String(b.title));
        });
        return out;
    }

    function _remember(name: string) {
        if (!name.length)
            return;
        const cur = GameMatch.extraNames() || [];
        const next = [];
        for (let i = 0; i < cur.length; i++) {
            if (cur[i] === name)
                return;
            next.push(cur[i]);
        }
        next.push(name);
        ConfigWrite.set("gaming.extraClasses", next);
    }

    function _forget(name: string) {
        const cur = GameMatch.extraNames() || [];
        const next = [];
        for (let i = 0; i < cur.length; i++) {
            if (cur[i] !== name)
                next.push(cur[i]);
        }
        ConfigWrite.set("gaming.extraClasses", next);
    }
}
