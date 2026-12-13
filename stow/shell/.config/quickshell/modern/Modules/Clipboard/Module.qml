import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import "../../Commons"
import "../../Services"

// Clipboard history (SUPER + SHIFT + V): a card in the middle of the
// focused screen. Type to filter, Up/Down to pick, Enter copies the entry
// back (then Ctrl+V pastes it), Shift+Delete forgets it, Esc closes.
Scope {
    id: root

    function _focusedScreen(): var {
        const n = Hypr.focusedMonitorName();
        const screens = Quickshell.screens;
        for (let i = 0; i < screens.length; i++) {
            if (screens[i].name === n)
                return screens[i];
        }
        return screens.length ? screens[0] : null;
    }

    LazyLoader {
        active: Clipboard.open

        PanelWindow {
            id: win
            visible: Clipboard.open
            screen: root._focusedScreen()
            color: "transparent"
            anchors.top: true
            anchors.left: true
            anchors.right: true
            anchors.bottom: true
            exclusionMode: ExclusionMode.Ignore
            focusable: true
            aboveWindows: true
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "modern-clipboard"

            Panel {
                id: panel
                anchors.fill: parent
                onClosed: Clipboard.hide()
            }

            HyprlandFocusGrab {
                id: keyGrab
                windows: Popups.grabWindows(win, win.screen)
                onCleared: {
                    // The tour closes it itself (its card clears the grab).
                    if (Clipboard.open && !Tour.active)
                        Clipboard.hide();
                }
            }

            Shortcut {
                sequence: "Escape"
                context: Qt.ApplicationShortcut
                onActivated: Clipboard.hide()
            }
            Shortcut {
                sequence: "Shift+Delete"
                context: Qt.ApplicationShortcut
                onActivated: panel.removeCurrent()
            }

            Component.onCompleted: Qt.callLater(() => {
                if (!Clipboard.open)
                    return;
                keyGrab.active = true;
                panel.focusSearch();
            })
        }
    }
}
