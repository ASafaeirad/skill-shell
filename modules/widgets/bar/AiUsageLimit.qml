import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.services

/** One provider in the bar: its name and tightest limit, or when a used-up one is back. */
RowLayout {
    id: limit

    required property string providerName
    required property color contentColor
    required property var provider
    readonly property string health: AiUsage.health(provider)

    visible: health !== "none"
    spacing: Appearance.spacing.xs
    opacity: AiUsage.paused ? 0.5 : 1

    Behavior on opacity {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }

    MaterialSymbol {
        visible: limit.health === "limit" || limit.health === "low"
        text: limit.health === "limit" ? "block" : "warning"
        fill: 1
        iconSize: Appearance.font.pixelSize.small
        color: Appearance.colors.colError
    }
    StyledText {
        text: limit.providerName
        color: limit.contentColor
        font.pixelSize: Appearance.font.pixelSize.smallie
    }
    StyledText {
        text: limit.visible ? AiUsage.barText(limit.provider) : ""
        color: limit.contentColor
        font {
            family: Appearance.font.family.monospace
            pixelSize: Appearance.font.pixelSize.smaller
        }
    }
}
