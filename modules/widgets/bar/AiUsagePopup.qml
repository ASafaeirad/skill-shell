pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.m3 as M3
import qs.modules.common.widgets
import qs.services

/** What is left of each AI provider's limits, and what the agents are doing. */
StyledPopup {
    id: root

    interactive: true
    contentPadding: Appearance.spacing.m
    backgroundRadius: Appearance.rounding.windowRounding

    function syncStatusText() {
        if (AiUsage.syncing)
            return "Syncing…";
        if (AiUsage.lastError)
            return "Sync failed";
        if (AiUsage.paused)
            return "Paused";
        const capturedAt = Math.max(AiUsage.claude?.capturedAt ?? 0, AiUsage.codex?.capturedAt ?? 0);
        return capturedAt > 0 ? `Synced ${AiUsage.clockText(capturedAt)}` : "Not synced";
    }

    Item {
        anchors.centerIn: parent
        implicitWidth: Appearance.sizes.aiUsagePopoverWidth - root.contentPadding * 2
        implicitHeight: column.implicitHeight

        ColumnLayout {
            id: column
            anchors.fill: parent
            spacing: Appearance.spacing.s

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Appearance.spacing.xs
                spacing: Appearance.spacing.s

                StyledText {
                    Layout.fillWidth: true
                    text: "AI limits"
                    font {
                        pixelSize: Appearance.font.pixelSize.small
                        variableAxes: Appearance.font.variableAxes.title
                    }
                }
                StyledText {
                    text: root.syncStatusText()
                    color: AiUsage.lastError && !AiUsage.syncing ? Appearance.colors.colError : Appearance.colors.colSubtext
                    font.pixelSize: Appearance.font.pixelSize.smaller
                }
                M3.IconButton {
                    id: syncButton
                    size: "xsmall"
                    materialIcon: "refresh"
                    iconSize: Appearance.font.pixelSize.larger
                    tooltip: "Sync now"
                    onClicked: AiUsage.sync()

                    RotationAnimation on rotation {
                        running: AiUsage.syncing
                        loops: Animation.Infinite
                        from: 0
                        to: 360
                        duration: Appearance.animation.elementResize.duration * 4
                        onStopped: syncButton.rotation = 0
                    }
                }
            }

            ProviderCard {
                providerName: "Claude"
                provider: AiUsage.claude
            }
            ProviderCard {
                providerName: "Codex"
                provider: AiUsage.codex
            }
            AiUsageAgentsCard {
                onOpened: root.dismiss()
            }
        }
    }

    component ProviderCard: M3.Card {
        id: providerCard

        required property string providerName
        required property var provider
        readonly property string health: AiUsage.health(provider)
        readonly property var status: ({
                limit: {text: "Limit reached", icon: "block", color: Appearance.colors.colError},
                low: {text: "Running low", icon: "warning", color: Appearance.colors.colError},
                fast: {text: "Going fast", icon: "speed", color: Appearance.colors.colTertiary},
                stale: {text: "Out of date", icon: "history", color: Appearance.colors.colSubtext},
                ok: {text: "On track", icon: "check_circle", color: Appearance.m3colors.m3success}
            })[health] ?? {text: "", icon: "", color: Appearance.colors.colSubtext}

        Layout.fillWidth: true
        visible: health !== "none"
        tone: "high"
        shape: "large"
        spacing: Appearance.spacing.m

        RowLayout {
            Layout.fillWidth: true
            spacing: Appearance.spacing.xs

            StyledText {
                Layout.fillWidth: true
                text: providerCard.providerName
                font {
                    pixelSize: Appearance.font.pixelSize.small
                    variableAxes: Appearance.font.variableAxes.title
                }
            }
            MaterialSymbol {
                text: providerCard.status.icon
                fill: 1
                iconSize: Appearance.font.pixelSize.small
                color: providerCard.status.color
            }
            StyledText {
                text: providerCard.status.text
                color: providerCard.status.color
                font.pixelSize: Appearance.font.pixelSize.smaller
            }
        }

        Repeater {
            model: AiUsage.windowsOf(providerCard.provider)

            delegate: UsageWindowRow {
                required property var modelData
                info: AiUsage.describeWindow(providerCard.provider, modelData)
            }
        }
    }

    component UsageWindowRow: RowLayout {
        id: usageRow

        property var info

        Layout.fillWidth: true
        spacing: Appearance.spacing.m

        ColumnLayout {
            Layout.preferredWidth: Appearance.sizes.aiUsageFigureWidth
            Layout.fillWidth: false
            spacing: 0

            RowLayout {
                spacing: Appearance.spacing.xxs * 2

                StyledText {
                    id: figure
                    text: `${usageRow.info.remaining}%`
                    color: usageRow.info.low ? Appearance.colors.colError : Appearance.colors.colOnSurface
                    font.pixelSize: Appearance.font.pixelSize.huge
                }
                StyledText {
                    Layout.alignment: Qt.AlignBaseline
                    text: "left"
                    color: Appearance.colors.colSubtext
                    font.pixelSize: Appearance.font.pixelSize.smaller
                }
            }
            StyledText {
                text: usageRow.info.label
                color: Appearance.colors.colOnLayer1
                font.pixelSize: Appearance.font.pixelSize.smaller
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Appearance.spacing.s

            Rectangle {
                id: track
                Layout.fillWidth: true
                implicitHeight: Appearance.sizes.aiUsageBarHeight
                radius: Appearance.rounding.full
                color: Appearance.colors.colOutlineVariant

                Rectangle {
                    width: parent.width * usageRow.info.remaining / 100
                    height: parent.height
                    radius: Appearance.rounding.full
                    color: usageRow.info.low ? Appearance.colors.colError : Appearance.colors.colPrimary
                }

                // Where an even spend would be now, cut out of the bar.
                Rectangle {
                    visible: usageRow.info.pace >= 0
                    x: Math.max(0, Math.min(track.width - width, track.width * usageRow.info.pace - width / 2))
                    anchors.verticalCenter: parent.verticalCenter
                    width: paceMark.width + Appearance.spacing.xxs * 2
                    height: Appearance.sizes.aiUsagePaceMarkHeight + Appearance.spacing.xxs * 2
                    radius: Appearance.rounding.unsharpen
                    color: Appearance.colors.colSurfaceContainerHigh

                    Rectangle {
                        id: paceMark
                        anchors.centerIn: parent
                        width: Appearance.spacing.xxs
                        height: Appearance.sizes.aiUsagePaceMarkHeight
                        radius: Appearance.rounding.unsharpen
                        color: Appearance.colors.colOnSurface
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Appearance.spacing.s

                StyledText {
                    Layout.fillWidth: true
                    text: usageRow.info.when
                    color: Appearance.colors.colOnLayer1
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.smaller
                }
                StyledText {
                    visible: text.length > 0
                    text: usageRow.info.outlook
                    color: usageRow.info.runsOut ? Appearance.colors.colError : Appearance.colors.colSubtext
                    font.pixelSize: Appearance.font.pixelSize.smaller
                }
            }
        }
    }
}
