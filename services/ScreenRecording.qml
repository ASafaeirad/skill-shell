pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property bool active: recorderCheck.found

    Process {
        id: recorderCheck
        property bool found: false
        command: ["pidof", "-s", "wf-recorder"]
        onExited: exitCode => found = exitCode === 0
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: recorderCheck.running = true
    }
}
