pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.services

/**
 * Open agent sessions and each AI provider's tightest limit.
 * Left click: Agent Center on the agents, sync on the limits. Right click pauses syncing.
 */
MouseArea {
    id: root

    readonly property bool popupOpen: popup.active
    readonly property color contentColor: popupOpen ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1

    implicitWidth: rowLayout.implicitWidth + Appearance.spacing.s * 2
    implicitHeight: Appearance.sizes.barHeight
    hoverEnabled: !Config.options.bar.tooltips.clickToShow
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    cursorShape: Qt.PointingHandCursor

    onClicked: event => {
        if (event.button === Qt.RightButton) {
            AiUsage.togglePaused();
        } else if (event.x < rowLayout.x + agents.width + rowLayout.spacing) {
            popup.dismiss();
            AgentSessions.showSession("");
        } else {
            AiUsage.sync();
        }
    }

    RowLayout {
        id: rowLayout
        anchors.centerIn: parent
        spacing: Appearance.spacing.m

        RowLayout {
            id: agents
            spacing: Appearance.spacing.xs

            MaterialSymbol {
                text: AgentSessions.waiting ? "front_hand" : "smart_toy"
                fill: AgentSessions.waiting ? 1 : 0
                iconSize: Appearance.font.pixelSize.large
                color: AgentSessions.waiting ? Appearance.colors.colPrimary : root.contentColor
            }
            StyledText {
                text: AgentSessions.sessions.length
                color: root.contentColor
                font.pixelSize: Appearance.font.pixelSize.smallie
            }
        }

        Rectangle {
            visible: claudeLimit.visible || codexLimit.visible
            implicitWidth: Appearance.sizes.m3DividerThickness
            implicitHeight: Appearance.font.pixelSize.small
            color: Appearance.colors.colSubtext
        }

        AiUsageLimit {
            id: claudeLimit
            contentColor: root.contentColor
            providerName: "Claude"
            provider: AiUsage.claude
        }
        AiUsageLimit {
            id: codexLimit
            contentColor: root.contentColor
            providerName: "Codex"
            provider: AiUsage.codex
        }
    }

    AiUsagePopup {
        id: popup
        hoverTarget: root
    }
}
