import QtQuick
import qs.modules.common
import qs.modules.common.functions

/*
 * Simple one value line graph. Values are in the 0-1 range.
 *
 * lineWidth, dashed: the line's stroke. fillOpacity 0 draws the line alone,
 * for a second series over another graph.
 * gridLines: dashed horizontal guides that split the height evenly.
 */
Canvas {
    id: root

    enum Alignment { Left, Right }

    required property list<real> values
    property int points: values.length
    property color color: Appearance.colors.colPrimary
    property real fillOpacity: 0.5
    property real lineWidth: 2
    property bool dashed: false
    property int gridLines: 0
    property color gridColor: Appearance.colors.colOutlineVariant
    property var alignment: Graph.Alignment.Left

    onValuesChanged: root.requestPaint()
    onColorChanged: root.requestPaint()
    onWidthChanged: root.requestPaint()
    onHeightChanged: root.requestPaint()
    onPaint: {
        var ctx = getContext("2d")
        ctx.clearRect(0, 0, width, height)

        if (root.gridLines > 0) {
            ctx.save()
            ctx.strokeStyle = root.gridColor
            ctx.lineWidth = 1
            ctx.setLineDash([2, 4])
            for (var g = 1; g <= root.gridLines; ++g) {
                var gy = Math.round(height * g / (root.gridLines + 1)) + 0.5
                ctx.beginPath()
                ctx.moveTo(0, gy)
                ctx.lineTo(width, gy)
                ctx.stroke()
            }
            ctx.restore()
        }

        if (!root.values || root.values.length < 2)
            return

        var n = root.points
        var dx = width / (n - 1)
        ctx.strokeStyle = root.color
        ctx.fillStyle = ColorUtils.transparentize(root.color, 1 - root.fillOpacity)
        ctx.lineWidth = root.lineWidth
        ctx.lineJoin = "round"
        ctx.setLineDash(root.dashed ? [4, 3] : [])
        ctx.beginPath()
        var started = false
        var firstX = 0
        for (var i = 0; i < n; ++i) {
            var valueIndex = (root.alignment === Graph.Alignment.Right) ? root.values.length - n + i : i
            if (valueIndex < 0 || valueIndex >= root.values.length) {
                continue; // No data for this point
            }
            var x = i * dx
            var norm = Math.max(0, Math.min(1, root.values[valueIndex]))
            var y = height - norm * height
            if (!started) {
                started = true
                firstX = x
                ctx.moveTo(x, y)
            } else {
                ctx.lineTo(x, y)
            }
        }
        ctx.stroke()
        if (root.fillOpacity > 0) {
            ctx.lineTo(width, height)
            ctx.lineTo(firstX, height)
            ctx.closePath()
            ctx.fill()
        }
    }
}
