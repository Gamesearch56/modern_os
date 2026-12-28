import QtQuick
import QtQuick.Layouts
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"
import "."

ColumnLayout {
    id: root

    spacing: Tokens.spacing.md

    readonly property bool kdeOn: Config.kdeconnect.enabled
    onKdeOnChanged: KdeConnect.watching = root.kdeOn

    Component.onCompleted: KdeConnect.watching = Config.kdeconnect.enabled

    function closeOverlays(): bool {
        return keyring.closeOverlays();
    }

    MSectionHeader {
        key: "settings.privacy.notifications"
        topMargin: 0
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.md
        MText {
            key: "notifications.dnd"
            styleName: "bodyMedium"
            color: Colors.color.onSurfaceVariant
            Layout.fillWidth: true
        }
        MSwitch {
            checked: Notifications.dnd
            onToggled: (v) => Notifications.dnd = v
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.md
        MText {
            key: "settings.privacy.quietHours"
            styleName: "bodyMedium"
            color: Colors.color.onSurfaceVariant
            Layout.fillWidth: true
        }
        MSwitch {
            checked: !!(Config.general.dndSchedule.enabled)
            onToggled: (v) => ConfigWrite.set("general.dndSchedule.enabled", v)
        }
    }
    RowLayout {
        visible: !!(Config.general.dndSchedule.enabled)
        Layout.fillWidth: true
        spacing: Tokens.spacing.md

        MField {
            Layout.fillWidth: true
            labelKey: "settings.fields.dndFrom"
            MTextField {
                id: fromField
                text: Config.general.dndSchedule.from
                onAccepted: ConfigWrite.set("general.dndSchedule.from", text)
                onFocusedChanged: {
                    if (!fromField.focused)
                        ConfigWrite.set("general.dndSchedule.from", fromField.text);
                }
            }
        }
        MField {
            Layout.fillWidth: true
            labelKey: "settings.fields.dndTo"
            MTextField {
                id: toField
                text: Config.general.dndSchedule.to
                onAccepted: ConfigWrite.set("general.dndSchedule.to", text)
                onFocusedChanged: {
                    if (!toField.focused)
                        ConfigWrite.set("general.dndSchedule.to", toField.text);
                }
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.md
        MText {
            key: "settings.privacy.bannerDuration"
            styleName: "bodyMedium"
            color: Colors.color.onSurfaceVariant
            Layout.preferredWidth: Tokens.spacing.xxl * 8
        }
        MSlider {
            Layout.fillWidth: true
            from: 2
            to: 15
            value: (Config.general.notificationTimeoutMs ?? 6000) / 1000
            showValue: true
            onCommitted: (v) => ConfigWrite.set("general.notificationTimeoutMs", Math.round(v) * 1000)
        }
    }

    MSectionHeader {
        key: "settings.privacy.clipboard"
        topMargin: Tokens.spacing.xxl
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.md
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            MText {
                key: "settings.privacy.clipboardHistory"
                styleName: "bodyMedium"
                color: Colors.color.onSurfaceVariant
                Layout.fillWidth: true
            }
            MText {
                key: "settings.privacy.clipboardHint"
                styleName: "bodySmall"
                color: Colors.color.onSurfaceVariant
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }
        MSwitch {
            checked: Clipboard.enabled
            onToggled: (v) => ConfigWrite.set("clipboard.enabled", v)
        }
    }
    RowLayout {
        Layout.fillWidth: true
        visible: Clipboard.enabled
        spacing: Tokens.spacing.md
        MText {
            key: "settings.privacy.clipboardKeep"
            styleName: "bodyMedium"
            color: Colors.color.onSurfaceVariant
            Layout.preferredWidth: Tokens.spacing.xxl * 8
        }
        MSlider {
            Layout.fillWidth: true
            from: 10
            to: 500
            value: Clipboard.maxItems
            showValue: true
            onCommitted: (v) => ConfigWrite.set("clipboard.maxItems", Math.round(v / 10) * 10)
        }
    }
    MButton {
        kind: "text"
        key: "settings.privacy.clipboardClear"
        iconName: "edit-clear-all-symbolic"
        onClicked: Clipboard.wipe()
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.xl
        spacing: Tokens.spacing.md
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            MText {
                key: "settings.privacy.indicators"
                styleName: "bodyMedium"
                color: Colors.color.onSurfaceVariant
                Layout.fillWidth: true
            }
            MText {
                key: "settings.privacy.indicatorsHint"
                styleName: "bodySmall"
                color: Colors.color.onSurfaceVariant
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }
        MSwitch {
            checked: Config.privacyIndicators.enabled !== false
            onToggled: (v) => ConfigWrite.set("privacyIndicators.enabled", v)
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.md
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            MText {
                key: "settings.privacy.mediaOnLock"
                styleName: "bodyMedium"
                color: Colors.color.onSurfaceVariant
                Layout.fillWidth: true
            }
            MText {
                key: "settings.privacy.mediaOnLockHint"
                styleName: "bodySmall"
                color: Colors.color.onSurfaceVariant
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }
        MSwitch {
            checked: Config.design.bootScreen.mediaOnLock !== false
            onToggled: (v) => ConfigWrite.set("design.bootScreen.mediaOnLock", v)
        }
    }
    KeyringRow {
        id: keyring
        Layout.fillWidth: true
    }

    MSectionHeader {
        key: "settings.privacy.census"
        topMargin: Tokens.spacing.xxl
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.md
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            MText {
                key: "settings.privacy.censusHint"
                styleName: "bodySmall"
                color: Colors.color.onSurfaceVariant
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }
        MSwitch {
            checked: !!(Config.census && Config.census.enabled)
            onToggled: (v) => ConfigWrite.set("census.enabled", v)
        }
    }

    MSectionHeader {
        key: "settings.privacy.connectedServices"
        topMargin: Tokens.spacing.xxl
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.md
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            MText {
                key: "settings.fields.kdeconnectEnabled"
                styleName: "bodyMedium"
                color: Colors.color.onSurfaceVariant
                Layout.fillWidth: true
            }
            MText {
                value: root.kdeOn && KdeConnect.connectedCount > 0
                    ? I18n.t("kdeconnect.connected", ({ count: KdeConnect.connectedCount }))
                    : I18n.t("kdeconnect.off")
                styleName: "bodySmall"
                color: Colors.color.onSurfaceVariant
                Layout.fillWidth: true
            }
        }
        MSwitch {
            checked: root.kdeOn
            onToggled: (v) => ConfigWrite.set("kdeconnect.enabled", v)
        }
    }
}
