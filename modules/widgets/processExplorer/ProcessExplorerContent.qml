pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.m3 as M3
import qs.modules.common.widgets

/**
 * The Process Explorer window: a title bar with pause control, the CPU
 * card, a column of memory / disks / network cards, and the process table with
 * the selected process's detail and actions. Design: "Process Explorer" page of
 * the Skill Shell design project.
 *
 * Keys: ↑↓ select, / filter, T tree, K end process, P pause, Esc close.
 */
M3.DialogCard {
    id: root

    signal closeRequested

    outlinedSurface: true
    focus: true

    readonly property real borderWidth: Appearance.sizes.m3OutlineWidth
    readonly property real gutter: Appearance.spacing.s
    readonly property real cardPadding: Appearance.spacing.m
    readonly property var sample: SystemMonitor.sample

    implicitWidth: Appearance.sizes.processExplorerWidth + 2 * Appearance.sizes.elevationMargin
    implicitHeight: 2 * (Appearance.sizes.elevationMargin + root.borderWidth) + body.implicitHeight

    // Table state
    property string sortKey: "cpu"
    property int sortDir: -1
    property string query: ""
    property string scope: "all"
    property bool tree: false
    property int selectedPid: -1
    property var visiblePids: []
    readonly property var selected: root.selectedPid >= 0
        ? (SystemMonitor.processes.find(process => process.pid === root.selectedPid) ?? null) : null

    // Signal dialog and feedback
    property bool dialogOpen: false
    property bool dialogLoaded: false
    property string signalKey: "TERM"
    property string toast: ""
    property bool toastSuccess: true
    property int pendingRemovalPid: -1

    readonly property var signals: [
        { key: "TERM", label: "SIGTERM", description: "Ask it to quit cleanly" },
        { key: "KILL", label: "SIGKILL", description: "Force stop now — unsaved work is lost" },
        { key: "STOP", label: "SIGSTOP", description: "Pause it until resumed" },
        { key: "HUP", label: "SIGHUP", description: "Hang up — many daemons reload config" }
    ]

    readonly property var columns: [
        { key: "pid", label: "PID", width: 56, alignRight: false },
        { key: "name", label: "NAME", width: -1, alignRight: false },
        { key: "user", label: "USER", width: 72, alignRight: false },
        { key: "state", label: "S", width: 20, alignRight: false, fixed: true },
        { key: "thr", label: "THR", width: 44, alignRight: true },
        { key: "cpu", label: "CPU%", width: 112, alignRight: true },
        { key: "mem", label: "MEM", width: 64, alignRight: true }
    ]
    function columnWidth(key: string): real {
        return root.columns.find(column => column.key === key)?.width ?? 0;
    }

    function levelColor(percent: real): color {
        return percent >= 80 ? Appearance.colors.colError
            : percent >= 50 ? Appearance.colors.colPrimary
            : Appearance.m3colors.m3success;
    }
    function stateColor(state: string): color {
        return state === "R" ? Appearance.m3colors.m3success
            : state === "T" || state === "t" ? Appearance.colors.colTertiary
            : state === "Z" ? Appearance.colors.colError
            : Appearance.colors.colSubtext;
    }
    function stateMeta(state: string): var {
        switch (state) {
        case "R": return { label: "Running", tone: "success" };
        case "T": case "t": return { label: "Stopped", tone: "primary" };
        case "D": return { label: "Disk wait", tone: "neutral" };
        case "Z": return { label: "Zombie", tone: "error" };
        case "I": return { label: "Idle", tone: "neutral" };
        default: return { label: "Sleeping", tone: "neutral" };
        }
    }
    function formatMem(bytes: real): string {
        const mib = bytes / 1024 / 1024;
        return mib >= 1024 ? `${(mib / 1024).toFixed(1)}G` : `${Math.round(mib)}M`;
    }
    function fixed1(value: real): string {
        return (Math.round(value * 10) / 10).toFixed(1);
    }

    // Filter, sort and (optionally) nest the sampled processes into table rows.
    function buildRows(): var {
        const q = root.query.trim().toLowerCase();
        let list = SystemMonitor.processes.filter(process => root.scope === "user" ? process.mine
            : root.scope === "system" ? !process.mine : true);
        if (q.length > 0)
            list = list.filter(process => process.name.toLowerCase().includes(q)
                || process.cmd.toLowerCase().includes(q) || String(process.pid).includes(q));
        const key = root.sortKey;
        const compare = (a, b) => typeof a[key] === "string"
            ? a[key].localeCompare(b[key]) * root.sortDir : (a[key] - b[key]) * root.sortDir;

        const rows = [];
        if (root.tree && q.length === 0) {
            const ids = new Set(list.map(process => process.pid));
            const children = {};
            for (const process of list) {
                const parent = ids.has(process.ppid) ? process.ppid : 0;
                (children[parent] = children[parent] || []).push(process);
            }
            const walk = (parent, depth) => {
                const kids = (children[parent] || []).slice().sort(compare);
                kids.forEach((process, i) => {
                    rows.push(Object.assign({}, process, { procState: process.state, depth: depth, last: i === kids.length - 1 }));
                    walk(process.pid, depth + 1);
                });
            };
            walk(0, 0);
        } else {
            for (const process of list.slice().sort(compare))
                rows.push(Object.assign({}, process, { procState: process.state, depth: 0, last: false }));
        }
        return rows;
    }

    // Update the model in place so the list keeps its scroll position.
    function refreshRows(): void {
        const rows = root.buildRows();
        for (let i = 0; i < rows.length; ++i) {
            if (i < processModel.count)
                processModel.set(i, rows[i]);
            else
                processModel.append(rows[i]);
        }
        if (processModel.count > rows.length)
            processModel.remove(rows.length, processModel.count - rows.length);
        root.visiblePids = rows.map(row => row.pid);
        if (root.selectedPid < 0 && rows.length > 0)
            root.select(rows[0].pid);
    }

    function select(pid: int): void {
        root.selectedPid = pid;
        SystemMonitor.track(pid);
        const index = root.visiblePids.indexOf(pid);
        if (index >= 0)
            processList.positionViewAtIndex(index, ListView.Contain);
    }

    function moveSelection(delta: int): void {
        if (root.visiblePids.length === 0)
            return;
        const index = root.visiblePids.indexOf(root.selectedPid);
        const next = index < 0 ? 0 : Math.max(0, Math.min(root.visiblePids.length - 1, index + delta));
        root.select(root.visiblePids[next]);
    }

    function setSort(key: string): void {
        if (root.sortKey === key) {
            root.sortDir = -root.sortDir;
        } else {
            root.sortKey = key;
            root.sortDir = key === "name" || key === "user" || key === "pid" ? 1 : -1;
        }
    }

    function openSignalDialog(): void {
        if (!root.selected)
            return;
        root.signalKey = "TERM";
        root.dialogLoaded = true;
        root.dialogOpen = true;
    }
    function closeSignalDialog(): void {
        root.dialogOpen = false;
        dialogUnload.restart();
    }
    function sendSelectedSignal(): void {
        const process = root.selected;
        root.closeSignalDialog();
        if (!process)
            return;
        root.pendingRemovalPid = root.signalKey === "TERM" || root.signalKey === "KILL" ? process.pid : -1;
        SystemMonitor.sendSignal(process.pid, process.name, root.signalKey);
    }
    function showToast(message: string, success: bool): void {
        root.toast = message;
        root.toastSuccess = success;
        toastTimer.restart();
    }

    Component.onCompleted: {
        root.animateIn();
        root.refreshRows();
    }
    onSortKeyChanged: root.refreshRows()
    onSortDirChanged: root.refreshRows()
    onQueryChanged: root.refreshRows()
    onScopeChanged: root.refreshRows()
    onTreeChanged: root.refreshRows()
    onAboutToAnimateIn: {
        root.query = "";
        searchField.text = "";
        root.dialogOpen = false;
        root.dialogLoaded = false;
        root.toast = "";
        root.forceActiveFocus();
    }

    Connections {
        target: SystemMonitor

        function onSampleChanged(): void {
            root.refreshRows();
        }
        function onActionFinished(success: bool, message: string): void {
            root.showToast(message, success);
            if (success && root.pendingRemovalPid === root.selectedPid) {
                // Select a neighbour of the ended process.
                const index = root.visiblePids.indexOf(root.selectedPid);
                const next = root.visiblePids[index + 1] ?? root.visiblePids[index - 1];
                if (next !== undefined)
                    root.select(next);
            }
            root.pendingRemovalPid = -1;
        }
    }

    Timer {
        id: toastTimer
        interval: 2600
        onTriggered: root.toast = ""
    }
    Timer {
        id: dialogUnload
        interval: Appearance.animation.elementMoveFast.duration
        onTriggered: if (!root.dialogOpen) root.dialogLoaded = false
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) {
            if (root.dialogOpen)
                root.closeSignalDialog();
            else
                root.closeRequested();
            event.accepted = true;
            return;
        }
        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
            return;
        if (root.dialogOpen) {
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.sendSelectedSignal();
                event.accepted = true;
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
                const keys = root.signals.map(signal => signal.key);
                const delta = event.key === Qt.Key_Down ? 1 : -1;
                const index = Math.max(0, Math.min(keys.length - 1, keys.indexOf(root.signalKey) + delta));
                root.signalKey = keys[index];
                event.accepted = true;
            }
            return;
        }
        if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
            root.moveSelection(event.key === Qt.Key_Down ? 1 : -1);
        } else if (event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp) {
            root.moveSelection(event.key === Qt.Key_PageDown ? 10 : -10);
        } else if (event.key === Qt.Key_Slash) {
            searchField.forceActiveFocus();
        } else if (event.key === Qt.Key_T) {
            root.tree = !root.tree;
        } else if (event.key === Qt.Key_P) {
            SystemMonitor.paused = !SystemMonitor.paused;
        } else if (event.key === Qt.Key_K) {
            root.openSignalDialog();
        } else {
            return;
        }
        event.accepted = true;
    }

    ListModel {
        id: processModel
    }

    ColumnLayout {
        id: body

        anchors.fill: parent
        anchors.margins: root.borderWidth
        spacing: 0

        // Title bar
        RowLayout {
            Layout.fillWidth: true
            Layout.margins: Appearance.spacing.s
            Layout.leftMargin: Appearance.spacing.lg
            spacing: Appearance.spacing.s

            StyledText {
                text: "Process Explorer"
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnSurface
            }
            Item {
                Layout.fillWidth: true
            }
            M3.IconButton {
                size: "xsmall"
                variant: "tonal"
                toggleable: true
                selected: SystemMonitor.paused
                materialIcon: SystemMonitor.paused ? "play_arrow" : "pause"
                tooltip: SystemMonitor.paused ? "Resume updates (P)" : "Pause updates (P)"
                onClicked: SystemMonitor.paused = !SystemMonitor.paused
            }
            M3.IconButton {
                size: "xsmall"
                materialIcon: "close"
                tooltip: "Close"
                onClicked: root.closeRequested()
            }
        }

        M3.Divider {}

        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: root.gutter
            spacing: root.gutter

            // CPU
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: cpuRow.implicitHeight + root.cardPadding * 2
                radius: Appearance.rounding.normal
                color: Appearance.colors.colLayer1

                RowLayout {
                    id: cpuRow

                    anchors.fill: parent
                    anchors.margins: root.cardPadding
                    anchors.leftMargin: Appearance.spacing.lg
                    anchors.rightMargin: Appearance.spacing.lg
                    spacing: Appearance.spacing.lg

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignTop
                        spacing: Appearance.spacing.s

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Appearance.spacing.s

                            MaterialSymbol {
                                text: "memory"
                                iconSize: Appearance.font.pixelSize.large
                                color: Appearance.colors.colPrimary
                            }
                            StyledText {
                                text: "CPU"
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                font.letterSpacing: 1
                                color: Appearance.colors.colSubtext
                            }
                            StyledText {
                                text: `${Math.round(root.sample?.cpu.total ?? 0)}%`
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: Appearance.font.pixelSize.huge
                                color: Appearance.colors.colOnSurface
                            }
                            StyledText {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: root.sample ? `${root.sample.cpu.model} · ${root.sample.cpu.cores} cores / ${root.sample.cpu.threads} threads` : ""
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: Appearance.colors.colSubtext
                            }
                            StyledText {
                                visible: root.sample?.cpu.freq != null
                                text: `${(root.sample?.cpu.freq ?? 0).toFixed(2)} GHz`
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: Appearance.colors.colSubtext
                            }
                            StyledText {
                                visible: root.sample?.cpu.temp != null
                                text: `${Math.round(root.sample?.cpu.temp ?? 0)}°C`
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: (root.sample?.cpu.temp ?? 0) >= 82 ? Appearance.colors.colError : Appearance.colors.colSubtext
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: Appearance.sizes.processExplorerGraphHeight
                            radius: Appearance.rounding.small
                            color: Appearance.colors.colLayer1

                            Graph {
                                anchors.fill: parent
                                values: SystemMonitor.cpuHistory.map(value => value / 100 * 0.96)
                                points: SystemMonitor.historyLength
                                alignment: Graph.Alignment.Right
                                fillOpacity: 0.16
                                lineWidth: 1.75
                                gridLines: 3
                            }
                            StyledText {
                                anchors { left: parent.left; top: parent.top; margins: Appearance.spacing.xs }
                                text: "100"
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                color: Appearance.colors.colSubtext
                            }
                            StyledText {
                                anchors { left: parent.left; bottom: parent.bottom; margins: Appearance.spacing.xs }
                                text: "0"
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                color: Appearance.colors.colSubtext
                            }
                            StyledText {
                                anchors { right: parent.right; bottom: parent.bottom; margins: Appearance.spacing.xs }
                                text: `${Math.round(SystemMonitor.historyLength * SystemMonitor.interval / 1000)}s`
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                color: Appearance.colors.colSubtext
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.preferredWidth: Appearance.sizes.processExplorerCoreGridWidth
                        Layout.fillHeight: true
                        spacing: Appearance.spacing.s

                        GridLayout {
                            id: coreGrid

                            readonly property var cores: root.sample?.cpu.perCore ?? []

                            Layout.fillWidth: true
                            Layout.topMargin: Appearance.spacing.xxs
                            columns: Math.max(2, Math.ceil(coreGrid.cores.length / 8))
                            columnSpacing: Appearance.spacing.m
                            rowSpacing: Appearance.spacing.xs

                            Repeater {
                                model: coreGrid.cores

                                delegate: RowLayout {
                                    id: core

                                    required property real modelData
                                    required property int index

                                    Layout.fillWidth: true
                                    spacing: Appearance.spacing.xs

                                    StyledText {
                                        Layout.preferredWidth: Appearance.spacing.xl
                                        text: `C${core.index}`
                                        font.family: Appearance.font.family.monospace
                                        font.pixelSize: Appearance.font.pixelSize.smallest
                                        color: Appearance.colors.colSubtext
                                    }
                                    M3.LinearProgressIndicator {
                                        Layout.fillWidth: true
                                        valueBarWidth: Appearance.spacing.xxl
                                        valueBarHeight: Appearance.spacing.xs
                                        value: core.modelData / 100
                                        highlightColor: root.levelColor(core.modelData)
                                    }
                                    StyledText {
                                        Layout.preferredWidth: Appearance.spacing.xxl + Appearance.spacing.xxs
                                        horizontalAlignment: Text.AlignRight
                                        text: `${Math.round(core.modelData)}%`
                                        font.family: Appearance.font.family.monospace
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: Appearance.colors.colOnLayer1
                                    }
                                }
                            }
                        }

                        Item {
                            Layout.fillHeight: true
                        }


                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: root.gutter

                // Memory, disks, network
                ColumnLayout {
                    Layout.preferredWidth: Appearance.sizes.processExplorerSideWidth
                    Layout.maximumWidth: Appearance.sizes.processExplorerSideWidth
                    Layout.fillHeight: true
                    spacing: root.gutter

                    // Memory
                    Rectangle {
                        id: memoryCard

                        readonly property var memory: root.sample?.memory ?? null
                        readonly property real total: Math.max(1, memoryCard.memory?.total ?? 1)
                        readonly property real usedFraction: (memoryCard.memory?.used ?? 0) / memoryCard.total
                        readonly property real cachedFraction: (memoryCard.memory?.cached ?? 0) / memoryCard.total

                        Layout.fillWidth: true
                        implicitHeight: memoryColumn.implicitHeight + root.cardPadding * 2
                        radius: Appearance.rounding.normal
                        color: Appearance.colors.colLayer1

                        ColumnLayout {
                            id: memoryColumn

                            anchors.fill: parent
                            anchors.margins: root.cardPadding
                            anchors.leftMargin: Appearance.spacing.lg
                            anchors.rightMargin: Appearance.spacing.lg
                            spacing: Appearance.spacing.s

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Appearance.spacing.s

                                MaterialSymbol {
                                    text: "memory_alt"
                                    iconSize: Appearance.font.pixelSize.large
                                    color: Appearance.colors.colPrimary
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    text: "MEMORY"
                                    font.pixelSize: Appearance.font.pixelSize.smallest
                                    font.letterSpacing: 1
                                    color: Appearance.colors.colSubtext
                                }
                                StyledText {
                                    text: SystemMonitor.formatBytes(memoryCard.memory?.used ?? 0)
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: Appearance.font.pixelSize.smallie
                                    color: Appearance.colors.colOnSurface
                                }
                                StyledText {
                                    text: `/ ${SystemMonitor.formatBytes(memoryCard.memory?.total ?? 0)}`
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: Appearance.colors.colSubtext
                                }
                            }

                            // Used and cached, stacked on one track
                            Item {
                                id: memoryBar

                                Layout.fillWidth: true
                                implicitHeight: Appearance.spacing.s + Appearance.spacing.xxs

                                Rectangle {
                                    anchors.fill: parent
                                    radius: Appearance.rounding.full
                                    color: Appearance.colors.colSurfaceContainerHighest
                                }
                                Rectangle {
                                    id: usedSegment
                                    height: parent.height
                                    width: memoryBar.width * memoryCard.usedFraction
                                    radius: Appearance.rounding.full
                                    color: Appearance.colors.colPrimary
                                    Behavior on width {
                                        animation: Appearance.animation.elementResize.numberAnimation.createObject(this)
                                    }
                                }
                                Rectangle {
                                    x: usedSegment.width + Appearance.spacing.xxs
                                    height: parent.height
                                    width: Math.max(0, memoryBar.width * memoryCard.cachedFraction - Appearance.spacing.xxs)
                                    radius: Appearance.rounding.full
                                    color: Appearance.colors.colSecondaryContainer
                                    Behavior on width {
                                        animation: Appearance.animation.elementResize.numberAnimation.createObject(this)
                                    }
                                }
                            }

                            Repeater {
                                model: memoryCard.memory ? [
                                    { label: "Used", value: memoryCard.memory.used, swatch: Appearance.colors.colPrimary },
                                    { label: "Cached", value: memoryCard.memory.cached, swatch: Appearance.colors.colSecondaryContainer },
                                    { label: "Available", value: memoryCard.memory.available, swatch: Appearance.colors.colOutline },
                                    { label: "Free", value: memoryCard.memory.free, swatch: Appearance.colors.colSurfaceContainerHighest }
                                ] : []

                                delegate: RowLayout {
                                    id: memoryRow

                                    required property var modelData

                                    Layout.fillWidth: true
                                    spacing: Appearance.spacing.s

                                    Rectangle {
                                        implicitWidth: Appearance.spacing.s
                                        implicitHeight: Appearance.spacing.s
                                        radius: Appearance.rounding.unsharpen
                                        color: memoryRow.modelData.swatch
                                    }
                                    StyledText {
                                        Layout.fillWidth: true
                                        text: memoryRow.modelData.label
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: Appearance.colors.colOnLayer1
                                    }
                                    StyledText {
                                        text: SystemMonitor.formatBytes(memoryRow.modelData.value)
                                        font.family: Appearance.font.family.monospace
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: Appearance.colors.colOnLayer1
                                    }
                                    StyledText {
                                        Layout.preferredWidth: Appearance.spacing.xxl + Appearance.spacing.xs
                                        horizontalAlignment: Text.AlignRight
                                        text: `${Math.round(memoryRow.modelData.value / memoryCard.total * 100)}%`
                                        font.family: Appearance.font.family.monospace
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: Appearance.colors.colSubtext
                                    }
                                }
                            }

                            M3.Divider {
                                Layout.topMargin: Appearance.spacing.xxs
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Appearance.spacing.s

                                StyledText {
                                    text: "Swap"
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: Appearance.colors.colOnLayer1
                                }
                                M3.LinearProgressIndicator {
                                    Layout.fillWidth: true
                                    visible: (memoryCard.memory?.swapTotal ?? 0) > 0
                                    valueBarWidth: Appearance.spacing.xxl
                                    valueBarHeight: Appearance.spacing.xs - Appearance.spacing.xxs
                                    value: (memoryCard.memory?.swapUsed ?? 0) / Math.max(1, memoryCard.memory?.swapTotal ?? 1)
                                    highlightColor: Appearance.colors.colTertiary
                                }
                                Item {
                                    Layout.fillWidth: true
                                    visible: (memoryCard.memory?.swapTotal ?? 0) <= 0
                                }
                                StyledText {
                                    text: (memoryCard.memory?.swapTotal ?? 0) > 0
                                        ? `${SystemMonitor.formatBytes(memoryCard.memory.swapUsed)} / ${SystemMonitor.formatBytes(memoryCard.memory.swapTotal)}`
                                        : "Off"
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: Appearance.colors.colSubtext
                                }
                            }
                        }
                    }

                    // Disks
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: diskColumn.implicitHeight + root.cardPadding * 2
                        radius: Appearance.rounding.normal
                        color: Appearance.colors.colLayer1

                        ColumnLayout {
                            id: diskColumn

                            anchors.fill: parent
                            anchors.margins: root.cardPadding
                            anchors.leftMargin: Appearance.spacing.lg
                            anchors.rightMargin: Appearance.spacing.lg
                            spacing: Appearance.spacing.s

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Appearance.spacing.s

                                MaterialSymbol {
                                    text: "hard_drive"
                                    iconSize: Appearance.font.pixelSize.large
                                    color: Appearance.colors.colPrimary
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    text: "DISKS"
                                    font.pixelSize: Appearance.font.pixelSize.smallest
                                    font.letterSpacing: 1
                                    color: Appearance.colors.colSubtext
                                }
                                StyledText {
                                    text: `R ${SystemMonitor.formatRate(root.sample?.diskRead ?? 0)} · W ${SystemMonitor.formatRate(root.sample?.diskWrite ?? 0)}`
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: Appearance.colors.colSubtext
                                }
                            }

                            Repeater {
                                model: root.sample?.disks ?? []

                                delegate: ColumnLayout {
                                    id: disk

                                    required property var modelData
                                    readonly property real fraction: disk.modelData.used / Math.max(1, disk.modelData.total)

                                    Layout.fillWidth: true
                                    spacing: Appearance.spacing.xs

                                    RowLayout {
                                        Layout.fillWidth: true

                                        StyledText {
                                            Layout.fillWidth: true
                                            elide: Text.ElideMiddle
                                            text: disk.modelData.mount
                                            font.family: Appearance.font.family.monospace
                                            font.pixelSize: Appearance.font.pixelSize.smaller
                                            color: Appearance.colors.colOnLayer1
                                        }
                                        StyledText {
                                            text: `${SystemMonitor.formatBytes(disk.modelData.used)} / ${SystemMonitor.formatBytes(disk.modelData.total)}`
                                            font.family: Appearance.font.family.monospace
                                            font.pixelSize: Appearance.font.pixelSize.smaller
                                            color: Appearance.colors.colSubtext
                                        }
                                    }
                                    M3.LinearProgressIndicator {
                                        Layout.fillWidth: true
                                        valueBarWidth: Appearance.spacing.xxl
                                        valueBarHeight: Appearance.spacing.xs
                                        value: disk.fraction
                                        highlightColor: disk.fraction >= 0.8 ? Appearance.colors.colError : Appearance.colors.colPrimary
                                    }
                                }
                            }
                        }
                    }

                    // Network
                    Rectangle {
                        id: networkCard

                        readonly property var net: root.sample?.net ?? null
                        readonly property real peak: SystemMonitor.upHistory.reduce((peak, value) => Math.max(peak, value),
            SystemMonitor.downHistory.reduce((peak, value) => Math.max(peak, value), 1024))

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        implicitHeight: networkColumn.implicitHeight + root.cardPadding * 2
                        radius: Appearance.rounding.normal
                        color: Appearance.colors.colLayer1

                        ColumnLayout {
                            id: networkColumn

                            anchors.fill: parent
                            anchors.margins: root.cardPadding
                            anchors.leftMargin: Appearance.spacing.lg
                            anchors.rightMargin: Appearance.spacing.lg
                            spacing: Appearance.spacing.s

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Appearance.spacing.s

                                MaterialSymbol {
                                    text: "lan"
                                    iconSize: Appearance.font.pixelSize.large
                                    color: Appearance.colors.colPrimary
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    text: "NETWORK"
                                    font.pixelSize: Appearance.font.pixelSize.smallest
                                    font.letterSpacing: 1
                                    color: Appearance.colors.colSubtext
                                }
                                StyledText {
                                    text: networkCard.net?.iface
                                        ? [networkCard.net.iface, networkCard.net.address].filter(part => part.length > 0).join(" · ")
                                        : "Offline"
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: Appearance.colors.colSubtext
                                }
                            }

                            Item {
                                Layout.fillWidth: true
                                implicitHeight: Appearance.sizes.processExplorerNetGraphHeight

                                Graph {
                                    anchors.fill: parent
                                    values: SystemMonitor.downHistory.map(value => value / networkCard.peak * 0.96)
                                    points: SystemMonitor.historyLength
                                    alignment: Graph.Alignment.Right
                                    fillOpacity: 0.18
                                    lineWidth: 1.5
                                }
                                Graph {
                                    anchors.fill: parent
                                    values: SystemMonitor.upHistory.map(value => value / networkCard.peak * 0.96)
                                    points: SystemMonitor.historyLength
                                    alignment: Graph.Alignment.Right
                                    color: Appearance.m3colors.m3success
                                    fillOpacity: 0
                                    lineWidth: 1.5
                                    dashed: true
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignTop
                                spacing: Appearance.spacing.xs

                                Repeater {
                                    model: [
                                        { icon: "south", rate: networkCard.net?.down ?? 0, label: `Down · ${SystemMonitor.formatBytes(networkCard.net?.downTotal ?? 0)} total`, tint: Appearance.colors.colPrimary },
                                        { icon: "north", rate: networkCard.net?.up ?? 0, label: `Up · ${SystemMonitor.formatBytes(networkCard.net?.upTotal ?? 0)} total`, tint: Appearance.m3colors.m3success }
                                    ]

                                    delegate: Rectangle {
                                        id: rateTile

                                        required property var modelData

                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 1
                                        implicitHeight: rateRow.implicitHeight + Appearance.spacing.s * 2
                                        radius: Appearance.rounding.small
                                        color: Appearance.colors.colLayer2

                                        RowLayout {
                                            id: rateRow

                                            anchors.fill: parent
                                            anchors.margins: Appearance.spacing.s
                                            spacing: Appearance.spacing.s

                                            MaterialSymbol {
                                                text: rateTile.modelData.icon
                                                iconSize: Appearance.font.pixelSize.normal
                                                color: rateTile.modelData.tint
                                            }
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 0

                                                StyledText {
                                                    text: SystemMonitor.formatRate(rateTile.modelData.rate)
                                                    font.family: Appearance.font.family.monospace
                                                    font.pixelSize: Appearance.font.pixelSize.smallie
                                                    color: Appearance.colors.colOnSurface
                                                }
                                                StyledText {
                                                    Layout.fillWidth: true
                                                    elide: Text.ElideRight
                                                    text: rateTile.modelData.label
                                                    font.pixelSize: Appearance.font.pixelSize.smallest
                                                    color: Appearance.colors.colSubtext
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            Item {
                                Layout.fillHeight: true
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Appearance.spacing.xs

                                Repeater {
                                    model: [
                                        { label: "Tasks", value: String(root.sample?.tasks ?? "—") },
                                        { label: "Running", value: String(root.sample?.running ?? "—") },
                                        { label: "Threads", value: String(root.sample?.threads ?? "—") }
                                    ]

                                    delegate: Rectangle {
                                        id: tile

                                        required property var modelData

                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 1
                                        implicitHeight: tileColumn.implicitHeight + Appearance.spacing.s * 2
                                        radius: Appearance.rounding.small
                                        color: Appearance.colors.colLayer2

                                        ColumnLayout {
                                            id: tileColumn

                                            anchors.fill: parent
                                            anchors.margins: Appearance.spacing.s
                                            anchors.leftMargin: Appearance.spacing.m
                                            spacing: Appearance.spacing.xxs

                                            StyledText {
                                                text: tile.modelData.label
                                                font.pixelSize: Appearance.font.pixelSize.smallest
                                                color: Appearance.colors.colSubtext
                                            }
                                            StyledText {
                                                text: tile.modelData.value
                                                font.family: Appearance.font.family.monospace
                                                font.pixelSize: Appearance.font.pixelSize.smallie
                                                color: Appearance.colors.colOnSurface
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Processes
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    implicitHeight: processColumn.implicitHeight
                    radius: Appearance.rounding.normal
                    color: Appearance.colors.colLayer1
                    clip: true

                    ColumnLayout {
                        id: processColumn

                        anchors.fill: parent
                        spacing: 0

                        // Filter, scope and tree toolbar
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.margins: Appearance.spacing.s
                            Layout.leftMargin: Appearance.spacing.m
                            Layout.rightMargin: Appearance.spacing.m
                            spacing: Appearance.spacing.s

                            M3.SearchBar {
                                id: searchField

                                Layout.fillWidth: true
                                Layout.maximumWidth: Appearance.sizes.processExplorerSideWidth - Appearance.spacing.xxl
                                compact: true
                                leftPadding: Appearance.spacing.xxl + Appearance.spacing.xs
                                rightPadding: Appearance.spacing.xxl + Appearance.spacing.xs
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                placeholderText: activeFocus ? "Filter by name, command or PID" : "Filter by name, command or PID   /"
                                onTextChanged: root.query = text
                                Keys.onPressed: event => {
                                    if (event.key === Qt.Key_Escape) {
                                        if (searchField.text.length > 0)
                                            searchField.text = "";
                                        root.forceActiveFocus();
                                        event.accepted = true;
                                    } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up
                                               || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                        root.forceActiveFocus();
                                        if (event.key === Qt.Key_Down || event.key === Qt.Key_Up)
                                            root.moveSelection(event.key === Qt.Key_Down ? 1 : -1);
                                        event.accepted = true;
                                    }
                                }

                                MaterialSymbol {
                                    anchors.left: parent.left
                                    anchors.leftMargin: Appearance.spacing.m
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "search"
                                    iconSize: Appearance.font.pixelSize.large
                                    color: Appearance.colors.colSubtext
                                }
                                M3.IconButton {
                                    anchors.right: parent.right
                                    anchors.rightMargin: Appearance.spacing.xs
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: searchField.text.length > 0
                                    size: "compact"
                                    materialIcon: "close"
                                    tooltip: "Clear filter"
                                    onClicked: {
                                        searchField.text = "";
                                        root.forceActiveFocus();
                                    }
                                }
                            }

                            M3.ButtonGroup {
                                Layout.fillWidth: false
                                variant: "segmented"
                                compact: true
                                options: [
                                    { displayName: "All", value: "all" },
                                    { displayName: "Mine", value: "user" },
                                    { displayName: "System", value: "system" }
                                ]
                                currentValue: root.scope
                                onSelected: value => root.scope = value
                            }

                            Item {
                                Layout.fillWidth: true
                            }

                            M3.Chip {
                                variant: "filter"
                                text: "Tree"
                                materialIcon: "account_tree"
                                selected: root.tree
                                onClicked: root.tree = !root.tree
                            }
                        }

                        M3.Divider {}

                        // Column headers
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.leftMargin: Appearance.spacing.xs + Appearance.spacing.s
                            Layout.rightMargin: Appearance.spacing.xs + Appearance.spacing.s
                            spacing: Appearance.spacing.s

                            Repeater {
                                model: root.columns

                                delegate: Item {
                                    id: header

                                    required property var modelData
                                    required property int index
                                    readonly property bool active: root.sortKey === header.modelData.key

                                    Layout.fillWidth: header.modelData.width < 0
                                    Layout.preferredWidth: header.modelData.width < 0 ? 0 : header.modelData.width
                                    // The name column's leading PID sits in the same row item
                                    // as the headline, so the headline starts a gap further in.
                                    Layout.leftMargin: header.index === 1 ? -Appearance.spacing.s + Appearance.spacing.xs : 0
                                    implicitHeight: Appearance.sizes.m3ChipHeightCompact

                                    StyledText {
                                        visible: header.modelData.fixed === true
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: header.modelData.label
                                        font.family: Appearance.font.family.monospace
                                        font.pixelSize: Appearance.font.pixelSize.smallest
                                        color: Appearance.colors.colSubtext
                                    }

                                    M3.Button {
                                        visible: header.modelData.fixed !== true
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: header.modelData.alignRight ? undefined : parent.left
                                        anchors.right: header.modelData.alignRight ? parent.right : undefined
                                        anchors.leftMargin: -Appearance.spacing.xs
                                        anchors.rightMargin: -Appearance.spacing.xs
                                        implicitHeight: Appearance.sizes.m3ChipHeightCompact
                                        leftPadding: Appearance.spacing.xs
                                        rightPadding: Appearance.spacing.xs
                                        variant: "text"
                                        toggleable: true
                                        selected: header.active
                                        selectedVariant: "tonal"
                                        onClicked: root.setSort(header.modelData.key)

                                        content: Component {
                                            Row {
                                                spacing: Appearance.spacing.xxs
                                                layoutDirection: header.modelData.alignRight ? Qt.RightToLeft : Qt.LeftToRight

                                                StyledText {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: header.modelData.label
                                                    font.family: Appearance.font.family.monospace
                                                    font.pixelSize: Appearance.font.pixelSize.smallest
                                                    font.letterSpacing: 0.6
                                                    color: header.active ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colSubtext
                                                }
                                                MaterialSymbol {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    visible: header.active
                                                    text: root.sortDir > 0 ? "arrow_upward" : "arrow_downward"
                                                    iconSize: Appearance.font.pixelSize.smaller
                                                    color: Appearance.colors.colOnSecondaryContainer
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        M3.Divider {}

                        // Rows
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.preferredHeight: Appearance.sizes.processExplorerListHeight
                                + (detail.visible ? 0 : detail.implicitHeight)

                            StyledListView {
                                id: processList

                                anchors.fill: parent
                                anchors.margins: Appearance.spacing.xs
                                clip: true
                                model: processModel
                                spacing: 0
                                boundsBehavior: Flickable.StopAtBounds

                                add: Transition {
                                    id: processEnter

                                    ParallelAnimation {
                                        NumberAnimation {
                                            property: "y"
                                            from: processEnter.ViewTransition.destination.y - processEnter.ViewTransition.item.height
                                            to: processEnter.ViewTransition.destination.y
                                            duration: Appearance.animation.elementMove.duration
                                            easing.type: Appearance.animation.elementMove.type
                                            easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
                                        }
                                        NumberAnimation {
                                            property: "opacity"
                                            from: 0
                                            to: 1
                                            duration: Appearance.animation.elementMove.duration
                                            easing.type: Appearance.animation.elementMove.type
                                            easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
                                        }
                                    }
                                }

                                delegate: M3.ListItem {
                                    id: row

                                    required property int index
                                    required property int pid
                                    required property string name
                                    required property string user
                                    required property string procState
                                    required property int thr
                                    required property real cpu
                                    required property real mem
                                    required property int depth
                                    required property bool last

                                    width: ListView.view.width
                                    compact: true
                                    density: -3
                                    selected: row.pid === root.selectedPid
                                    text: row.name
                                    onClicked: {
                                        root.select(row.pid);
                                        root.forceActiveFocus();
                                    }
                                    onDoubleClicked: {
                                        root.select(row.pid);
                                        root.openSignalDialog();
                                    }

                                    headlineLeadingData: [
                                        StyledText {
                                            Layout.preferredWidth: root.columnWidth("pid")
                                            text: row.pid
                                            font.family: Appearance.font.family.monospace
                                            font.pixelSize: Appearance.font.pixelSize.smaller
                                            color: row.supportingColor
                                        },
                                        Item {
                                            visible: root.tree && root.query.length === 0 && row.depth > 0
                                            implicitWidth: Math.max(0, row.depth - 1) * Appearance.spacing.m
                                        },
                                        StyledText {
                                            visible: root.tree && root.query.length === 0 && row.depth > 0
                                            text: row.last ? "└" : "├"
                                            font.family: Appearance.font.family.monospace
                                            font.pixelSize: Appearance.font.pixelSize.smaller
                                            color: Appearance.colors.colOutline
                                        }
                                    ]

                                    StyledText {
                                        Layout.preferredWidth: root.columnWidth("user")
                                        elide: Text.ElideRight
                                        text: row.user
                                        font.family: Appearance.font.family.monospace
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: row.supportingColor
                                    }
                                    StyledText {
                                        Layout.preferredWidth: root.columnWidth("state")
                                        text: row.procState
                                        font.family: Appearance.font.family.monospace
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: row.selected ? row.headlineColor : root.stateColor(row.procState)
                                    }
                                    StyledText {
                                        Layout.preferredWidth: root.columnWidth("thr")
                                        horizontalAlignment: Text.AlignRight
                                        text: row.thr
                                        font.family: Appearance.font.family.monospace
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: row.supportingColor
                                    }
                                    RowLayout {
                                        Layout.preferredWidth: root.columnWidth("cpu")
                                        Layout.maximumWidth: root.columnWidth("cpu")
                                        spacing: Appearance.spacing.s

                                        M3.LinearProgressIndicator {
                                            Layout.preferredWidth: root.columnWidth("cpu") - Appearance.spacing.xxl - Appearance.spacing.s * 2
                                            valueBarWidth: Appearance.spacing.xxl
                                            valueBarHeight: Appearance.spacing.xxs * 2
                                            value: Math.min(100, row.cpu) / 100
                                            highlightColor: root.levelColor(row.cpu)
                                        }
                                        StyledText {
                                            Layout.preferredWidth: Appearance.spacing.xxl + Appearance.spacing.s
                                            horizontalAlignment: Text.AlignRight
                                            text: root.fixed1(row.cpu)
                                            font.family: Appearance.font.family.monospace
                                            font.pixelSize: Appearance.font.pixelSize.smaller
                                            color: row.headlineColor
                                        }
                                    }
                                    StyledText {
                                        Layout.preferredWidth: root.columnWidth("mem")
                                        horizontalAlignment: Text.AlignRight
                                        text: root.formatMem(row.mem)
                                        font.family: Appearance.font.family.monospace
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: row.headlineColor
                                    }
                                }
                            }

                            ColumnLayout {
                                anchors.centerIn: parent
                                visible: SystemMonitor.ready && processModel.count === 0
                                spacing: Appearance.spacing.s

                                MaterialSymbol {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: "search_off"
                                    iconSize: Appearance.font.pixelSize.title + Appearance.spacing.s
                                    color: Appearance.colors.colSubtext
                                }
                                StyledText {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: root.query.length > 0 ? `No processes match “${root.query}”` : "No processes"
                                    font.pixelSize: Appearance.font.pixelSize.smallie
                                    color: Appearance.colors.colOnLayer1
                                }
                            }

                            M3.LoadingIndicator {
                                anchors.centerIn: parent
                                visible: !SystemMonitor.ready
                                loading: !SystemMonitor.ready
                            }
                        }

                        // Selected process
                        M3.Divider {
                            visible: detail.visible
                        }
                        Rectangle {
                            id: detail

                            readonly property var process: root.selected
                            readonly property var meta: root.stateMeta(detail.process?.state ?? "S")
                            readonly property bool stopped: detail.process?.state === "T" || detail.process?.state === "t"

                            Layout.fillWidth: true
                            visible: detail.process !== null
                            implicitHeight: detailRow.implicitHeight + Appearance.spacing.m * 2
                            color: Appearance.colors.colLayer2

                            RowLayout {
                                id: detailRow

                                anchors.fill: parent
                                anchors.margins: Appearance.spacing.m
                                anchors.leftMargin: Appearance.spacing.lg
                                anchors.rightMargin: Appearance.spacing.lg
                                spacing: Appearance.spacing.lg

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: Appearance.spacing.s

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: Appearance.spacing.s

                                        StyledText {
                                            Layout.maximumWidth: Appearance.sizes.processExplorerSideWidth
                                            elide: Text.ElideRight
                                            text: detail.process?.name ?? ""
                                            font.pixelSize: Appearance.font.pixelSize.small
                                            color: Appearance.colors.colOnSurface
                                        }
                                        StyledText {
                                            text: `PID ${detail.process?.pid ?? ""} · parent ${detail.process?.ppid ?? ""}`
                                            font.family: Appearance.font.family.monospace
                                            font.pixelSize: Appearance.font.pixelSize.smaller
                                            color: Appearance.colors.colSubtext
                                        }
                                        StatusBadge {
                                            text: detail.meta.label
                                            tone: detail.meta.tone
                                        }
                                        Item {
                                            Layout.fillWidth: true
                                        }
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true
                                        implicitHeight: commandText.implicitHeight + Appearance.spacing.s * 2
                                        radius: Appearance.rounding.verysmall
                                        color: Appearance.colors.colLayer1

                                        StyledText {
                                            id: commandText

                                            anchors.fill: parent
                                            anchors.margins: Appearance.spacing.s
                                            anchors.leftMargin: Appearance.spacing.m
                                            anchors.rightMargin: Appearance.spacing.m
                                            verticalAlignment: Text.AlignVCenter
                                            elide: Text.ElideRight
                                            text: detail.process?.cmd ?? ""
                                            font.family: Appearance.font.family.monospace
                                            font.pixelSize: Appearance.font.pixelSize.smallest
                                            color: Appearance.colors.colOnLayer1
                                        }
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        textFormat: Text.StyledText
                                        readonly property string valueColor: Appearance.colors.colOnLayer1
                                        text: detail.process
                                            ? [["user", detail.process.user], ["started", detail.process.start], ["threads", detail.process.thr],
                                               ["mem", `${root.formatMem(detail.process.mem)} · ${root.fixed1(detail.process.mem / Math.max(1, root.sample?.memory.total ?? 1) * 100)}%`]]
                                                .map(pair => `${pair[0]} <font color="${valueColor}">${pair[1]}</font>`).join("&nbsp;&nbsp;&nbsp;&nbsp;")
                                            : ""
                                        font.family: Appearance.font.family.monospace
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: Appearance.colors.colSubtext
                                    }
                                }

                                ColumnLayout {
                                    Layout.preferredWidth: Appearance.sizes.processExplorerSparklineWidth
                                    spacing: Appearance.spacing.xs

                                    RowLayout {
                                        Layout.fillWidth: true

                                        StyledText {
                                            Layout.fillWidth: true
                                            text: "CPU"
                                            font.pixelSize: Appearance.font.pixelSize.smallest
                                            color: Appearance.colors.colSubtext
                                        }
                                        StyledText {
                                            text: `${root.fixed1(detail.process?.cpu ?? 0)}%`
                                            font.family: Appearance.font.family.monospace
                                            font.pixelSize: Appearance.font.pixelSize.smaller
                                            color: Appearance.colors.colPrimary
                                        }
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true
                                        implicitHeight: Appearance.sizes.processExplorerSparklineHeight
                                        radius: Appearance.rounding.verysmall
                                        color: Appearance.colors.colLayer1

                                        Graph {
                                            anchors.fill: parent
                                            values: SystemMonitor.trackedHistory.map(value => value / 100 * 0.96)
                                            points: SystemMonitor.historyLength
                                            alignment: Graph.Alignment.Right
                                            fillOpacity: 0.2
                                            lineWidth: 1.5
                                        }
                                    }
                                }

                                ColumnLayout {
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: Appearance.spacing.xs

                                    RowLayout {
                                        spacing: Appearance.spacing.xs

                                        StyledText {
                                            Layout.preferredWidth: Appearance.spacing.xxl + Appearance.spacing.xs
                                            text: "Nice"
                                            font.pixelSize: Appearance.font.pixelSize.smaller
                                            color: Appearance.colors.colSubtext
                                        }
                                        M3.IconButton {
                                            size: "xsmall"
                                            variant: "tonal"
                                            materialIcon: "remove"
                                            tooltip: "Raise priority"
                                            enabled: (detail.process?.nice ?? -20) > -20
                                            onClicked: SystemMonitor.renice(detail.process.pid, detail.process.name, detail.process.nice - 1)
                                        }
                                        StyledText {
                                            Layout.preferredWidth: Appearance.spacing.xxl
                                            horizontalAlignment: Text.AlignHCenter
                                            text: detail.process?.nice ?? 0
                                            font.family: Appearance.font.family.monospace
                                            font.pixelSize: Appearance.font.pixelSize.smallie
                                            color: Appearance.colors.colOnSurface
                                        }
                                        M3.IconButton {
                                            size: "xsmall"
                                            variant: "tonal"
                                            materialIcon: "add"
                                            tooltip: "Lower priority"
                                            enabled: (detail.process?.nice ?? 19) < 19
                                            onClicked: SystemMonitor.renice(detail.process.pid, detail.process.name, detail.process.nice + 1)
                                        }
                                    }
                                    RowLayout {
                                        spacing: Appearance.spacing.xs

                                        M3.Button {
                                            visible: detail.stopped
                                            variant: "tonal"
                                            materialIcon: "play_arrow"
                                            text: "Resume"
                                            onClicked: SystemMonitor.sendSignal(detail.process.pid, detail.process.name, "CONT")
                                        }
                                        M3.Button {
                                            variant: "tonal"
                                            error: true
                                            materialIcon: "cancel"
                                            text: "End process…"
                                            onClicked: root.openSignalDialog()
                                        }
                                    }
                                }
                            }
                        }

                        // Key hints
                        M3.Divider {}
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.margins: Appearance.spacing.s
                            Layout.leftMargin: Appearance.spacing.lg
                            Layout.rightMargin: Appearance.spacing.lg
                            spacing: Appearance.spacing.m

                            Repeater {
                                model: [
                                    { key: "↑↓", label: "select" },
                                    { key: "/", label: "filter" },
                                    { key: "T", label: "tree" },
                                    { key: "K", label: "end" },
                                    { key: "P", label: "pause" }
                                ]

                                delegate: Row {
                                    id: hint

                                    required property var modelData

                                    spacing: Appearance.spacing.xs

                                    KeyboardKey {
                                        anchors.verticalCenter: parent.verticalCenter
                                        key: hint.modelData.key
                                        pixelSize: Appearance.font.pixelSize.smallest
                                        borderColor: Appearance.colors.colOutlineVariant
                                        keyColor: Appearance.colors.colLayer4Base
                                        borderRadius: Appearance.rounding.unsharpenmore
                                        extraBottomBorderWidth: Appearance.spacing.xxs
                                    }
                                    StyledText {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: hint.modelData.label
                                        font.pixelSize: Appearance.font.pixelSize.smallest
                                        color: Appearance.colors.colSubtext
                                    }
                                }
                            }
                            Item {
                                Layout.fillWidth: true
                            }
                            StyledText {
                                text: `${processModel.count} of ${SystemMonitor.processes.length} processes${SystemMonitor.paused ? " · paused" : ""}`
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                color: Appearance.colors.colSubtext
                            }
                        }
                    }
                }
            }
        }
    }

    // Signal dialog
    Loader {
        anchors.fill: body
        active: root.dialogLoaded
        z: 10

        sourceComponent: M3.Dialog {
            id: signalDialog

            readonly property var process: root.selected

            backgroundWidth: Appearance.sizes.processExplorerSignalDialogWidth
            show: false
            Component.onCompleted: signalDialog.show = Qt.binding(() => root.dialogOpen)
            onDismiss: root.closeSignalDialog()

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Appearance.spacing.xs

                M3.DialogTitle {
                    Layout.fillWidth: true
                    text: `End ${signalDialog.process?.name ?? "process"}?`
                    font.pixelSize: Appearance.font.pixelSize.larger
                }
                StyledText {
                    text: `PID ${signalDialog.process?.pid ?? ""} · ${signalDialog.process?.user ?? ""}`
                    font.family: Appearance.font.family.monospace
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Appearance.spacing.xxs

                Repeater {
                    model: root.signals

                    delegate: M3.ListItem {
                        id: signalItem

                        required property var modelData
                        readonly property bool isChecked: root.signalKey === signalItem.modelData.key

                        Layout.fillWidth: true
                        compact: true
                        monospace: true
                        selected: signalItem.isChecked
                        text: signalItem.modelData.label
                        supportingText: signalItem.modelData.description
                        onClicked: root.signalKey = signalItem.modelData.key

                        M3.RadioButton {
                            checkable: false
                            checked: signalItem.isChecked
                            activeColor: signalItem.modelData.key === "KILL" ? Appearance.colors.colError : Appearance.colors.colPrimary
                            onClicked: root.signalKey = signalItem.modelData.key
                        }
                    }
                }
            }

            M3.DialogButtonRow {
                Layout.fillWidth: true

                Item {
                    Layout.fillWidth: true
                }
                M3.Button {
                    variant: "text"
                    text: "Cancel"
                    onClicked: root.closeSignalDialog()
                }
                M3.Button {
                    variant: "filled"
                    error: root.signalKey === "KILL"
                    materialIcon: "send"
                    text: `Send SIG${root.signalKey}`
                    onClicked: root.sendSelectedSignal()
                }
            }
        }
    }

    // Feedback after a signal or renice
    M3.Snackbar {
        anchors.horizontalCenter: body.horizontalCenter
        anchors.bottom: body.bottom
        anchors.bottomMargin: Appearance.spacing.xxl + Appearance.spacing.lg
        z: 20
        leadingIcon: root.toastSuccess ? "check_circle" : "error"
        text: root.toast
        opacity: root.toast.length > 0 ? 1 : 0
        visible: opacity > 0
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
    }
}
