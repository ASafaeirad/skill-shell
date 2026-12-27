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
    // The expanded row by name. undefined until there is a row to pick, null when
    // the user collapsed it; pinned so a reorder doesn't move it.
    property var expandedName: undefined
    property string endingName: ""
    readonly property var expandedSession: rows.find(s => s.name === expandedName) ?? null

    signal closeRequested

    function settle(): void {
        if (root.expandedName !== undefined && root.expandedName !== null && !root.expandedSession)
            root.expandedName = undefined;
        // Sessions already looked at stay folded unless one was asked for.
        if (root.expandedName === undefined)
            root.expandedName = (root.rows.find(s => s.name === root.selection) ?? root.rows.find(s => !s.earlier))?.name;
        if (!root.rows.some(s => s.name === root.endingName))
            root.endingName = "";
    }

    onRowsChanged: root.settle()
    onSelectionChanged: {
        root.expandedName = undefined;
        root.settle();
    }
    onExpandedSessionChanged: changesTimer.follow(root.expandedSession?.cwd ?? "")

    outlinedSurface: true
    focus: true
    implicitWidth: Math.min(Screen.width, Appearance.sizes.agentCenterWidth)
    implicitHeight: Math.min(Screen.height, Appearance.sizes.agentCenterMaxHeight,
                             body.implicitHeight + 2 * (Appearance.spacing.lg + Appearance.sizes.elevationMargin))
    Component.onCompleted: {
        root.settle();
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
            M3.Button {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: Appearance.spacing.m
                Layout.bottomMargin: Appearance.spacing.xl
                materialIcon: "terminal"
                text: "Open terminal"
                labelSize: Appearance.font.pixelSize.smallie
                onClicked: {
                    Quickshell.execDetached(["alacritty"]);
                    root.closeRequested();
                }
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

                Repeater {
                    model: root.rows.length

                    delegate: ColumnLayout {
                        id: slot
                        required property int index

                        Layout.fillWidth: true
                        spacing: Appearance.spacing.s

                        StyledText {
                            Layout.leftMargin: Appearance.spacing.xs
                            Layout.topMargin: slot.index > 0 ? Appearance.spacing.s : 0
                            visible: slot.index === AgentSessions.sessions.length
                            text: "Earlier"
                            color: Appearance.colors.colSubtext
                            font.pixelSize: Appearance.font.pixelSize.smaller
                        }
                        AgentSessionCard {
                            Layout.fillWidth: true
                            session: root.rows[slot.index] ?? ({})
                            expanded: session.name !== undefined && session.name === root.expandedName
                            confirmingEnd: expanded && session.name === root.endingName
                            onToggled: {
                                root.endingName = "";
                                root.expandedName = expanded ? null : session.name;
                            }
                            onEndRequested: root.endingName = session.name
                            onEndCancelled: root.endingName = ""
                            onEndConfirmed: {
                                const target = root.rows.find(s => s.name === root.endingName);
                                root.endingName = "";
                                if (target)
                                    AgentSessions.endSession(target);
                            }
                            onCloseRequested: root.closeRequested()
                            onFocusEntered: {
                                const top = Math.min(scroll.contentY, slot.y);
                                scroll.contentY = Math.max(top, Math.min(slot.y, slot.y + slot.height - scroll.height));
                            }
                        }
                    }
                }
            }
        }
    }
}
