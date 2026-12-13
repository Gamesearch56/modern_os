import QtQuick
import QtQuick.Layouts
import "../../../../Commons"
import "../../../../Commons/searchEngines.js" as Engines
import "../../../../Widgets"

// Settings → Applications: the web search engine for the launcher's "?"
// search, in the same row style as the default apps above it.
MListItem {
    id: root

    signal pick()

    readonly property string url: String(Config.launcher.searchUrl || Engines.fallback)
    readonly property var engine: Engines.byUrl(root.url)

    Layout.fillWidth: true
    iconName: "system-search-symbolic"
    titleKey: "settings.fields.searchEngine"
    subtitleValue: root.engine ? root.engine.name : I18n.t("settings.applications.customEngine")
    onClicked: root.pick()

    MIcon {
        name: "go-next-symbolic"
        size: Tokens.icon.sm
        color: Colors.color.onSurfaceVariant
    }
}
