pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import qs
import qs.modules.common
import qs.modules.common.m3 as M3
import qs.modules.common.widgets
import qs.services

ControlPage {
    id: root

    readonly property BluetoothAdapter adapter: Bluetooth.defaultAdapter
    readonly property bool scanning: root.adapter?.discovering ?? false
    readonly property bool hasDevices: BluetoothStatus.friendlyDeviceList.length > 0

    title: "Bluetooth"
    checked: BluetoothStatus.enabled
    switchEnabled: BluetoothStatus.available
    onSwitched: checked => root.setEnabled(checked)

    function setEnabled(enabled) {
        if (root.adapter)
            root.adapter.enabled = enabled;
    }

    function setScanning(scanning) {
        if (root.adapter?.enabled)
            root.adapter.discovering = scanning;
    }

    // Discovery costs power and radio time, so it ends with the page.
    Component.onDestruction: root.setScanning(false)

    PageEmptyState {
        visible: !BluetoothStatus.enabled
        icon: "bluetooth_disabled"
        title: BluetoothStatus.available ? "Bluetooth is off" : "No Bluetooth adapter"
        description: BluetoothStatus.available ? "Turn it on to connect a device." : ""
        actionText: BluetoothStatus.available ? "Turn on" : ""
        onTriggered: root.setEnabled(true)
    }

    PageEmptyState {
        visible: BluetoothStatus.enabled && !root.hasDevices
        icon: root.scanning ? "bluetooth_searching" : "bluetooth"
        title: root.scanning ? "Scanning…" : "No devices connected"
        description: root.scanning ? "Keep your device close and in pairing mode." : "Put your device in pairing mode, then scan for it."
        actionText: root.scanning ? "Stop scanning" : "Scan for devices"
        actionVariant: root.scanning ? "tonal" : "filled"
        onTriggered: root.setScanning(!root.scanning)
    }

    RowLayout {
        visible: BluetoothStatus.enabled && root.hasDevices
        Layout.fillWidth: true

        PageSectionTitle {
            text: root.scanning ? "Scanning…" : "Devices"
        }
        M3.IconButton {
            materialIcon: root.scanning ? "stop" : "refresh"
            tooltip: root.scanning ? "Stop scanning" : "Scan for devices"
            onClicked: root.setScanning(!root.scanning)
        }
    }

    M3.LinearProgressIndicator {
        visible: root.scanning && root.hasDevices
        Layout.fillWidth: true
        indeterminate: true
    }

    StyledListView {
        visible: BluetoothStatus.enabled && root.hasDevices
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        spacing: Appearance.spacing.xxs
        animateAppearance: false

        model: ScriptModel {
            values: BluetoothStatus.friendlyDeviceList
        }
        delegate: BluetoothDeviceItem {
            required property BluetoothDevice modelData

            device: modelData
            width: ListView.view.width
        }
    }

    M3.Button {
        visible: BluetoothStatus.enabled && root.hasDevices
        variant: "text"
        text: "Bluetooth settings"
        labelSize: Appearance.font.pixelSize.smallie
        leftPadding: Appearance.spacing.m
        rightPadding: Appearance.spacing.m
        onClicked: {
            Quickshell.execDetached(["bash", "-c", Apps.bluetooth]);
            GlobalStates.sidebarRight?.close();
        }
    }
}
