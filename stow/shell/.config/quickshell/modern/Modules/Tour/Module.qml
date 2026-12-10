import Quickshell
import Quickshell.Wayland
import QtQuick
import "../../Commons"
import "../../Services"

// First-run tour (Services/Tour): a card near the bottom of the screen,
// and an outline around the bar or the dock when a step is about them.
// Only the card takes clicks; everything around it stays usable, so the
// part of the desktop a step opened can be tried right away.
Scope {
    LazyLoader {
        // Re-created per step that opens something, so it maps last and
        // sits above what that step opened.
        active: Tour.active && Tour.cardShown

        PanelWindow {
            id: win
            screen: Tour.screen
            color: "transparent"
            anchors.top: true
            anchors.left: true
            anchors.right: true
            anchors.bottom: true
            exclusionMode: ExclusionMode.Ignore
            aboveWindows: true
            // A panel the step opened keeps the keyboard; Enter and Esc
            // work on the card in the other steps.
            focusable: !Tour.panelStep
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "modern-tour"
            mask: Region {
                item: card
            }

            Component.onCompleted: Popups.tourHost = win
            Component.onDestruction: {
                if (Popups.tourHost === win)
                    Popups.tourHost = null;
            }

            Marks {
                anchors.fill: parent
                mark: String(Tour.step.mark || "")
            }

            // Above the dock in the middle, or at the left edge when the
            // middle is taken (the launcher).
            Card {
                id: card
                readonly property bool _left: Tour.step.place === "left"
                x: card._left ? Tokens.spacing.xxl : (parent.width - width) / 2
                y: card._left ? (parent.height - height) / 2
                    : parent.height - height - DockLayout.cross - DockLayout.screenGap - Tokens.spacing.xxl
                width: card._left ? Math.min((parent.width - Tokens.spacing.xxl * 2) / 4, Tokens.panel.dialogWidth)
                    : Math.min(parent.width - Tokens.spacing.xxl * 2, Tokens.panel.dialogWide)
                focus: true
            }
        }
    }
}
