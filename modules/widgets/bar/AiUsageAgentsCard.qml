import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.m3 as M3
import qs.modules.common.widgets
import qs.modules.widgets.agentCenter
import qs.services

/** What the agents are doing, in one row that opens Agent Center. */
M3.Card {
    id: agentsCard

    // Agent Center was opened from here
    signal opened()

    // The most urgent session speaks for the rest.
    readonly property var lead: AgentSessions.sessions[0] ?? null
    readonly property string kind: lead?.kind ?? "idle"
    readonly property int leading: AgentSessions.count(kind)
    readonly property string headline: {
        if (!lead)
            return AgentSessions.earlier.length ? "All caught up" : "No agents running";
        const noun = leading === 1 ? "1 agent" : `${leading} agents`;
        const words = {
            ask: leading === 1 ? "needs you" : "need you",
            work: "working",
            limit: "paused by limit",
            failed: "failed",
            done: "to review",
            idle: "idle"
        };
        return `${noun} ${words[kind]}`;
    }
    readonly property string details: {
        if (!lead)
            return AgentSessions.recap() || "Start one in any terminal";
        const more = AgentSessions.sessions.length - 1;
        return `${lead.project} · ${lead.provider}${more > 0 ? `, ${more} more open` : ""}`;
    }

    Layout.fillWidth: true
    tone: "high"
    shape: "large"
    padding: 0

    M3.ListItem {
        Layout.fillWidth: true
        dense: true
        topPadding: Appearance.spacing.m
        bottomPadding: Appearance.spacing.m
        text: agentsCard.headline
        supportingText: agentsCard.details
        leadingData: AgentStateTile {
            kind: agentsCard.kind
        }
        onClicked: {
            agentsCard.opened();
            AgentSessions.showSession("");
        }

        StyledText {
            text: "Agent Center"
            color: Appearance.colors.colPrimary
            font.pixelSize: Appearance.font.pixelSize.smallie
        }
        MaterialSymbol {
            text: "chevron_right"
            iconSize: Appearance.font.pixelSize.larger
            color: Appearance.colors.colPrimary
        }
    }
}
