import QtQuick
import qs.modules.widgets.sidebarRight.volumeMixer

Loader {
    id: mixerLoader

    property bool shown: false
    property bool isSink: true

    signal dismissed()

    anchors.fill: parent
    active: false
    onShownChanged: {
        if (shown) {
            active = true;
            item.show = true;
            item.forceActiveFocus();
        } else if (item) {
            item.show = false;
        }
    }
    sourceComponent: VolumeDialog {
        isSink: mixerLoader.isSink
        onDismiss: mixerLoader.dismissed()
        // Unload once the closing animation is over.
        onVisibleChanged: if (!visible && !mixerLoader.shown) mixerLoader.active = false
    }
}
