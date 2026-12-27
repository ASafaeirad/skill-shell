import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

/**
 * Material 3 list item: one or two lines with optional leading and trailing parts.
 * https://m3.material.io/components/lists
 *
 *   M3.ListItem {
 *       leadingIcon: "wifi"
 *       text: "Home network"
 *       supportingText: "Connected"
 *       onClicked: ...
 *       M3.Switch { checked: true }      // children go to the trailing slot
 *   }
 *
 * text is the headline. overline is the small label above it (a category).
 * trailingText is the short trailing label (a count, a time).
 * Leading element: leadingIcon (a symbol), leadingIconSource (an image, such as
 *   an application icon) or leadingText (a glyph, such as an emoji).
 * selected: M3's selected state (secondary container). Controlled, like
 *   everywhere else: bind it, e.g. to the keyboard-current row of a result list.
 * textFormat: Text.StyledText for a headline with inline markup (highlighted
 *   matches); monospace sets the headline in the monospace family.
 * leadingData: items for the leading slot, for a leading element that is none of
 *   the above (a status tile).
 * emphasized: the item heads a section: a title-weight headline, quieter
 *   supporting text (unless it is a static row) and the corners of a large card.
 * expandable: the item opens and closes the content under it, and ends in a
 *   chevron. Closed, the whole item takes hover, press and the keyboard focus
 *   ring; open, only the chevron does, as the item is then part of a larger card.
 * expanded: whether that content is showing. Controlled, like selected.
 * disclosure: a slim pill that shows or hides the rows after it, such as "3 finished".
 *   Use it with expandable. Its icon and text line up with emphasized rows that have
 *   a leading tile, and as it stays a row of its own, all of it takes hover and focus
 *   while open too.
 * leadingIconColor: tints leadingIcon, for an icon that carries a state.
 * headlineLeadingData: small items drawn before the headline (a favicon).
 * supportingData: items drawn under the headline (an image preview); the item
 *   grows to fit them.
 * interactive: false turns it into a static row with no state layer or cursor.
 * compact: uses tighter spacing for narrow panels with a one-line headline.
 * dense: a 48 px row with body-sized text, one or two lines, for a list in a popover.
 * density: the Material density scale, 0 (default) to -3; each step takes
 *   Appearance.sizes.m3DensityStep off the height, for long scanned lists.
 */
RippleButton {
    id: root

    property string supportingText: ""
    property string overline: ""
    property string leadingIcon: ""
    property url leadingIconSource
    property string leadingText: ""
    property string trailingIcon: ""
    property string trailingText: ""
    property bool selected: false
    property int textFormat: Text.PlainText
    property bool monospace: false
    property bool interactive: true
    property bool compact: false
    property bool dense: false
    property bool emphasized: false
    property bool expandable: false
    property bool expanded: false
    property bool disclosure: false
    property color leadingIconColor: supportingColor
    property int density: 0
    default property alias trailingData: trailingSlot.data
    property alias leadingData: leadingSlot.data
    property alias headlineLeadingData: headlineLeadingSlot.data
    property alias supportingData: supportingSlot.data

    readonly property color containerColor: selected ? Appearance.colors.colSecondaryContainer : "transparent"
    readonly property color headlineColor: !enabled ? ColorUtils.applyAlpha(Appearance.colors.colOnSurface, Appearance.stateLayer.disabledContent)
        : selected ? Appearance.colors.colOnSecondaryContainer
        : disclosure && !hovered && !down ? Appearance.colors.colOnSurfaceVariant : Appearance.colors.colOnSurface
    readonly property color supportingColor: !enabled ? ColorUtils.applyAlpha(Appearance.colors.colOnSurface, Appearance.stateLayer.disabledContent)
        : selected ? Appearance.colors.colOnSecondaryContainer
        : (emphasized && interactive || disclosure) && !lifted ? Appearance.colors.colSubtext : Appearance.colors.colOnSurfaceVariant
    readonly property bool chevronOnly: expandable && expanded && !disclosure
    readonly property bool lifted: expandable && !chevronOnly && (hovered || down)
    readonly property bool hasLeading: leadingIcon.length > 0 || leadingIconSource != "" || leadingText.length > 0
    readonly property real minimumHeight: (disclosure ? Appearance.sizes.m3ListItemDisclosureHeight
        : dense ? Appearance.sizes.m3ListItemDenseHeight
        : (supportingText.length > 0 || overline.length > 0) ? Appearance.sizes.m3ListItemTwoLineHeight
        : compact ? Appearance.sizes.m3ListItemCompactHeight : Appearance.sizes.m3ListItemOneLineHeight)
        + Math.max(-3, Math.min(0, density)) * Appearance.sizes.m3DensityStep

    implicitHeight: Math.max(minimumHeight, (contentItem?.implicitHeight ?? 0) + topPadding + bottomPadding)
    leftPadding: dense ? Appearance.spacing.m : compact ? Appearance.spacing.s : Appearance.spacing.lg
    rightPadding: dense ? Appearance.spacing.m : compact ? Appearance.spacing.s : expandable ? Appearance.spacing.m : emphasized ? Appearance.spacing.lg : Appearance.spacing.xl
    buttonRadius: disclosure ? Appearance.rounding.full : emphasized ? Appearance.rounding.normal : Appearance.rounding.small
    opacity: 1

    pointingHandCursor: interactive
    rippleEnabled: interactive && !expandable
    borderWidth: visualFocus && expandable && !chevronOnly ? Appearance.sizes.m3FocusRingWidth : 0
    colBorder: Appearance.colors.colPrimary
    colBackground: containerColor
    colBackgroundHover: interactive ? ColorUtils.stateLayer(containerColor, headlineColor, Appearance.stateLayer.hover) : containerColor
    colRipple: ColorUtils.applyAlpha(headlineColor, Appearance.stateLayer.pressed * 2)
    buttonColor: chevronOnly ? colBackground
        : expandable && down ? ColorUtils.stateLayer(containerColor, headlineColor, Appearance.stateLayer.strong)
        : hovered ? colBackgroundHover : colBackground

    contentItem: RowLayout {
        spacing: root.dense || root.emphasized || root.disclosure ? Appearance.spacing.m : root.compact ? Appearance.spacing.s : Appearance.spacing.lg

        RowLayout {
            id: leadingSlot
            visible: children.length > 0
        }
        Item {
            visible: root.hasLeading
            implicitWidth: Math.max(root.disclosure ? Appearance.sizes.m3ListItemLeadingImageSize : 0,
                leadingSymbol.visible ? leadingSymbol.implicitWidth : 0,
                leadingImage.visible ? leadingImage.implicitWidth : 0,
                leadingGlyph.visible ? leadingGlyph.implicitWidth : 0)
            implicitHeight: Math.max(leadingSymbol.visible ? leadingSymbol.implicitHeight : 0,
                leadingImage.visible ? leadingImage.implicitHeight : 0,
                leadingGlyph.visible ? leadingGlyph.implicitHeight : 0)

            MaterialSymbol {
                id: leadingSymbol
                anchors.centerIn: parent
                visible: root.leadingIcon.length > 0 && root.leadingIconSource == ""
                text: root.leadingIcon
                iconSize: root.compact || root.dense || root.disclosure ? Appearance.font.pixelSize.larger : Appearance.font.pixelSize.hugeass
                color: root.enabled ? root.leadingIconColor : root.supportingColor
            }
            IconImage {
                id: leadingImage
                anchors.centerIn: parent
                visible: root.leadingIconSource != ""
                asynchronous: true
                source: root.leadingIconSource
                implicitSize: Appearance.sizes.m3ListItemLeadingImageSize
                mipmap: true
            }
            StyledText {
                id: leadingGlyph
                anchors.centerIn: parent
                visible: root.leadingText.length > 0 && !leadingSymbol.visible && !leadingImage.visible
                text: root.leadingText
                color: root.headlineColor
                font.pixelSize: Appearance.font.pixelSize.larger
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            StyledText {
                Layout.fillWidth: true
                visible: root.overline.length > 0
                text: root.overline
                color: root.supportingColor
                font.pixelSize: Appearance.font.pixelSize.smaller
                elide: Text.ElideRight
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 0

                RowLayout {
                    id: headlineLeadingSlot
                    // Gap only while something in the slot is showing
                    Layout.rightMargin: implicitWidth > 0 ? Appearance.spacing.xs : 0
                    visible: children.length > 0
                    spacing: Appearance.spacing.xs
                }
                StyledText {
                    Layout.fillWidth: true
                    text: root.text
                    textFormat: root.textFormat
                    color: root.headlineColor
                    font.pixelSize: root.dense || root.disclosure ? Appearance.font.pixelSize.smallie
                        : root.emphasized ? Appearance.font.pixelSize.small : Appearance.font.pixelSize.normal
                    font.variableAxes: root.emphasized ? Appearance.font.variableAxes.title : Appearance.font.variableAxes.main
                    font.family: root.monospace ? Appearance.font.family.monospace : Appearance.font.family.main
                    elide: Text.ElideRight
                }
            }
            StyledText {
                Layout.fillWidth: true
                visible: root.supportingText.length > 0
                text: root.supportingText
                color: root.supportingColor
                font.pixelSize: root.dense || root.emphasized ? Appearance.font.pixelSize.smaller : Appearance.font.pixelSize.smallie
                elide: Text.ElideRight
            }
            ColumnLayout {
                id: supportingSlot
                Layout.fillWidth: true
                visible: children.length > 0
                spacing: Appearance.spacing.xs
            }
        }

        StyledText {
            visible: root.trailingText.length > 0
            text: root.trailingText
            color: root.supportingColor
            font.pixelSize: Appearance.font.pixelSize.smaller
        }
        MaterialSymbol {
            visible: root.trailingIcon.length > 0
            text: root.trailingIcon
            iconSize: root.dense ? Appearance.font.pixelSize.larger : Appearance.font.pixelSize.hugeass
            color: root.supportingColor
        }
        RowLayout {
            id: trailingSlot
            visible: children.length > 0
            spacing: Appearance.spacing.s
        }
        Rectangle {
            id: chevron
            visible: root.expandable
            Layout.leftMargin: Appearance.spacing.xs - parent.spacing
            implicitWidth: Appearance.sizes.m3IconButtonSizeXSmall
            implicitHeight: implicitWidth
            radius: Appearance.rounding.full
            color: ColorUtils.applyAlpha(root.headlineColor, !root.chevronOnly ? 0
                : root.down ? Appearance.stateLayer.hover + Appearance.stateLayer.strong
                : root.hovered ? Appearance.stateLayer.strong : 0)

            Behavior on color {
                animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: -Appearance.sizes.m3FocusRingWidth
                visible: root.chevronOnly && root.visualFocus
                radius: Appearance.rounding.full
                color: "transparent"
                border.width: Appearance.sizes.m3FocusRingWidth
                border.color: Appearance.colors.colPrimary
            }
            MaterialSymbol {
                anchors.centerIn: parent
                text: "keyboard_arrow_down"
                iconSize: Appearance.font.pixelSize.larger
                color: root.hovered || root.down ? root.headlineColor : Appearance.colors.colOnSurfaceVariant
                rotation: root.expanded ? 180 : 0

                Behavior on rotation {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }
            }
        }
    }
}
