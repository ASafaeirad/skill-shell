// Run with qmltestrunner -platform offscreen -input tests/tst_annotation_geometry.qml
import QtQuick
import QtTest
import "../modules/widgets/screenZoom/geometry.js" as Geometry

TestCase {
    name: "AnnotationGeometry"

    function test_reverseSquare() {
        const points = Geometry.outline("rect", -100, -60, 4, true);
        compare(points[2], Qt.point(-100, -100));
        compare(points[0], points[points.length - 1]);
        verify(Geometry.nearStroke(points, -50, -98, 3));
        verify(!Geometry.nearStroke(points, -50, -50, 3));
    }

    function test_circle() {
        const points = Geometry.outline("ellipse", 70, 120, 4, true);
        verify(Geometry.nearStroke(points, 60, 0, 1));
        verify(Geometry.nearStroke(points, 120, 60, 1));
        verify(!Geometry.nearStroke(points, 60, 60, 1));
    }

    function test_snappedArrow() {
        const points = Geometry.outline("arrow", -80, 95, 4, true);
        fuzzyCompare(points[1].x, -points[1].y, 0.001);
        fuzzyCompare(Math.hypot(points[1].x, points[1].y), Math.hypot(80, 95), 0.001);
        for (const tip of [points[2], points[4]])
            verify(Geometry.nearStroke(points, tip.x, tip.y, 1));
    }

    function test_shortArrow() {
        const points = Geometry.outline("arrow", 2, 0, 8, false);
        verify(points[2].x > 0 && points[2].x < 2);
        verify(points[4].x > 0 && points[4].x < 2);
    }

    function test_strokeEndpoints() {
        const dot = [Qt.point(0, 0)];
        verify(Geometry.nearStroke(dot, 3, 4, 5));
        verify(!Geometry.nearStroke(dot, 5, 5, 5));
        const line = Geometry.outline("line", 50, 0, 4, false);
        verify(Geometry.nearStroke(line, 25, 1, 2));
        verify(!Geometry.nearStroke(line, 55, 0, 2));
    }
}
