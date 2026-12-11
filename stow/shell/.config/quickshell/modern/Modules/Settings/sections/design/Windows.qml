import QtQuick
import QtQuick.Layouts
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"
import "."

ColumnLayout {
    id: root
    spacing: Tokens.spacing.lg

    MHint {
        visible: Chrome.lightEffects
        key: "settings.hints.lightEffects"
        Layout.fillWidth: true
    }
    MField {
        labelKey: "settings.layouts.title"
        hintKey: "settings.layouts.hint"
        MSegmented {
            value: WorkspaceLayout.defaultLayout
            model: [
                { value: "dwindle", titleKey: "settings.layouts.dwindle" },
                { value: "master", titleKey: "settings.layouts.master" },
                { value: "scrolling", titleKey: "settings.layouts.scrolling" }
            ]
            onSelected: (v) => ConfigWrite.set("windows.layout", v)
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.md
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            MText {
                key: "settings.layouts.snap"
                styleName: "titleSmall"
                Layout.fillWidth: true
            }
            MHint {
                key: "settings.layouts.snapHint"
                Layout.fillWidth: true
            }
        }
        MSwitch {
            checked: Config.windows.snap !== false
            onToggled: (v) => ConfigWrite.set("windows.snap", v)
        }
    }
    MField {
        labelKey: "settings.fields.transparency"
        MSlider {
            enabled: !Chrome.lightEffects
            from: 40
            to: 100
            showValue: true
            suffix: "%"
            value: Math.round((Config.design.transparency ?? 0.85) * 100)
            onCommitted: (v) => ConfigWrite.set("design.transparency", Math.round(v) / 100)
        }
    }
    MField {
        labelKey: "settings.fields.windowOpacity"
        MSlider {
            enabled: !Chrome.lightEffects
            from: 0
            to: 100
            value: Math.round((Config.windows?.opacity ?? 1) * 100)
            showValue: true
            suffix: "%"
            onMoved: (v) => Hypr.setWindowOpacity(Math.round(v) / 100)
            onCommitted: (v) => ConfigWrite.set("windows.opacity", Math.round(v) / 100)
        }
    }
    MField {
        labelKey: "settings.fields.cornerRounding"
        MSlider {
            from: 50
            to: 150
            showValue: true
            suffix: "%"
            value: Math.round((Config.design.cornerRounding ?? 1) * 100)
            onMoved: (v) => {
                const n = Math.round(v) / 100;
                Hypr.keyword("decoration:rounding", String(Math.floor(16 * n)));
            }
            onCommitted: (v) => ConfigWrite.set("design.cornerRounding", Math.round(v) / 100)
        }
    }

    MField {
        labelKey: "settings.fields.gapsIn"
        MSlider {
            from: 0
            to: 24
            decimals: 0
            value: Config.windows?.gapsIn ?? 5
            showValue: true
            onMoved: (v) => Hypr.keyword("general:gaps_in", String(Math.round(v)))
            onCommitted: (v) => ConfigWrite.set("windows.gapsIn", Math.round(v))
        }
    }
    MField {
        labelKey: "settings.fields.gapsTop"
        MSlider {
            from: 0
            to: 40
            decimals: 0
            value: Config.windows?.gapsTop ?? Config.windows?.gapsOut ?? 10
            showValue: true
            onMoved: (v) => Hypr.setGapsOut(Config.windows, ({ gapsTop: v }))
            onCommitted: (v) => ConfigWrite.set("windows.gapsTop", Math.round(v))
        }
    }
    MField {
        labelKey: "settings.fields.gapsBottom"
        MSlider {
            from: 0
            to: 40
            decimals: 0
            value: Config.windows?.gapsBottom ?? Config.windows?.gapsOut ?? 10
            showValue: true
            onMoved: (v) => Hypr.setGapsOut(Config.windows, ({ gapsBottom: v }))
            onCommitted: (v) => ConfigWrite.set("windows.gapsBottom", Math.round(v))
        }
    }
}
