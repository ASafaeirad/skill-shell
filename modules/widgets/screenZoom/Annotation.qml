pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import "geometry.js" as Geometry

Item {
    id: root

    required property var mark
    readonly property color contrast: ColorUtils.isDark(mark.ink) ? Appearance.colors.colOnScrim : Appearance.m3colors.m3shadow

    // Marks use the pen and type sizes selected at the zoom level where they were made.
    scale: 1 / mark.zoom
    transformOrigin: Item.TopLeft
    x: mark.x
    y: mark.y

    function hit(surface, px, py) {
        const point = mapFromItem(surface, px, py);
        if (label.visible)
            return label.contains(point);
        return Geometry.nearStroke(mark.points, point.x, point.y, mark.weight / 2 + Appearance.spacing.xs * mark.zoom / parent.scale);
    }

    // A contrasting edge keeps the ink readable across light and dark windows.
    Shape {
        visible: root.mark.points.length > 1
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.contrast
            strokeWidth: root.mark.weight + 2 * Appearance.sizes.m3OutlineWidth
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathPolyline { path: root.mark.points }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.mark.ink
            strokeWidth: root.mark.weight
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathPolyline { path: root.mark.points }
        }
    }

    Rectangle {
        visible: root.mark.points.length === 1
        width: root.mark.weight + 2 * border.width
        height: width
        x: -width / 2
        y: -height / 2
        radius: width / 2
        color: root.mark.ink
        border.color: root.contrast
        border.width: Appearance.sizes.m3OutlineWidth
    }

    StyledText {
        id: label
        visible: root.mark.tool === "text"
        text: root.mark.text ?? ""
        textFormat: Text.PlainText
        width: Math.min(implicitWidth, root.mark.textWidth ?? 0)
        wrapMode: Text.Wrap
        color: root.mark.ink
        style: Text.Outline
        styleColor: root.contrast
        font.pixelSize: root.mark.textSize
        shouldUseNumberFont: false
    }
}
