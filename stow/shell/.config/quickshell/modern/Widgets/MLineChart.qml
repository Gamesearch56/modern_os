// A history graph: one or two lines over the last `capacity` samples,
// newest on the right, the first filled. `maxValue` fixes the top (100
// for percentages); 0 scales to the highest value shown. Stateless: the
// caller keeps the samples.
import QtQuick
import "../Commons"

Item {
    id: root

    property var values: []
    property var values2: []
    property real maxValue: 100
    property int capacity: 60
    property color color: Colors.color.primary
    property color color2: Colors.color.tertiary
    property int gridLines: 3
    property bool showGrid: true
    property bool fill: true
    property real lineWidth: Tokens.stroke.focus

    // What a screen reader says for the graph (the caller words it).
    property string description: ""

    Accessible.role: Accessible.Chart
    Accessible.name: root.description
    implicitHeight: Tokens.spacing.xxl * 4
    implicitWidth: Tokens.spacing.xxl * 8

    readonly property real _top: {
        if (root.maxValue > 0)
            return root.maxValue;
        let m = 0;
        const all = (root.values || []).concat(root.values2 || []);
        for (let i = 0; i < all.length; i++)
            m = Math.max(m, Number(all[i]) || 0);
        return m > 0 ? m : 1;
    }

    onValuesChanged: canvas.requestPaint()
    onValues2Changed: canvas.requestPaint()
    onColorChanged: canvas.requestPaint()
    on_TopChanged: canvas.requestPaint()

    Rectangle {
        anchors.fill: parent
        radius: Tokens.radius.small
        color: "transparent"
        border.width: Tokens.stroke.hairline
        border.color: Colors.color.outlineVariant
    }

    Canvas {
        id: canvas
        anchors.fill: parent
        anchors.margins: Tokens.stroke.hairline
        antialiasing: true
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        function series(ctx, data, col, filled) {
            const w = width, h = height, n = Math.max(2, root.capacity);
            const pts = (data || []).slice(-n);
            if (pts.length < 2)
                return;
            const step = w / (n - 1);
            const x0 = w - (pts.length - 1) * step;
            const y = v => h - Math.max(0, Math.min(1, (Number(v) || 0) / root._top)) * (h - root.lineWidth) - root.lineWidth / 2;
            ctx.beginPath();
            ctx.moveTo(x0, y(pts[0]));
            for (let i = 1; i < pts.length; i++)
                ctx.lineTo(x0 + i * step, y(pts[i]));
            ctx.strokeStyle = String(col);
            ctx.lineWidth = root.lineWidth;
            ctx.lineJoin = "round";
            ctx.stroke();
            if (!filled)
                return;
            ctx.lineTo(w, h);
            ctx.lineTo(x0, h);
            ctx.closePath();
            ctx.globalAlpha = 0.18;
            ctx.fillStyle = String(col);
            ctx.fill();
            ctx.globalAlpha = 1;
        }

        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            if (width <= 0 || height <= 0)
                return;
            if (root.showGrid && root.gridLines > 0) {
                ctx.strokeStyle = String(Colors.color.outlineVariant);
                ctx.lineWidth = Tokens.stroke.hairline;
                ctx.globalAlpha = 0.5;
                for (let g = 1; g <= root.gridLines; g++) {
                    const gy = Math.round(height * g / (root.gridLines + 1)) + 0.5;
                    ctx.beginPath();
                    ctx.moveTo(0, gy);
                    ctx.lineTo(width, gy);
                    ctx.stroke();
                }
                ctx.globalAlpha = 1;
            }
            series(ctx, root.values, root.color, root.fill);
            series(ctx, root.values2, root.color2, false);
        }
    }
}
