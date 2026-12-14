pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.m3 as M3
import qs.modules.common.widgets

/** Choose categories by risk, inspect a group, then review the entire selection. */
M3.DialogCard {
    id: root

    signal closeRequested

    outlinedSurface: true
    focus: true
    implicitWidth: Math.min(Screen.width, Appearance.sizes.diskCleanerWidth + 2 * Appearance.sizes.elevationMargin)
    implicitHeight: Math.min(Screen.height, Appearance.sizes.diskCleanerHeight + 2 * Appearance.sizes.elevationMargin)

    readonly property real total: DiskCleanerService.diskTotal
    readonly property real free: Math.max(0, root.total - DiskCleanerService.diskUsed)
    readonly property real selected: DiskCleanerService.selectedBytes
    readonly property int count: DiskCleanerService.selectedCategories.length
    readonly property int rootCount: DiskCleanerService.selectedRootCount
    readonly property bool failed: DiskCleanerService.error.length > 0
    readonly property bool showList: !root.failed && DiskCleanerService.categories.length > 0
    readonly property bool compact: root.width < Appearance.sizes.diskCleanerWidth
    readonly property bool overview: !root.detailTier && !root.reviewing

    property var detailTier: null
    property bool reviewing: false
    property string toast: ""
    property string warning: ""

    function back(): void {
        root.detailTier = null;
        root.reviewing = false;
        root.forceActiveFocus();
    }

    function tierColors(tier: string): var {
        switch (tier) {
        case "safe": return { bg: Appearance.m3colors.m3successContainer, fg: Appearance.m3colors.m3onSuccessContainer };
        case "rebuild": return { bg: Appearance.colors.colSecondaryContainer, fg: Appearance.colors.colOnSecondaryContainer };
        default: return { bg: Appearance.colors.colTertiaryContainer, fg: Appearance.colors.colOnTertiaryContainer };
        }
    }

    Component.onCompleted: root.animateIn()
    onAboutToAnimateIn: root.back()

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) {
            if (root.overview)
                root.closeRequested();
            else
                root.back();
            event.accepted = true;
        } else if (event.key === Qt.Key_F5 || (event.key === Qt.Key_R && (event.modifiers & Qt.ControlModifier))) {
            DiskCleanerService.scan();
            event.accepted = true;
        }
    }

    Connections {
        target: DiskCleanerService

        function onScanningChanged(): void {
            // A new scan invalidates any review, including scans initiated via IPC.
            if (DiskCleanerService.scanning) {
                root.back();
                root.toast = "";
            }
        }
        function onFinished(message: string, warning: string): void {
            root.warning = warning;
            root.toast = message;
            toastTimer.restart();
        }
    }

    Timer {
        id: toastTimer
        interval: Appearance.animation.diskCleanerFeedbackDuration
        onTriggered: root.toast = ""
    }

    // A double-click on Review must never confirm deletion.
    Timer {
        id: confirmGuard
        interval: Qt.styleHints.mouseDoubleClickInterval
    }

    ColumnLayout {
        id: body

        anchors.fill: parent
        anchors.margins: Appearance.sizes.m3OutlineWidth
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.margins: Appearance.spacing.s
            Layout.leftMargin: root.overview ? Appearance.spacing.lg : Appearance.spacing.s
            spacing: Appearance.spacing.s

            MaterialSymbol {
                visible: root.overview
                text: "cleaning_services"
                iconSize: Appearance.font.pixelSize.huge
                color: Appearance.colors.colPrimary
            }
            M3.IconButton {
                visible: !root.overview
                size: "xsmall"
                materialIcon: "arrow_back"
                tooltip: "Back to categories (Esc)"
                onClicked: root.back()
            }
            StyledText {
                Layout.fillWidth: true
                text: root.reviewing ? "Review cleanup" : root.detailTier?.title ?? "Disk Cleaner"
                font.pixelSize: Appearance.font.pixelSize.large
                font.variableAxes: Appearance.font.variableAxes.title
                elide: Text.ElideRight
            }
            M3.IconButton {
                size: "xsmall"
                materialIcon: "refresh"
                tooltip: "Scan again (F5)"
                enabled: !DiskCleanerService.busy
                visible: root.overview
                onClicked: DiskCleanerService.scan()
            }
            M3.IconButton {
                size: "xsmall"
                materialIcon: "close"
                tooltip: "Close"
                onClicked: root.closeRequested()
            }
        }

        M3.Divider { visible: !progress.visible }
        M3.LinearProgressIndicator {
            id: progress
            Layout.fillWidth: true
            visible: DiskCleanerService.busy && root.showList
            indeterminate: true
        }

        // Keep disk usage separate from the estimate. Small cleanups can leave
        // the rounded percentage unchanged while freeing meaningful space.
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Appearance.spacing.lg
            Layout.rightMargin: Appearance.spacing.xl
            Layout.topMargin: Appearance.spacing.m
            Layout.bottomMargin: Appearance.spacing.m
            visible: root.showList && root.overview
            spacing: Appearance.spacing.lg

            M3.CircularProgressIndicator {
                id: usage
                implicitSize: Appearance.sizes.diskCleanerRingSize
                lineWidth: Appearance.sizes.diskCleanerRingStroke
                value: root.total > 0 ? DiskCleanerService.diskUsed / root.total : 0

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 0

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: Math.round(usage.value * 100) + "%"
                        font.pixelSize: Appearance.font.pixelSize.larger
                        font.variableAxes: Appearance.font.variableAxes.title
                    }
                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: "used"
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: false
                spacing: 0

                StyledText {
                    text: "Estimated savings"
                    color: Appearance.colors.colSubtext
                    font.pixelSize: Appearance.font.pixelSize.smallie
                }
                StyledText {
                    text: DiskCleanerService.formatBytes(root.selected)
                    font.pixelSize: Appearance.font.pixelSize.timer
                    font.variableAxes: Appearance.font.variableAxes.title
                    font.features: ({ "tnum": 1 })
                }
            }

            Item { Layout.fillWidth: true }

            ColumnLayout {
                Layout.fillWidth: false
                visible: !root.compact
                spacing: Appearance.spacing.xxs

                StyledText {
                    text: "Free now"
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colSubtext
                }
                StyledText {
                    text: DiskCleanerService.formatBytes(root.free)
                    font.pixelSize: Appearance.font.pixelSize.huge
                }
            }
            MaterialSymbol {
                visible: !root.compact
                text: "arrow_forward"
                iconSize: Appearance.font.pixelSize.huge
                color: Appearance.colors.colSubtext
            }
            ColumnLayout {
                Layout.fillWidth: false
                visible: !root.compact
                spacing: Appearance.spacing.xxs

                StyledText {
                    text: "After cleanup"
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colSubtext
                }
                StyledText {
                    text: DiskCleanerService.formatBytes(Math.min(root.total, root.free + root.selected))
                    font.pixelSize: Appearance.font.pixelSize.huge
                    font.variableAxes: Appearance.font.variableAxes.title
                    color: root.selected > 0 ? Appearance.m3colors.m3success : Appearance.colors.colOnSurface
                }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !root.showList

            ColumnLayout {
                anchors.centerIn: parent
                width: parent.width - 2 * Appearance.spacing.xl
                spacing: Appearance.spacing.m

                M3.LoadingIndicator {
                    Layout.alignment: Qt.AlignHCenter
                    visible: DiskCleanerService.scanning
                    loading: visible
                }
                MaterialSymbol {
                    Layout.alignment: Qt.AlignHCenter
                    visible: !DiskCleanerService.scanning
                    text: root.failed ? "error" : "check_circle"
                    iconSize: Appearance.font.pixelSize.timer
                    color: root.failed ? Appearance.colors.colError : Appearance.m3colors.m3success
                }
                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: DiskCleanerService.scanning ? "Scanning disk…"
                        : root.failed ? DiskCleanerService.error : "Nothing to clean"
                    font.pixelSize: Appearance.font.pixelSize.larger
                }
                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    visible: DiskCleanerService.scanning
                    text: "Checking packages, caches and Trash"
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colSubtext
                }
                M3.Button {
                    Layout.alignment: Qt.AlignHCenter
                    visible: !DiskCleanerService.scanning && root.failed
                    variant: "tonal"
                    materialIcon: "refresh"
                    text: "Try again"
                    onClicked: DiskCleanerService.scan()
                }
            }
        }

        StyledFlickable {
            id: list

            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.showList && root.overview
            clip: true
            contentHeight: tierColumn.implicitHeight + Appearance.spacing.m

            ColumnLayout {
                id: tierColumn

                x: Appearance.spacing.lg
                width: list.width - 2 * x
                spacing: Appearance.spacing.m

                Repeater {
                    model: DiskCleanerService.tiers

                    delegate: M3.Card {
                        id: card

                        required property var modelData
                        readonly property var cats: DiskCleanerService.categoriesIn(modelData.key)
                        readonly property int picked: cats.filter(c => DiskCleanerService.selection[c.id]).length
                        readonly property real bytes: cats.reduce((sum, c) => sum + c.size, 0)
                        readonly property var tone: root.tierColors(modelData.key)

                        Layout.fillWidth: true
                        visible: card.cats.length > 0
                        variant: card.picked > 0 ? "filled" : "outlined"
                        padding: Appearance.spacing.m
                        spacing: Appearance.spacing.m

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Appearance.spacing.s

                            Rectangle {
                                visible: !root.compact
                                Layout.preferredWidth: Appearance.sizes.diskCleanerTierIconSize
                                Layout.preferredHeight: Appearance.sizes.diskCleanerTierIconSize
                                radius: Appearance.rounding.full
                                color: card.tone.bg

                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    text: card.modelData.icon
                                    fill: 1
                                    iconSize: Appearance.font.pixelSize.larger
                                    color: card.tone.fg
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: Appearance.spacing.xxs

                                RowLayout {
                                    spacing: Appearance.spacing.s
                                    StyledText {
                                        text: card.modelData.title
                                        font.pixelSize: Appearance.font.pixelSize.normal
                                        font.variableAxes: Appearance.font.variableAxes.title
                                    }
                                    StyledText {
                                        visible: !root.compact && card.modelData.key === "safe"
                                        text: "Recommended"
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: Appearance.m3colors.m3success
                                    }
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    text: card.modelData.description
                                    wrapMode: Text.WordWrap
                                    font.pixelSize: Appearance.font.pixelSize.smallie
                                    color: Appearance.colors.colSubtext
                                }
                            }
                            StyledText {
                                text: DiskCleanerService.formatBytes(card.bytes)
                                font.features: ({ "tnum": 1 })
                                font.variableAxes: Appearance.font.variableAxes.title
                            }
                            M3.Checkbox {
                                id: groupCheck
                                Accessible.name: "Select all in " + card.modelData.title
                                enabled: !DiskCleanerService.busy
                                tristate: true
                                checkState: card.picked === 0 ? Qt.Unchecked
                                    : card.picked === card.cats.length ? Qt.Checked : Qt.PartiallyChecked
                                nextCheckState: () => checkState === Qt.Checked ? Qt.Unchecked : Qt.Checked
                                onClicked: DiskCleanerService.setTierSelected(card.modelData.key, checked)
                                M3.Tooltip {
                                    text: groupCheck.checked ? "Clear group" : "Select entire group"
                                }
                            }
                            M3.IconButton {
                                materialIcon: "chevron_right"
                                tooltip: "View details for " + card.modelData.title
                                enabled: !DiskCleanerService.busy
                                onClicked: root.detailTier = card.modelData
                            }
                        }

                        Flow {
                            Layout.fillWidth: true
                            Layout.leftMargin: root.compact ? 0 : Appearance.sizes.diskCleanerTierIconSize + Appearance.spacing.s
                            spacing: Appearance.spacing.xs

                            Repeater {
                                model: card.cats

                                delegate: M3.Chip {
                                    required property var modelData
                                    variant: "filter"
                                    compact: true
                                    materialIcon: modelData.icon
                                    text: modelData.label
                                    trailingText: DiskCleanerService.formatBytes(modelData.size)
                                    selected: !!DiskCleanerService.selection[modelData.id]
                                    enabled: !DiskCleanerService.busy
                                    onClicked: DiskCleanerService.setSelected(modelData.id, !selected)
                                }
                            }
                        }
                    }
                }
            }
        }

        Loader {
            Layout.fillWidth: true
            Layout.fillHeight: true
            active: !root.overview
            visible: active
            sourceComponent: DiskCleanerDetails { tier: root.detailTier }
        }

        M3.Divider { visible: root.showList }

        RowLayout {
            Layout.fillWidth: true
            Layout.margins: Appearance.spacing.m
            Layout.leftMargin: Appearance.spacing.lg
            Layout.rightMargin: Appearance.spacing.lg
            visible: root.showList
            spacing: Appearance.spacing.s

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Appearance.spacing.xxs

                StyledText {
                    Layout.fillWidth: true
                    text: root.count === 0 ? "Select categories to clean"
                        : root.count + (root.count === 1 ? " category selected" : " categories selected")
                            + (root.overview ? "" : " · " + DiskCleanerService.formatBytes(root.selected))
                    wrapMode: Text.WordWrap
                }
                RowLayout {
                    visible: root.count > 0
                    spacing: Appearance.spacing.xs

                    MaterialSymbol {
                        text: root.rootCount > 0 ? "lock" : "lock_open"
                        iconSize: Appearance.font.pixelSize.smallie
                        color: Appearance.colors.colSubtext
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: root.rootCount > 0
                            ? "Password required for " + root.rootCount + (root.rootCount === 1 ? " system category" : " system categories")
                            : "No password needed"
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                        wrapMode: Text.WordWrap
                    }
                }
            }
            M3.Button {
                visible: root.overview && !root.compact && (root.count > 0 || DiskCleanerService.categories.some(c => c.tier === "safe"))
                enabled: !DiskCleanerService.busy
                variant: "text"
                text: root.count > 0 ? "Clear selection" : "Select recommended"
                onClicked: {
                    if (root.count > 0)
                        DiskCleanerService.selection = {};
                    else
                        DiskCleanerService.setTierSelected("safe", true);
                }
            }
            M3.Button {
                visible: root.reviewing && !root.compact
                variant: "text"
                text: "Back"
                onClicked: root.back()
            }
            M3.Button {
                visible: root.overview
                variant: "filled"
                materialIcon: "fact_check"
                enabled: root.selected > 0 && !DiskCleanerService.busy
                text: DiskCleanerService.cleaning ? "Cleaning…" : DiskCleanerService.scanning ? "Scanning…" : "Review cleanup"
                onClicked: {
                    confirmGuard.restart();
                    root.reviewing = true;
                }
            }
            M3.Button {
                visible: !!root.detailTier
                variant: "tonal"
                text: "Done"
                onClicked: root.back()
            }
            M3.Button {
                visible: root.reviewing
                enabled: root.reviewing && !confirmGuard.running && root.selected > 0 && !DiskCleanerService.busy
                materialIcon: "delete"
                text: "Delete permanently"
                error: true
                onClicked: {
                    root.back();
                    DiskCleanerService.clean();
                }
            }
        }
    }

    M3.Snackbar {
        anchors.horizontalCenter: body.horizontalCenter
        anchors.bottom: body.bottom
        anchors.bottomMargin: Appearance.sizes.m3ButtonHeight + 3 * Appearance.spacing.m
        variant: root.warning ? "two-line" : "single-line"
        leadingIcon: root.warning ? "warning" : "check_circle"
        supportingText: root.warning
        text: root.toast
        visible: root.toast.length > 0
    }
}
