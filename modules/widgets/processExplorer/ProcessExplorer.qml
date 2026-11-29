import QtQml
import Quickshell.Io
import Quickshell.Wayland
import qs.services
import qs.modules.common.widgets
import qs.modules.common.m3 as M3

/**
 * Process Explorer: live CPU, memory, disk and network usage above a sortable,
 * filterable process table, with signals and renice for the selected process.
 * Sampling (SystemMonitor) only runs while the panel is open.
 *
 *   qs -c skill ipc call processExplorer toggle
 */
Panel {
    id: root
    name: "processExplorer"
    description: "Toggle Process Explorer"
    manageIpc: false

    function open(): void {
        root.opened = true;
        dialog.open();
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

    Binding {
        target: SystemMonitor
        property: "active"
        value: root.opened
    }

    M3.DialogOverlay {
        id: dialog

        layerNamespace: "quickshell:processExplorer"
        keyboardFocus: WlrKeyboardFocus.Exclusive
        onDismissed: root.close()

        ProcessExplorerContent {
            onCloseRequested: root.close()
        }
    }

    IpcHandler {
        target: "processExplorer"

        function toggle(): void {
            root.toggle();
        }
        function open(): void {
            root.open();
        }
        function close(): void {
            root.close();
        }
    }
}
