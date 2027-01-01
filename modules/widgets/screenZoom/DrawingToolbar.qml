pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.common
import qs.modules.common.m3 as M3

M3.Toolbar {
    id: root

    required property bool canUndo
    required property bool canRedo
    required property bool canClear
    signal undo()
    signal redo()
    signal clearAll()
    signal dismiss()

    property string tool: "zoom"
    readonly property bool navigating: tool === "zoom" || tool === "spotlight"
    property int colorIndex: 0
    property int sizeIndex: 1
    property bool atBottom: false

    readonly property var tools: [
        { name: "zoom", icon: "zoom_in", label: "Zoom · Scroll to zoom, drag to pan, 0 to reset", key: "Z" },
        { name: "spotlight", icon: "highlight", label: "Spotlight · Scroll to resize", key: "D" },
        { name: "move", icon: "open_with", label: "Move", key: "V" },
        { name: "pen", icon: "draw", label: "Pen", key: "P" },
        { name: "line", icon: "horizontal_rule", label: "Line", key: "L" },
        { name: "arrow", icon: "north_east", label: "Arrow", key: "A" },
        { name: "rect", icon: "rectangle", label: "Rectangle", key: "R" },
        { name: "ellipse", icon: "circle", label: "Ellipse", key: "O" },
        { name: "text", icon: "title", label: "Text", key: "T" },
        { name: "erase", icon: "ink_eraser", label: "Erase object", key: "E" }
    ]
    readonly property var palette: [
        Appearance.colors.colError, Appearance.m3colors.m3success, Appearance.m3colors.term6,
        Appearance.colors.colOnScrim, Appearance.m3colors.m3shadow
    ]
    readonly property color ink: palette[colorIndex]
    readonly property real weight: Appearance.sizes.annotationStroke * [0.5, 1, 2][sizeIndex]
    readonly property real textSize: [Appearance.font.pixelSize.huge, Appearance.sizes.annotationTextSize, Appearance.font.pixelSize.timer][sizeIndex]

    Repeater {
        model: root.tools

        M3.IconButton {
            focusPolicy: Qt.NoFocus
            required property var modelData
            materialIcon: modelData.icon
            tooltip: modelData.label + " (" + modelData.key + ")"
            toggleable: true
            selected: root.tool === modelData.name
            selectedVariant: "tonal"
            onClicked: root.tool = modelData.name
        }
    }

    M3.Divider { vertical: true }

    Repeater {
        model: root.palette

        M3.IconButton {
            focusPolicy: Qt.NoFocus
            required property int index
            required property color modelData
            dotColor: modelData
            tooltip: "Ink " + (index + 1)
            toggleable: true
            selected: root.colorIndex === index
            selectedVariant: "tonal"
            onClicked: root.colorIndex = index
        }
    }

    M3.IconButton {
        focusPolicy: Qt.NoFocus
        materialIcon: "line_weight"
        iconSize: [Appearance.font.pixelSize.normal, Appearance.font.pixelSize.huge, Appearance.sizes.annotationTextSize][root.sizeIndex]
        tooltip: ["Thin", "Medium", "Thick"][root.sizeIndex] + " · Change size (S)"
        onClicked: root.sizeIndex = (root.sizeIndex + 1) % 3
    }

    M3.Divider { vertical: true }

    M3.IconButton {
        focusPolicy: Qt.NoFocus
        materialIcon: "undo"
        tooltip: "Undo (Ctrl+Z)"
        enabled: root.canUndo
        onClicked: root.undo()
    }
    M3.IconButton {
        focusPolicy: Qt.NoFocus
        materialIcon: "redo"
        tooltip: "Redo (Ctrl+Shift+Z)"
        enabled: root.canRedo
        onClicked: root.redo()
    }
    M3.IconButton {
        focusPolicy: Qt.NoFocus
        materialIcon: "delete_sweep"
        tooltip: "Clear all (Delete)"
        enabled: root.canClear
        onClicked: root.clearAll()
    }
    M3.IconButton {
        focusPolicy: Qt.NoFocus
        materialIcon: root.atBottom ? "vertical_align_top" : "vertical_align_bottom"
        tooltip: "Move toolbar · Tab to hide or show"
        onClicked: root.atBottom = !root.atBottom
    }
    M3.IconButton {
        focusPolicy: Qt.NoFocus
        materialIcon: "close"
        tooltip: "Close and discard marks (Esc)"
        onClicked: root.dismiss()
    }
}
