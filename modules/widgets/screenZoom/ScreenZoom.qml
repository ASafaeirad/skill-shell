pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.modules.common.widgets

Panel {
    id: root
    name: "screenZoom"
    description: "Zoom, spotlight and annotate the focused screen"

    property var targetScreen
    onAboutToOpen: {
        if (!opened)
            targetScreen = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0];
    }

    Loader {
        active: root.opened
        sourceComponent: ScreenZoomPanel {
            screen: root.targetScreen
            onDismiss: root.close()
        }
    }
}
