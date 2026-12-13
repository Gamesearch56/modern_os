// Island chrome: wallpaper `surface` at design.transparency (same glass
// as the control panel). Hover/active live on the inner hit target —
// never on this pill — so padding cannot light up without a click.
import QtQuick
import QtQuick.Layouts
import "../../Commons"

Item {
    id: root

    property bool empty: false
    property bool vertical: false
    property bool singleHit: true

    visible: !root.empty
    clip: true
    // The widgets lay out at BarLayout.height and are drawn scaled
    // (Settings → Bar → Höhe); the pill is their scaled size.
    readonly property real _s: BarLayout.scale
    implicitHeight: Math.round((root.vertical ? Math.max(BarLayout.height, inner.implicitHeight) : BarLayout.height) * root._s)
    implicitWidth: Math.round((root.vertical ? BarLayout.height : Math.max(BarLayout.height, inner.implicitWidth)) * root._s)
    // Parent is a layout. Hints follow the pill so a late chip width
    // pushes the neighbors over instead of drawing under them.
    Layout.preferredWidth: implicitWidth
    Layout.preferredHeight: implicitHeight
    Layout.fillWidth: false
    Layout.fillHeight: false

    default property alias extra: inner.data

    Rectangle {
        anchors.fill: parent
        radius: Tokens.radius.full
        color: Colors.color.surface
        opacity: Chrome.washOpacity
    }

    Rectangle {
        anchors.fill: parent
        radius: Tokens.radius.full
        color: Colors.color.primary
        opacity: Tokens.chromaWash * Chrome.washOpacity
    }

    Rectangle {
        anchors.fill: parent
        radius: Tokens.radius.full
        color: Colors.color.scrim
        opacity: Tokens.chromaDim * Chrome.washOpacity
    }

    Rectangle {
        anchors.fill: parent
        radius: Tokens.radius.full
        color: "transparent"
        border.width: Tokens.stroke.hairline
        border.color: Colors.color.outlineVariant
    }

    // Positioner, not GridLayout: a layout assigns child widths and
    // drops a width binding, which left the battery slot at 0.
    Grid {
        id: inner
        // Centred across the bar, from the start along it, then scaled
        // from the top-left corner (input follows the transform).
        x: root.vertical ? (root.width - inner.implicitWidth * root._s) / 2 : 0
        y: root.vertical ? 0 : (root.height - inner.implicitHeight * root._s) / 2
        // Read by popups placing themselves under a widget. A plain
        // property: reading `transform` in a binding warned on every
        // re-evaluation (a non-bindable list).
        readonly property real barScale: root._s
        transform: Scale {
            xScale: root._s
            yScale: root._s
        }
        columns: root.vertical ? 1 : 32
        rows: root.vertical ? 32 : 1
        columnSpacing: 0
        rowSpacing: 0
    }
}
