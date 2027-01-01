// Use the same local coordinates for rendering and hit testing, including arrowheads.
function outline(tool, dx, dy, width, constrain) {
    const origin = Qt.point(0, 0);
    const length = Math.hypot(dx, dy);
    if (constrain) {
        if (tool === "rect" || tool === "ellipse") {
            const side = Math.max(Math.abs(dx), Math.abs(dy));
            dx = dx < 0 ? -side : side;
            dy = dy < 0 ? -side : side;
        } else {
            const step = Math.PI / 4;
            const angle = Math.round(Math.atan2(dy, dx) / step) * step;
            dx = Math.cos(angle) * length;
            dy = Math.sin(angle) * length;
        }
    }

    const end = Qt.point(dx, dy);
    if (tool === "rect")
        return [origin, Qt.point(dx, 0), end, Qt.point(0, dy), origin];

    if (tool === "ellipse") {
        // Keep the error below a pixel even for a screen-sized ellipse.
        const count = Math.max(16, Math.ceil(Math.PI * Math.sqrt(Math.max(Math.abs(dx), Math.abs(dy)))));
        const points = [];
        for (let i = 0; i < count; ++i) {
            const angle = i * 2 * Math.PI / count;
            points.push(Qt.point(dx * (1 + Math.cos(angle)) / 2, dy * (1 + Math.sin(angle)) / 2));
        }
        points.push(points[0]);
        return points;
    }

    if (tool === "arrow" && length > 0) {
        const scale = Math.min(0.45, width * 5 / length);
        const x = dx * scale;
        const y = dy * scale;
        return [origin, end, Qt.point(dx - x + y / 2, dy - y - x / 2), end,
                Qt.point(dx - x - y / 2, dy - y + x / 2)];
    }
    return [origin, end];
}

function nearStroke(points, x, y, radius) {
    for (let i = 0; i < points.length; ++i) {
        const a = points[i];
        const b = points[i + 1] ?? a;
        const dx = b.x - a.x;
        const dy = b.y - a.y;
        const length2 = dx * dx + dy * dy;
        const t = length2 ? Math.max(0, Math.min(1, ((x - a.x) * dx + (y - a.y) * dy) / length2)) : 0;
        if (Math.hypot(x - a.x - t * dx, y - a.y - t * dy) <= radius)
            return true;
    }
    return false;
}
