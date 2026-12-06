.pragma library

// Geometry and painting for marks drawn on a picture or a video
// (Imageviewer and Mediaplayer edit mode). Marks are in the picture's own
// units; the canvas that paints them is already scaled to the picture.
// scripts/lib/viewer_edit.py draws the same marks with ImageMagick, so a
// mark looks the same before and after saving.

// Above this the pen keeps no extra point: the line stays smooth and the
// saved spec small.
const minStep = 1.5;
const highlightAlpha = 0.4;
const highlightScale = 4;
const pixelBlocks = 12;

function clamp(v, lo, hi) {
    return Math.max(lo, Math.min(hi, v));
}

// Any two corners, as x/y/w/h with a positive size.
function box(a, b) {
    return {
        x: Math.min(a.x, b.x),
        y: Math.min(a.y, b.y),
        w: Math.abs(b.x - a.x),
        h: Math.abs(b.y - a.y)
    };
}

function round1(v) {
    return Math.round(v * 10) / 10;
}

function roundBox(b) {
    return { x: round1(b.x), y: round1(b.y), w: round1(b.w), h: round1(b.h) };
}

// The arrow's shaft stops at the head's base, so a round line cap never
// pokes out past the tip.
function arrow(x0, y0, x1, y1, width) {
    const len = Math.hypot(x1 - x0, y1 - y0) || 1;
    const ux = (x1 - x0) / len;
    const uy = (y1 - y0) / len;
    const headLen = Math.min(len, Math.max(width * 4, 12));
    const half = headLen * 0.55;
    const bx = x1 - ux * headLen;
    const by = y1 - uy * headLen;
    const sx = x1 - ux * headLen * 0.8;
    const sy = y1 - uy * headLen * 0.8;
    return {
        points: [[round1(x0), round1(y0)], [round1(sx), round1(sy)]],
        head: [[round1(x1), round1(y1)],
               [round1(bx - uy * half), round1(by + ux * half)],
               [round1(bx + uy * half), round1(by - ux * half)]]
    };
}

// Runs of marks between pixelated areas. Each run is painted above the
// area that starts it, so the preview stacks the way the saved picture
// does: an area hides what came before it, not what came after.
function layers(marks) {
    const out = [{ pixelate: null, marks: [] }];
    for (let i = 0; i < marks.length; i++) {
        const m = marks[i];
        if (m.kind === "pixelate")
            out.push({ pixelate: m, marks: [] });
        else
            out[out.length - 1].marks.push(m);
    }
    return out;
}

function _rgba(color, alpha) {
    return Qt.rgba(color.r, color.g, color.b, alpha);
}

function paint(ctx, mark, family) {
    const ink = _rgba(Qt.color(mark.color), mark.alpha === undefined ? 1 : mark.alpha);
    ctx.lineCap = "round";
    ctx.lineJoin = "round";
    ctx.strokeStyle = ink;
    ctx.fillStyle = ink;
    ctx.lineWidth = mark.width || 1;
    ctx.beginPath();
    if (mark.kind === "path") {
        const p = mark.points;
        if (!p.length)
            return;
        ctx.moveTo(p[0][0], p[0][1]);
        for (let i = 1; i < p.length; i++)
            ctx.lineTo(p[i][0], p[i][1]);
        if (p.length === 1)
            ctx.lineTo(p[0][0] + 0.01, p[0][1]);
        ctx.stroke();
    } else if (mark.kind === "rect") {
        ctx.rect(mark.x, mark.y, mark.w, mark.h);
        ctx.stroke();
    } else if (mark.kind === "ellipse") {
        ctx.ellipse(mark.x, mark.y, mark.w, mark.h);
        ctx.stroke();
    } else if (mark.kind === "arrow") {
        ctx.moveTo(mark.points[0][0], mark.points[0][1]);
        ctx.lineTo(mark.points[1][0], mark.points[1][1]);
        ctx.stroke();
        ctx.beginPath();
        ctx.moveTo(mark.head[0][0], mark.head[0][1]);
        ctx.lineTo(mark.head[1][0], mark.head[1][1]);
        ctx.lineTo(mark.head[2][0], mark.head[2][1]);
        ctx.closePath();
        ctx.fill();
    } else if (mark.kind === "text") {
        ctx.font = Math.round(mark.size) + "px \"" + family + "\"";
        ctx.textBaseline = "top";
        ctx.fillText(mark.text, mark.x, mark.y);
    }
}
