pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.common
import qs.modules.common.m3 as M3
import qs.modules.common.widgets
import "geometry.js" as Geometry

Item {
    id: root
    required property Item frame
    required property DrawingToolbar toolbar
    readonly property bool editing: editor.visible
    readonly property bool canUndo: step > 0 || editor.text.length > 0
    readonly property bool canRedo: step < history.length - 1 && editor.text.length === 0
    readonly property bool canClear: marks.length > 0 || editor.text.length > 0

    function newMark(tool, x, y) {
        const point = frame.mapFromItem(root, x, y);
        return { tool, x: point.x, y: point.y, zoom: frame.scale,
                 ink: toolbar.ink.toString(), textSize: toolbar.textSize, weight: toolbar.weight, points: [] };
    }

    // Each edit shares the untouched marks with the previous snapshot.
    property var history: [[]]
    property int step: 0
    readonly property var marks: history[step]
    property var draft: null
    property int moving: -1
    property point start

    function commit(next) {
        const past = history.slice(Math.max(0, step - 99), step + 1);
        past.push(next);
        history = past;
        step = past.length - 1;
    }

    function undo() {
        finishText();
        if (step > 0)
            --step;
    }

    function redo() {
        finishText();
        if (step + 1 < history.length)
            ++step;
    }

    function clearAll() {
        finishText();
        if (marks.length)
            commit([]);
    }

    function finishText(cancel = false) {
        if (!editor.visible)
            return;
        if (!cancel && editor.text.trim().length) {
            const label = newMark("text", editor.x + editor.padding, editor.y + editor.padding);
            label.text = editor.text;
            label.textWidth = editor.width - 2 * editor.padding;
            commit(marks.concat([label]));
        }
        editor.visible = false;
        editor.clear();
    }

    function cancelDrag() {
        draft = null;
        moving = -1;
    }

    function begin(mouse) {
        const placingText = editor.visible;
        finishText();
        const { x, y } = mouse;
        start = Qt.point(x, y);
        const tool = mouse.button === Qt.RightButton ? "erase" : toolbar.tool;
        if (tool === "move" || tool === "erase") {
            for (let i = marks.length - 1; i >= 0; --i) {
                if (!annotations.itemAt(i).hit(root, x, y))
                    continue;
                if (tool === "erase") {
                    commit(marks.filter((_, index) => index !== i));
                } else {
                    moving = i;
                    draft = marks[i];
                }
                break;
            }
        } else if (tool === "text") {
            if (placingText)
                return;
            editor.origin = start;
            editor.visible = true;
            editor.forceActiveFocus();
        } else {
            const mark = newMark(tool, x, y);
            mark.points.push(Qt.point(0, 0));
            draft = mark;
        }
    }

    function drag(mouse) {
        if (!draft)
            return;
        const dx = mouse.x - start.x;
        const dy = mouse.y - start.y;
        if (moving >= 0) {
            const original = marks[moving];
            draft = Object.assign({}, original, { x: original.x + dx / frame.scale, y: original.y + dy / frame.scale });
        } else if (draft.tool === "pen") {
            const last = draft.points[draft.points.length - 1];
            if (Math.hypot(dx - last.x, dy - last.y) >= Appearance.sizes.m3OutlineWidth)
                draft = Object.assign({}, draft, { points: draft.points.concat([Qt.point(dx, dy)]) });
        } else {
            draft = Object.assign({}, draft, { points: Geometry.outline(draft.tool, dx, dy, draft.weight, mouse.modifiers & Qt.ShiftModifier) });
        }
    }

    function end(mouse) {
        if (!draft)
            return;
        drag(mouse);
        if (moving >= 0) {
            if (draft.x !== marks[moving].x || draft.y !== marks[moving].y)
                commit(marks.map((mark, i) => i === moving ? draft : mark));
        } else if (draft.tool === "pen" || mouse.x !== start.x || mouse.y !== start.y) {
            commit(marks.concat([draft]));
        }
        cancelDrag();
    }

    Repeater {
        parent: root.frame
        id: annotations
        model: root.marks.length

        Annotation {
            required property int index
            mark: root.marks[index]
            visible: index !== root.moving
        }
    }

    Loader {
        parent: root.frame
        active: root.draft !== null
        sourceComponent: Annotation { mark: root.draft }
    }

    MouseArea {
        enabled: !root.toolbar.navigating
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: root.toolbar.tool === "text" ? Qt.IBeamCursor
            : root.toolbar.tool === "move" ? (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor)
            : Qt.CrossCursor
        onPressed: mouse => root.begin(mouse)
        onPositionChanged: mouse => root.drag(mouse)
        onReleased: mouse => root.end(mouse)
        onCanceled: root.cancelDrag()
    }

    // Measure unconstrained text separately so a wrapped editor can grow as we type.
    StyledText {
        id: measure
        visible: false
        font: editor.font
        text: editor.text
        textFormat: Text.PlainText
    }

    M3.TextArea {
        id: editor
        property point origin
        visible: false
        placeholderText: "Type here"
        textFormat: TextEdit.PlainText
        font.pixelSize: root.toolbar.textSize
        wrapMode: TextEdit.Wrap
        width: Math.min(root.width, Math.max(measure.implicitWidth + 2 * padding + Appearance.spacing.xs,
                                             Appearance.sizes.m3ToolbarTextFieldWidth))
        x: Math.max(0, Math.min(origin.x - padding, root.width - width))
        y: Math.max(0, Math.min(origin.y - padding, root.height - height))

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                root.finishText(true);
            } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                root.finishText();
            } else {
                return;
            }
            event.accepted = true;
        }
    }
}
