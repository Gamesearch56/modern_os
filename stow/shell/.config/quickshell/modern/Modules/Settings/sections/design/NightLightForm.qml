import QtQuick
import QtQuick.Layouts
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"
import "../../../../Services/nightLight.js" as Sched

// Settings → Design → Night light: warmer colours in the evening, by hand
// or on a schedule, and how warm.
ColumnLayout {
    id: root
    Layout.fillWidth: true
    spacing: Tokens.spacing.lg

    readonly property var _times: Sched.choices()

    // Without hyprsunset nothing can change the colours: offer it.
    RowLayout {
        visible: !NightLight.available
        Layout.fillWidth: true
        spacing: Tokens.spacing.md
        MHint {
            key: Passwd.canManage ? "nightLight.missingHint" : "nightLight.missingAdmin"
            Layout.fillWidth: true
        }
        MButton {
            visible: Passwd.canManage
            kind: "tonal"
            key: NightLight.installing ? "nightLight.installing" : "nightLight.install"
            enabled: !NightLight.installing
            onClicked: NightLight.installHyprsunset()
        }
    }

    ColumnLayout {
        enabled: NightLight.available
        opacity: enabled ? 1 : Tokens.dimmedOpacity
        Layout.fillWidth: true
        spacing: Tokens.spacing.lg

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.md
            MText {
                key: "nightLight.now"
                styleName: "titleSmall"
                Layout.fillWidth: true
            }
            MSwitch {
                checked: NightLight.active
                onToggled: () => NightLight.toggle()
            }
        }

        // Off and not on a schedule: only the switch. Turning it on
        // brings back when and how warm.
        MField {
            visible: NightLight.active || NightLight.scheduled
            labelKey: "nightLight.when"
            MSegmented {
                value: NightLight.scheduled ? "schedule" : "manual"
                model: [
                    { value: "manual", titleKey: "nightLight.manual" },
                    { value: "schedule", titleKey: "nightLight.schedule" }
                ]
                onSelected: (v) => ConfigWrite.set("nightLight.schedule", v)
            }
        }

        RowLayout {
            visible: NightLight.scheduled
            Layout.fillWidth: true
            spacing: Tokens.spacing.md
            MField {
                Layout.fillWidth: true
                labelKey: "nightLight.fromLabel"
                MSelect {
                    model: root._times
                    value: NightLight.from
                    valueLabel: NightLight.from
                    onSelected: (v) => ConfigWrite.set("nightLight.from", String(v))
                }
            }
            MField {
                Layout.fillWidth: true
                labelKey: "nightLight.toLabel"
                MSelect {
                    model: root._times
                    value: NightLight.to
                    valueLabel: NightLight.to
                    onSelected: (v) => ConfigWrite.set("nightLight.to", String(v))
                }
            }
        }

        // Left is warmer: 6500 K is neutral, 2500 K very warm.
        MField {
            visible: NightLight.active || NightLight.scheduled
            labelKey: "nightLight.warmth"
            MSlider {
                from: 2500
                to: 6000
                value: NightLight.temperature
                showValue: true
                suffix: " K"
                onCommitted: (v) => ConfigWrite.set("nightLight.temperature", Math.round(v / 100) * 100)
            }
        }
    }
}
