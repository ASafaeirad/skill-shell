pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.m3 as M3
import qs.modules.common.widgets

/** One agent session: a summary row that expands to what it is doing and its actions. */
M3.Card {
    id: root

    required property var session
    property bool expanded: false
    // The End session question is showing. Owned by the list, which knows the
    // session by name: rows reorder while it is open.
    property bool confirmingEnd: false
    property bool copied: false

    signal toggled()
    signal endRequested()
    signal endCancelled()
    signal endConfirmed()
    signal closeRequested()
    // The header took the keyboard focus, so the list should show it.
    signal focusEntered()

    readonly property string kind: session.kind ?? "idle"
    readonly property var requests: session.requests ?? []
    readonly property var changes: AgentSessions.changes[session.cwd] ?? null
    readonly property string sessionId: session.providerSession || session.name || ""
    readonly property string shortCwd: FileUtils.trimFileProtocol(session.cwd ?? "").replace(FileUtils.trimFileProtocol(Directories.home), "~")

    // What the note says, and the path or command it is about.
    readonly property var note: {
        if (root.kind === "limit")
            return {text: `${session.provider} reached its usage limit. The session can continue at ${AiUsage.clockText(AgentSessions.limitedUntil(session))}.`, code: ""};
        if (session.message)
            return {text: session.message, code: ""};
        if (root.kind === "done" && root.changes?.repo) {
            const n = root.changes.files;
            return {text: n ? `${n} ${n === 1 ? "file" : "files"} in this folder not committed yet.` : "Everything in this folder is committed.", code: ""};
        }
        return {text: root.kind === "work" ? "Working in" : "Folder", code: root.shortCwd};
    }

    readonly property string workText: {
        const s = root.session;
        const took = s.took ? `Last turn took ${root.shortDuration(s.took)}` : "";
        const day = s.turns > 1 ? `${s.turns} turns, ${root.shortDuration(s.worked)} of work in 24 hours` : "";
        return [took, day].filter(Boolean).join(" · ");
    }

    function shortDuration(seconds): string {
        return seconds < 60 ? `${Math.max(1, Math.round(seconds))} s` : AiUsage.durationText(seconds);
    }

    tone: "high"
    shape: "large"
    padding: 0
    spacing: 0

    function box(command): void {
        AgentSessions.run(["agentbox", "-n", session.name, command]);
        if (command === "watch" || command === "takeover")
            root.closeRequested();
    }

    function openTerminal(argv): void {
        Quickshell.execDetached(["alacritty", "--hold", "-e", ...argv]);
        root.closeRequested();
    }

    Timer {
        id: copiedReset
        interval: 1500
        onTriggered: root.copied = false
    }

    M3.ListItem {
        id: header
        Layout.fillWidth: true
        emphasized: true
        expandable: true
        expanded: root.expanded
        text: AgentSessions.titleOf(root.session)
        supportingText: AgentSessions.whereOf(root.session)
        leadingData: AgentStateTile {
            kind: root.kind
        }
        onClicked: root.toggled()
        onVisualFocusChanged: if (visualFocus) root.focusEntered()
        Keys.onReturnPressed: click()
        Keys.onEnterPressed: click()

        ColumnLayout {
            spacing: 0

            StyledText {
                Layout.alignment: Qt.AlignRight
                text: AgentSessions.statusText(root.session)
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: {
                    switch (root.kind) {
                    case "ask":
                        return Appearance.colors.colPrimary;
                    case "limit":
                    case "failed":
                        return Appearance.colors.colError;
                    case "done":
                        return root.session.seen ? Appearance.colors.colOnSurface : Appearance.m3colors.m3success;
                    default:
                        return Appearance.colors.colOnSurface;
                    }
                }
            }
            StyledText {
                Layout.alignment: Qt.AlignRight
                visible: text.length > 0
                text: AgentSessions.timeText(root.session)
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: header.supportingColor
            }
        }
    }

    Loader {
        Layout.fillWidth: true
        // Lines up with the title, past the state tile.
        Layout.leftMargin: Appearance.spacing.lg + Appearance.sizes.agentTileSize + Appearance.spacing.m
        Layout.rightMargin: Appearance.spacing.lg
        Layout.bottomMargin: Appearance.spacing.lg
        active: root.expanded
        visible: active
        sourceComponent: details
    }

    Component {
        id: details

        ColumnLayout {
            spacing: Appearance.spacing.m

            M3.Card {
                Layout.fillWidth: true
                visible: root.requests.length === 0 && (root.note.code.length > 0 || root.kind !== "idle")
                padding: Appearance.spacing.m
                spacing: Appearance.spacing.xxs

                StyledText {
                    Layout.fillWidth: true
                    text: root.note.text
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: Appearance.colors.colOnLayer1
                    font.pixelSize: Appearance.font.pixelSize.smaller
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: root.note.code
                    textFormat: Text.PlainText
                    wrapMode: Text.WrapAnywhere
                    font {
                        family: Appearance.font.family.monospace
                        pixelSize: Appearance.font.pixelSize.smallie
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: root.workText
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: Appearance.colors.colSubtext
                    font.pixelSize: Appearance.font.pixelSize.smaller
                }
                M3.LinearProgressIndicator {
                    Layout.fillWidth: true
                    Layout.topMargin: Appearance.spacing.xs
                    visible: root.session.progress != null
                    value: (root.session.progress ?? 0) / 100
                }
            }

            // Questions queued with `desk ask`, answered right here.
            Repeater {
                model: root.requests.length

                delegate: M3.Card {
                    id: prompt

                    required property int index
                    readonly property var request: root.requests[index] ?? ({})

                    function answer(choice): void {
                        AgentSessions.run(["desk", "-n", root.session.name, "respond", request.id, String(choice)]);
                    }

                    Layout.fillWidth: true
                    padding: Appearance.spacing.m

                    StyledText {
                        Layout.fillWidth: true
                        text: prompt.request.question ?? ""
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        font.pixelSize: Appearance.font.pixelSize.smallie
                    }
                    StyledText {
                        Layout.fillWidth: true
                        visible: text.length > 0
                        text: prompt.request.body ?? ""
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        color: Appearance.colors.colOnLayer1
                        font.pixelSize: Appearance.font.pixelSize.smaller
                    }
                    Flow {
                        Layout.fillWidth: true
                        spacing: Appearance.spacing.s

                        Repeater {
                            model: prompt.request.options ?? []

                            delegate: AgentActionButton {
                                required property int index
                                required property string modelData
                                variant: "tonal"
                                text: modelData
                                onClicked: prompt.answer(index)
                            }
                        }
                        AgentActionButton {
                            variant: "text"
                            text: "Cancel"
                            onClicked: prompt.answer(-1)
                        }
                    }
                }
            }

            RowLayout {
                visible: root.confirmingEnd
                Layout.fillWidth: true
                spacing: Appearance.spacing.s

                StyledText {
                    Layout.fillWidth: true
                    text: "End this session? Its file changes stay in the folder."
                    wrapMode: Text.Wrap
                    font.pixelSize: Appearance.font.pixelSize.smallie
                }
                AgentActionButton {
                    variant: "text"
                    text: "Cancel"
                    onClicked: root.endCancelled()
                }
                AgentActionButton {
                    variant: "tonal"
                    error: true
                    text: "End session"
                    onClicked: root.endConfirmed()
                }
            }

            RowLayout {
                visible: !root.confirmingEnd
                Layout.fillWidth: true
                spacing: Appearance.spacing.s

                AgentActionButton {
                    visible: !!root.session.surface
                    materialIcon: root.session.surface === "t3" ? "forum" : "terminal"
                    text: `${root.kind === "ask" ? "Answer in" : "Go to"} ${root.session.surface === "t3" ? "T3 Code" : "terminal"}`
                    onClicked: {
                        AgentSessions.focusSession(root.session);
                        root.closeRequested();
                    }
                }
                AgentActionButton {
                    visible: root.changes?.repo ?? false
                    variant: "tonal"
                    materialIcon: "difference"
                    text: "Diff"
                    trailingText: root.changes?.added || root.changes?.removed ? `+${root.changes.added} −${root.changes.removed}` : ""
                    onClicked: root.openTerminal(["git", "-C", root.session.cwd, "diff", "--no-ext-diff", "HEAD"])
                }
                AgentActionButton {
                    visible: !!root.session.pull
                    variant: "tonal"
                    materialIcon: "merge"
                    text: `PR #${root.session.pull?.number ?? ""}`
                    onClicked: {
                        Quickshell.execDetached(["xdg-open", root.session.pull.url]);
                        root.closeRequested();
                    }
                }
                AgentActionButton {
                    visible: !!root.session.cwd
                    variant: "text"
                    text: "Open folder"
                    onClicked: {
                        Quickshell.execDetached(["xdg-open", root.session.cwd]);
                        root.closeRequested();
                    }
                }
                Item {
                    Layout.fillWidth: true
                }
                AgentActionButton {
                    visible: root.session.canEnd ?? false
                    variant: "text"
                    error: true
                    text: "End session…"
                    onClicked: root.endRequested()
                }
            }

            // The session's nested desktop, when it has an agentbox.
            Flow {
                Layout.fillWidth: true
                visible: root.session.box ?? false
                spacing: Appearance.spacing.s

                AgentActionButton {
                    variant: "tonal"
                    materialIcon: "visibility"
                    text: "Watch"
                    onClicked: root.box("watch")
                }
                AgentActionButton {
                    variant: "tonal"
                    text: root.session.takeover ? "Release" : "Take over"
                    onClicked: root.box(root.session.takeover ? "release" : "takeover")
                }
                AgentActionButton {
                    variant: "text"
                    text: "Hide"
                    onClicked: root.box("hide")
                }
                AgentActionButton {
                    variant: "text"
                    text: "Logs"
                    onClicked: root.openTerminal(["agentbox", "-n", root.session.name, "logs"])
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Appearance.spacing.xs

                StyledText {
                    text: [root.session.memory !== undefined ? `${Math.round(root.session.memory / 1048576)} MiB` : "",
                        root.session.cpu !== undefined ? `${root.session.cpu}% CPU` : "",
                        root.sessionId.slice(0, 8)].filter(Boolean).join(" · ")
                    textFormat: Text.PlainText
                    color: Appearance.colors.colSubtext
                    font {
                        family: Appearance.font.family.monospace
                        pixelSize: Appearance.font.pixelSize.smaller
                    }
                }
                M3.IconButton {
                    // Doesn't make the line taller than its text
                    Layout.topMargin: -Appearance.spacing.s
                    Layout.bottomMargin: -Appearance.spacing.s
                    size: "xsmall"
                    materialIcon: root.copied ? "check" : "content_copy"
                    tooltip: "Copy session ID"
                    onClicked: {
                        Quickshell.clipboardText = root.sessionId;
                        root.copied = true;
                        copiedReset.restart();
                    }
                }
            }
        }
    }
}
