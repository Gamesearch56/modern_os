import Quickshell
import QtQuick
import "../../Commons"
import "../../Services"

Scope {
    Connections {
        target: Screenshot
        function onCaptured(path) {
            const copied = Config.screenshots.copyToClipboard ?? true;
            Notifications.toastEdit(
                I18n.t("screenshot.saved"),
                copied ? I18n.t("screenshot.copied") : I18n.t("screenshot.savedHint"),
                path
            );
        }
    }

    Connections {
        target: Recording
        function onSaved(path) {
            Notifications.toastEdit(
                I18n.t("recording.saved"),
                I18n.t("recording.savedHint"),
                path
            );
        }
        function onFailed() {
            Notifications.toast(I18n.t("recording.failed"), "");
        }
    }

    Variants {
        model: Quickshell.screens

        LazyLoader {
            id: hudLoader
            required property var modelData
            active: Screenshot.hudOpen && !Recording.active && !Recording.arming

            Hud {
                screen: hudLoader.modelData
            }
        }
    }

    Variants {
        model: Quickshell.screens

        LazyLoader {
            id: recLoader
            required property var modelData
            active: Recording.active || Recording.introShown

            RecordingBar {
                screen: recLoader.modelData
            }
        }
    }
}
