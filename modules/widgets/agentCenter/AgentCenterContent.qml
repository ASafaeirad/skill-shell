pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.m3 as M3
import qs.modules.common.widgets

M3.DialogCard {
    id: root

    // The session to open on; empty opens on the most urgent one.
    required property string selection
    readonly property var rows: AgentSessions.everySession
    // Busy, waiting, or finished with a result to review
    readonly property var open: AgentSessions.sessions
    // Stopped sessions already looked at fold into one line until the user asks for them.
    readonly property var finished: AgentSessions.earlier
    property bool showFinished: false
    readonly property var visibleRows: showFinished ? rows : open
    // The selection until there are rows to look it up in.
    property string pendingSelection: ""
    // The expanded row by name. undefined until there is a row to pick, null when
    // the user collapsed it; pinned so a reorder doesn't move it.
    property var expandedName: undefined
    property string endingName: ""
    readonly property var expandedSession: visibleRows.find(s => s.name === expandedName) ?? null

    signal closeRequested

    function settle(): void {
        if (root.pendingSelection && root.rows.length) {
            const target = root.rows.find(s => s.name === root.pendingSelection);
            root.pendingSelection = "";
            if (target) {
                root.expandedName = target.name;
                if (target.earlier)
                    root.showFinished = true;
            }
        }
        if (root.expandedName !== null && !root.visibleRows.some(s => s.name === root.expandedName))
            root.expandedName = root.visibleRows.find(s => !s.earlier)?.name;
        if (root.endingName !== root.expandedName)
            root.endingName = "";
    }

    function select(): void {
        root.pendingSelection = root.selection;
        root.expandedName = undefined;
        root.settle();
    }

    function openT3(): void {
        Quickshell.execDetached(["t3code"]);
        root.closeRequested();
    }

    // Scrolls the list just enough to show an item in it.
    function reveal(item): void {
        const top = Math.min(scroll.contentY, item.y);
        scroll.contentY = Math.max(top, Math.min(item.y, item.y + item.height - scroll.height));
    }

    onVisibleRowsChanged: root.settle()
    onSelectionChanged: root.select()
    onExpandedSessionChanged: changesTimer.follow(root.expandedSession?.cwd ?? "")

    outlinedSurface: true
    focus: true
    implicitWidth: Math.min(Screen.width, Appearance.sizes.agentCenterWidth)
    implicitHeight: Math.min(Screen.height, Appearance.sizes.agentCenterMaxHeight,
                             body.implicitHeight + 2 * (Appearance.spacing.lg + Appearance.sizes.elevationMargin))
    Component.onCompleted: {
        root.select();
        root.animateIn();
        // The overlay's own container holds the focus until the card asks for it.
        Qt.callLater(root.forceActiveFocus);
    }
    Keys.onEscapePressed: root.closeRequested()

    Behavior on implicitHeight {
        animation: Appearance.animation.elementResize.numberAnimation.createObject(this)
    }

    Timer {
        id: changesTimer
        property string cwd: ""

        function follow(folder): void {
            if (folder === changesTimer.cwd)
                return;
            changesTimer.cwd = folder;
            AgentSessions.loadChanges(folder);
        }

        interval: 5000
        repeat: true
        running: changesTimer.cwd.length > 0
        onTriggered: AgentSessions.loadChanges(changesTimer.cwd)
    }

    ColumnLayout {
        id: body
        anchors.fill: parent
        anchors.margins: Appearance.spacing.lg
        spacing: Appearance.spacing.lg

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Appearance.spacing.xs
            spacing: Appearance.spacing.s

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    text: "Agent Center"
                    font {
                        pixelSize: Appearance.font.pixelSize.huge
                        variableAxes: Appearance.font.variableAxes.title
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    text: AgentSessions.error || [AgentSessions.summary(), AgentSessions.recap()].filter(Boolean).join(" · ")
                    color: AgentSessions.error ? Appearance.colors.colError : Appearance.colors.colSubtext
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    font.pixelSize: Appearance.font.pixelSize.smaller
                }
            }
            M3.IconButton {
                Layout.alignment: Qt.AlignTop
                materialIcon: "close"
                tooltip: "Close"
                iconSize: Appearance.font.pixelSize.hugeass
                onClicked: root.closeRequested()
            }
        }

        M3.Card {
            Layout.fillWidth: true
            visible: root.rows.length === 0
            tone: "high"
            shape: "large"
            padding: Appearance.spacing.xxl

            MaterialSymbol {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: Appearance.spacing.xl
                text: "smart_toy"
                iconSize: Appearance.font.pixelSize.timer
                color: Appearance.colors.colPrimary
            }
            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: "No agents running"
                font {
                    pixelSize: Appearance.font.pixelSize.large
                    variableAxes: Appearance.font.variableAxes.title
                }
            }
            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: "Start one in any terminal and it shows up here."
                color: Appearance.colors.colOnLayer1
                font.pixelSize: Appearance.font.pixelSize.smallie
            }
            AgentActionButton {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: Appearance.spacing.m
                Layout.bottomMargin: Appearance.spacing.xl
                materialIcon: "forum"
                text: "Open T3 Code"
                onClicked: root.openT3()
            }
        }

        StyledFlickable {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.rows.length > 0
            implicitHeight: cards.implicitHeight
            contentHeight: cards.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: cards
                width: scroll.width
                spacing: Appearance.spacing.s

                M3.Card {
                    Layout.fillWidth: true
                    visible: root.open.length === 0
                    tone: "high"
                    shape: "large"
                    padding: 0

                    M3.ListItem {
                        Layout.fillWidth: true
                        focusPolicy: Qt.NoFocus
                        interactive: false
                        emphasized: true
                        text: "No agents running"
                        supportingText: "Start one in any terminal and it shows up here."
                        leadingData: AgentStateTile {
                            kind: "none"
                        }

                        AgentActionButton {
                            variant: "tonal"
                            materialIcon: "forum"
                            text: "Open T3 Code"
                            onClicked: root.openT3()
                        }
                    }
                }

                Repeater {
                    model: ScriptModel {
                        values: root.open.map(s => s.name)
                    }
                    delegate: sessionCard
                }

                M3.ListItem {
                    id: finishedToggle
                    Layout.fillWidth: true
                    visible: root.finished.length > 0
                    disclosure: true
                    expandable: true
                    expanded: root.showFinished
                    leadingIcon: "check"
                    leadingIconColor: Appearance.m3colors.m3success
                    text: `${root.finished.length} finished`
                    trailingText: {
                        const time = root.finished.length && !expanded ? AgentSessions.timeText(root.finished[0]) : "";
                        return time ? `Last one ${time}` : "";
                    }
                    onClicked: root.showFinished = !root.showFinished
                    onVisualFocusChanged: if (visualFocus) root.reveal(finishedToggle)
                    Keys.onReturnPressed: click()
                    Keys.onEnterPressed: click()
                }

                Repeater {
                    model: ScriptModel {
                        values: root.showFinished ? root.finished.map(s => s.name) : []
                    }
                    delegate: sessionCard
                }
            }
        }
    }

    Component {
        id: sessionCard

        AgentSessionCard {
            id: card
            required property string modelData

            Layout.fillWidth: true
            session: root.rows.find(s => s.name === modelData) ?? ({})
            expanded: modelData === root.expandedName
            confirmingEnd: expanded && modelData === root.endingName
            onToggled: {
                root.endingName = "";
                root.expandedName = expanded ? null : modelData;
            }
            onEndRequested: root.endingName = modelData
            onEndCancelled: root.endingName = ""
            onEndConfirmed: {
                root.endingName = "";
                AgentSessions.endSession(session);
            }
            onCloseRequested: root.closeRequested()
            onFocusEntered: root.reveal(card)
        }
    }
}
