import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

/**
 * Material 3 card: a container for one subject.
 * https://m3.material.io/components/cards
 *
 *   M3.Card {
 *       variant: "outlined"
 *       StyledText { text: "Title" }
 *       StyledText { text: "Body" }
 *   }
 *
 * Children stack in a ColumnLayout inset by `padding`.
 * variant: "filled" (default) | "elevated" | "outlined"
 * shape: square (default rounded corners) | large (a section of a panel) | round (pill outline).
 * tone: "highest" (default) | "high"; the filled container's surface level. Use
 *   "high" for a card that holds further cards.
 * interactive: adds the hover state layer and emits clicked().
 * error: uses the error container and matching content roles for warnings.
 * selected: controlled selection; selectedVariant is "tonal" or "filled".
 */
Rectangle {
    id: root

    property string variant: "filled"
    property string shape: "square"
    property string tone: "highest"
    property bool interactive: false
    property bool error: false
    property bool selected: false
    property string selectedVariant: "tonal"
    property real padding: Appearance.spacing.lg
    property alias spacing: content.spacing
    default property alias contentData: content.data
    readonly property bool hovered: interactive && mouseArea.containsMouse
    readonly property bool pressed: interactive && mouseArea.pressed

    signal clicked()

    readonly property color containerColor: error ? Appearance.colors.colErrorContainer : selected ? (selectedVariant === "filled" ? Appearance.colors.colPrimary : Appearance.colors.colSecondaryContainer)
        : variant === "elevated" ? Appearance.colors.colSurfaceContainerLow
        : variant === "outlined" ? "transparent"
        : tone === "high" ? Appearance.colors.colSurfaceContainerHigh
        : Appearance.colors.colSurfaceContainerHighest
    readonly property color contentColor: error ? Appearance.colors.colOnErrorContainer : selected ? (selectedVariant === "filled" ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer) : Appearance.colors.colOnSurface

    implicitWidth: content.implicitWidth + padding * 2
    implicitHeight: content.implicitHeight + padding * 2
    radius: shape === "round" ? Appearance.rounding.full
        : shape === "large" ? Appearance.rounding.normal : Appearance.rounding.small
    color: pressed ? ColorUtils.stateLayer(containerColor, contentColor, Appearance.stateLayer.pressed)
        : hovered ? ColorUtils.stateLayer(containerColor, contentColor, Appearance.stateLayer.hover)
        : containerColor
    border.width: variant === "outlined" ? Appearance.sizes.m3OutlineWidth : 0
    border.color: Appearance.colors.colOutlineVariant

    Behavior on color {
        animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
    }

    StyledRectangularShadow {
        target: root
        visible: root.variant === "elevated"
        z: -1
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        enabled: root.interactive
        hoverEnabled: root.interactive
        cursorShape: root.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.clicked()
    }

    ColumnLayout {
        id: content
        anchors.fill: parent
        anchors.margins: root.padding
        spacing: Appearance.spacing.s
    }
}
