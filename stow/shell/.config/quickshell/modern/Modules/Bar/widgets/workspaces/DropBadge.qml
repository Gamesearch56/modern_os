import Quickshell
import Quickshell.Wayland
import QtQuick
import "../../../../Commons"
import "../../../../Services"
import "../../../../Widgets"

// The dragged window is hidden over a chip. Name the drop target above
// the bar so the pointer still shows where it will land.
PanelWindow {
    id: badge

    property var barScreen: null

    readonly property var mon: Hypr.monitorForScreen(badge.barScreen)
    readonly property bool here: {
        const m = badge.mon;
        if (!m || WorkspaceDrop.hoverId <= 0)
            return false;
        const x = WorkspaceDrop.hoverX;
        const y = WorkspaceDrop.hoverY;
        return x >= m.x && y >= m.y && x < m.x + m.width && y < m.y + m.height;
    }
    readonly property point _at: {
        const m = badge.mon;
        if (!m)
            return Qt.point(0, 0);
        const gap = Tokens.spacing.md;
        const localX = WorkspaceDrop.hoverX - m.x;
        const localY = WorkspaceDrop.hoverY - m.y;
        const w = card.implicitWidth;
        const h = card.implicitHeight;
        const edge = BarLayout.position;
        let x = localX + (WorkspaceDrop.hoverW - w) / 2;
        let y = localY + WorkspaceDrop.hoverH + gap;
        if (edge === "bottom")
            y = localY - h - gap;
        else if (edge === "left") {
            x = localX + WorkspaceDrop.hoverW + gap;
            y = localY + (WorkspaceDrop.hoverH - h) / 2;
        } else if (edge === "right") {
            x = localX - w - gap;
            y = localY + (WorkspaceDrop.hoverH - h) / 2;
        }
        const sw = m.width;
        const sh = m.height;
        return Qt.point(Math.max(gap, Math.min(x, sw - w - gap)),
            Math.max(gap, Math.min(y, sh - h - gap)));
    }

    visible: badge.here
    screen: badge.barScreen
    color: "transparent"
    anchors.top: true
    anchors.left: true
    implicitWidth: card.implicitWidth
    implicitHeight: card.implicitHeight
    margins.left: badge._at.x
    margins.top: badge._at.y
    exclusionMode: ExclusionMode.Ignore
    focusable: false
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "modern-workspace-drop"

    Rectangle {
        id: card
        implicitWidth: label.implicitWidth + Tokens.spacing.lg * 2
        implicitHeight: label.implicitHeight + Tokens.spacing.md * 2
        radius: Tokens.radius.large
        color: Colors.color.primaryContainer
        border.color: Colors.color.primary
        border.width: Tokens.stroke.focus

        MText {
            id: label
            anchors.centerIn: parent
            styleName: "titleSmall"
            color: Colors.color.onPrimaryContainer
            key: WorkspaceDrop.hoverAdd ? "bar.workspaceDropAdd" : "bar.workspaceDrop"
            params: ({ id: WorkspaceDrop.hoverId })
        }
    }
}
