import QtQuick
import qs.modules.common
import qs.modules.common.widgets

/** The icon tile that says what an agent session is doing, by AgentSessions kind, or "none" for no session. */
Rectangle {
    id: root

    property string kind: "idle"
    readonly property bool spinning: kind === "work" && visible

    implicitWidth: Appearance.sizes.agentTileSize
    implicitHeight: Appearance.sizes.agentTileSize
    radius: Appearance.rounding.small
    color: {
        switch (root.kind) {
        case "ask":
            return Appearance.colors.colPrimary;
        case "work":
            return Appearance.colors.colSecondaryContainer;
        case "done":
            return Appearance.m3colors.m3successContainer;
        default:
            return Appearance.colors.colLayer4;
        }
    }

    MaterialSymbol {
        id: symbol
        anchors.centerIn: parent
        iconSize: Appearance.font.pixelSize.huge
        text: ({
                ask: "front_hand",
                work: "progress_activity",
                limit: "hourglass_top",
                failed: "error",
                done: "check",
                idle: "smart_toy"
            })[root.kind] ?? "smart_toy"
        color: {
            switch (root.kind) {
            case "ask":
                return Appearance.colors.colOnPrimary;
            case "work":
                return Appearance.colors.colOnSecondaryContainer;
            case "none":
                return Appearance.colors.colPrimary;
            case "limit":
            case "failed":
                return Appearance.colors.colError;
            case "done":
                return Appearance.m3colors.m3onSuccessContainer;
            default:
                return Appearance.colors.colOnLayer1;
            }
        }

        RotationAnimation on rotation {
            running: root.spinning
            loops: Animation.Infinite
            from: 0
            to: 360
            duration: Appearance.animation.elementResize.duration * 4
            onStopped: symbol.rotation = 0
        }
    }
}
