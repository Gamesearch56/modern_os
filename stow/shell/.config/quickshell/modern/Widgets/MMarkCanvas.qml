import QtQuick
import "../Commons"
import "markops.js" as Ops

// Paints marks given in picture units onto the picture's place on
// screen: `area` is where the picture sits, `factor` its scale.
Canvas {
    id: root

    property var marks: []
    property rect area: Qt.rect(0, 0, 0, 0)
    property real factor: 1

    renderStrategy: Canvas.Cooperative
    onMarksChanged: root.requestPaint()
    onAreaChanged: root.requestPaint()
    onFactorChanged: root.requestPaint()
    onWidthChanged: root.requestPaint()
    onHeightChanged: root.requestPaint()

    onPaint: {
        const ctx = root.getContext("2d");
        ctx.reset();
        if (!root.marks.length || !(root.factor > 0))
            return;
        ctx.save();
        ctx.beginPath();
        ctx.rect(root.area.x, root.area.y, root.area.width, root.area.height);
        ctx.clip();
        ctx.translate(root.area.x, root.area.y);
        ctx.scale(root.factor, root.factor);
        for (let i = 0; i < root.marks.length; i++)
            Ops.paint(ctx, root.marks[i], Typography.family.ui);
        ctx.restore();
    }
}
