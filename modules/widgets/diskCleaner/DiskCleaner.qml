import QtQml
import Quickshell.Io
import Quickshell.Wayland
import qs.services
import qs.modules.common.widgets
import qs.modules.common.m3 as M3

/**
 * Disk Cleaner: reclaimable space grouped by what deleting it costs, with one
 * button to free the selected part. Scans when opened (results are kept for
 * ten minutes) and again after each clean.
 *
 *   qs -c skill ipc call diskCleaner toggle
 */
Panel {
    id: root
    name: "diskCleaner"
    description: "Toggle Disk Cleaner"
    manageIpc: false

    readonly property int rescanAfter: 10 * 60 * 1000
    property real lastScan: 0

    function open(): void {
        root.opened = true;
        dialog.open();
        if (!DiskCleanerService.scanned || Date.now() - root.lastScan > root.rescanAfter) {
            root.lastScan = Date.now();
            DiskCleanerService.scan();
        }
    }

    function close(): void {
        dialog.close();
        root.opened = false;
    }

    function toggle(): void {
        if (root.opened)
            root.close();
        else
            root.open();
    }

    M3.DialogOverlay {
        id: dialog

        layerNamespace: "quickshell:diskCleaner"
        keyboardFocus: WlrKeyboardFocus.Exclusive
        onDismissed: root.close()

        DiskCleanerContent {
            onCloseRequested: root.close()
        }
    }

    IpcHandler {
        target: "diskCleaner"

        function toggle(): void {
            root.toggle();
        }
        function open(): void {
            root.open();
        }
        function close(): void {
            root.close();
        }
        function scan(): void {
            DiskCleanerService.scan();
        }
    }
}
