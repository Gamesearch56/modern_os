import QtQuick
import QtQuick.Layouts
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"
import "."

// Settings → Design, in five groups: wallpaper (always first), colours,
// night light, windows, and text, pointer and animations. Every group is
// a titleMedium header and its fields one Tokens.spacing.lg apart.
ColumnLayout {
    id: root
    spacing: Tokens.spacing.lg

    readonly property var motionChoices: [
        { value: "0", titleKey: "settings.motionOff" },
        { value: "1", titleKey: "settings.motionDefault" },
        { value: "1.5", titleKey: "settings.motionSlow" }
    ]

    readonly property var wallpaperMotion: [
        { value: "fade", titleKey: "settings.wallpaperFade" },
        { value: "grow", titleKey: "settings.wallpaperGrow" },
        { value: "wipe", titleKey: "settings.wallpaperWipe" },
        { value: "wave", titleKey: "settings.wallpaperWave" },
        { value: "outer", titleKey: "settings.wallpaperOuter" },
        { value: "any", titleKey: "settings.wallpaperAny" },
        { value: "simple", titleKey: "settings.wallpaperSimple" },
        { value: "random", titleKey: "settings.wallpaperRandom" }
    ]

    // Wallpaper.
    MSectionHeader {
        key: "settings.fields.currentWallpaper"
        styleName: "titleMedium"
        topMargin: 0
    }
    Loader {
        Layout.fillWidth: true
        Layout.preferredHeight: item ? item.implicitHeight : 0
        source: Qt.resolvedUrl("Gallery.qml")
        onLoaded: {
            if (item)
                item.width = Qt.binding(() => width);
        }
    }
    MField {
        labelKey: "settings.fields.wallpaperTransition"
        hintKey: "settings.hints.wallpaperTransition"
        MSelect {
            model: root.wallpaperMotion
            value: Config.design.wallpaperTransition || "random"
            onSelected: (v) => {
                ConfigWrite.set("design.wallpaperTransition", v);
                Wallpaper.replay(v);
            }
        }
    }
    MField {
        labelKey: "settings.fields.wallpaperProvider"
        hintKey: "settings.hints.wallpaperProvider"
        MTextField {
            id: providerField
            text: Config.design.wallpaperProvider || ""
            placeholderKey: "settings.fields.wallpaperProvider"
            onAccepted: root._saveProvider()
            onFocusedChanged: {
                if (!providerField.focused)
                    root._saveProvider();
            }
        }
    }

    // Colours: light or dark, the palette, how strongly it tints.
    MSectionHeader {
        key: "settings.fields.systemColors"
        styleName: "titleMedium"
        topMargin: Tokens.spacing.xxl
    }
    Loader {
        Layout.fillWidth: true
        Layout.preferredHeight: item ? item.implicitHeight : 0
        source: Qt.resolvedUrl("ThemePicker.qml")
        onLoaded: {
            if (item)
                item.width = Qt.binding(() => width);
        }
    }
    MField {
        labelKey: "settings.fields.wallpaperColor"
        hintKey: "settings.hints.wallpaperColor"
        MSlider {
            from: 50
            to: 200
            showValue: true
            suffix: "%"
            value: Math.round((Config.design.surfaceTint ?? 0.7) * 100)
            onMoved: (v) => { Tokens.liveSurfaceTint = Math.round(v) / 100; }
            onCommitted: (v) => ConfigWrite.set("design.surfaceTint", Math.round(v) / 100)
        }
    }

    // Night light.
    MSectionHeader {
        id: nightHeader
        key: "nightLight.title"
        hintKey: "nightLight.hint"
        styleName: "titleMedium"
        topMargin: Tokens.spacing.xxl
    }
    NightLightForm {}

    // Windows: see-through, corners, gaps.
    MSectionHeader {
        id: windowsHeader
        key: "settings.fields.windowsChrome"
        styleName: "titleMedium"
        topMargin: Tokens.spacing.xxl
    }
    Loader {
        Layout.fillWidth: true
        Layout.preferredHeight: item ? item.implicitHeight : 0
        source: Qt.resolvedUrl("Windows.qml")
        onLoaded: {
            if (item)
                item.width = Qt.binding(() => width);
        }
    }

    // Animations, text size, pointer size, then the pointer style.
    MSectionHeader {
        key: "settings.fields.textAndMotion"
        styleName: "titleMedium"
        topMargin: Tokens.spacing.xxl
    }
    MField {
        labelKey: "settings.fields.animations"
        MSelect {
            model: root.motionChoices
            value: String(Config.motion.scale)
            onSelected: (v) => ConfigWrite.set("motion.scale", Number(v))
        }
    }
    MField {
        labelKey: "settings.fields.typeScale"
        MSlider {
            from: 80
            to: 140
            value: Math.round((Config.typography.scale ?? 1) * 100)
            showValue: true
            suffix: "%"
            onMoved: (v) => { Typography.liveScale = Math.round(v) / 100; }
            onCommitted: (v) => ConfigWrite.set("typography.scale", Math.round(v) / 100)
        }
    }
    MField {
        labelKey: "settings.fields.cursorSize"
        MSlider {
            from: 16
            to: 48
            value: Config.design.cursorSize ?? 28
            showValue: true
            onMoved: (v) => Hypr.setCursor(Config.design.cursorTheme ?? "", Math.round(v))
            onCommitted: (v) => ConfigWrite.set("design.cursorSize", Math.round(v))
        }
    }
    Loader {
        Layout.fillWidth: true
        Layout.preferredHeight: item ? item.implicitHeight : 0
        source: Qt.resolvedUrl("Cursor.qml")
        onLoaded: {
            if (item)
                item.width = Qt.binding(() => width);
        }
    }

    function _saveProvider() {
        const u = String(providerField.text || "").trim();
        const cur = String(Config.design.wallpaperProvider || "").trim();
        if (u !== cur)
            ConfigWrite.set("design.wallpaperProvider", u);
    }

    function _flickable() {
        let p = root.parent;
        while (p) {
            if (p.flickableDirection !== undefined)
                return p;
            p = p.parent;
        }
        return null;
    }

    // Settings.openAt("design", "windows" | "nightLight") scrolls there.
    function _scrollToWindows() {
        const target = Settings.subsectionId === "windows" ? windowsHeader
            : Settings.subsectionId === "nightLight" ? nightHeader : null;
        if (!target || target.height <= 0)
            return;
        const flick = root._flickable();
        if (!flick)
            return;
        const pos = target.mapToItem(flick.contentItem, 0, 0);
        const maxY = Math.max(0, flick.contentHeight - flick.height);
        flick.contentY = Math.min(maxY, Math.max(0, pos.y - Tokens.spacing.md));
        Settings.subsectionId = "";
    }

    Connections {
        target: Settings
        function onSubsectionIdChanged() { Qt.callLater(root._scrollToWindows); }
    }

    onImplicitHeightChanged: Qt.callLater(root._scrollToWindows)
}
