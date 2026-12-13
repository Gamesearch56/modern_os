import Quickshell
import Quickshell.Wayland
import QtQuick
import "../../Commons"
import "../../Services"

// First-run tour (Services/Tour): a dimmed, blurred backdrop that leaves
// clear what the step is about (Backdrop), and the card beside it. Only
// the card takes clicks; everything around it stays usable, so the part
// of the desktop a step opened can be tried right away.
Scope {
    LazyLoader {
        active: Tour.active
        Backdrop {}
    }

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

            SpotRect {
                id: spot
                width: win.width
                height: win.height
            }

            // Next to what the step is about (the bar, the control panel,
            // the capture toolbar); otherwise above the dock, in the middle
            // or at the left when the middle is taken (the launcher).
            Card {
                id: card
                readonly property string _place: String(Tour.step.place || "")
                readonly property real _gap: Tokens.spacing.lg
                readonly property real _inset: BarLayout.windowInset
                readonly property string _bar: BarLayout.position
                // The control panel: its width and its gap to the screen side.
                readonly property real _panelW: Tokens.spacing.xxl * 16
                readonly property real _panelGap: BarLayout.endGap ?? Tokens.spacing.md
                readonly property real _aboveDock: parent.height - height - DockLayout.cross - DockLayout.screenGap - Tokens.spacing.xxl

                width: card._place === "left" || card._place === "controlCenter" || Tour.mark === "window"
                    ? Math.min((parent.width - Tokens.spacing.xxl * 2) / 4, Tokens.panel.dialogWidth)
                    : Math.min(parent.width - Tokens.spacing.xxl * 2, Tokens.panel.dialogWide)
                // Beside the marked window, on the side with room; over its
                // lower part when it fills the screen.
                readonly property var _side: {
                    const r = Tour.mark === "window" ? spot.rect : null;
                    if (!r)
                        return null;
                    const g = card._gap, W = parent.width, H = parent.height, w = width, h = height;
                    const y = Math.max(card._inset + g, Math.min(r.y + (r.h - h) / 2, H - h - g));
                    if (r.x + r.w + g + w <= W - g)
                        return { x: r.x + r.w + g, y: y };
                    if (r.x - g - w >= g)
                        return { x: r.x - g - w, y: y };
                    if (r.y + r.h + g + h <= H - g)
                        return { x: (W - w) / 2, y: r.y + r.h + g };
                    return { x: (W - w) / 2, y: Math.min(card._aboveDock, r.y + r.h - h - g) };
                }
                Behavior on x { NumberAnimation { duration: Motion.mediumMs; easing.bezierCurve: Motion.easingEmphasized } }
                Behavior on y { NumberAnimation { duration: Motion.mediumMs; easing.bezierCurve: Motion.easingEmphasized } }
                x: {
                    if (card._side)
                        return card._side.x;
                    const mid = (parent.width - width) / 2;
                    switch (card._place) {
                    case "left":
                        return Tokens.spacing.xxl;
                    case "bar":
                        return card._bar === "left" ? card._inset + card._gap
                            : card._bar === "right" ? parent.width - card._inset - width - card._gap : mid;
                    case "controlCenter": {
                        const side = card._panelGap + card._panelW + card._gap;
                        if (card._bar === "left")
                            return card._inset + side;
                        return parent.width - (card._bar === "right" ? card._inset : 0) - side - width;
                    }
                    }
                    return mid;
                }
                y: {
                    if (card._side)
                        return card._side.y;
                    switch (card._place) {
                    case "bar":
                        return card._bar === "top" ? card._inset + card._gap
                            : card._bar === "bottom" ? parent.height - card._inset - height - card._gap
                            : (parent.height - height) / 2;
                    case "controlCenter":
                        return card._bar === "bottom" ? parent.height - card._inset - height
                            : (card._bar === "top" ? card._inset : 0) + Tokens.spacing.xs;
                    case "toolbar":
                        return Math.max(card._inset, Screenshot.toolbarBottom) + card._gap;
                    }
                    return card._aboveDock;
                }
                focus: true
            }
        }
    }
}
