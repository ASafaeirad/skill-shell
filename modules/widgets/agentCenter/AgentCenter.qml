import QtQml
import Quickshell.Io
import Quickshell.Wayland
import qs.services
import qs.modules.common.widgets
import qs.modules.common.m3 as M3

Panel {
    id: root
    name: "agents"
    description: "Toggle Agent Center"
    manageIpc: false
    property string selection: ""

    function open(): void {
        AgentSessions.refresh();
        root.opened = true;
        dialog.open();
    }

    function close(): void {
        dialog.close();
        root.opened = false;
        root.selection = "";
    }

    Binding {
        target: AgentSessions
        property: "active"
        value: root.opened
    }

    Connections {
        target: AgentSessions
        function onShowSession(name) {
            root.selection = name;
            root.open();
        }
    }

    M3.DialogOverlay {
        id: dialog
        layerNamespace: "quickshell:agents"
        keyboardFocus: WlrKeyboardFocus.Exclusive
        onDismissed: root.close()

        AgentCenterContent {
            selection: root.selection
            onCloseRequested: root.close()
        }
    }

    IpcHandler {
        target: "agents"
        function open(): void { root.open(); }
        function close(): void { root.close(); }
        function toggle(): void { root.toggle(); }
        function refresh(): void { AgentSessions.refresh(); }
        function status(): string {
            return JSON.stringify({opened: root.opened, count: AgentSessions.sessions.length, waiting: AgentSessions.waiting});
        }
    }
}
