pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.modules.common
import qs.modules.common.m3 as M3
import qs.modules.common.widgets
import qs.services
import qs.services.network

ControlPage {
    id: root

    title: "Internet"
    checked: Network.networkingEnabled
    onSwitched: checked => Network.setNetworkingEnabled(checked)

    function scan() {
        if (!Network.networkingEnabled)
            return;
        Network.enableWifi();
        Network.rescanWifi();
    }

    Component.onCompleted: root.scan()

    Connections {
        target: Network
        function onNetworkingEnabledChanged() {
            root.scan();
        }
    }

    PageEmptyState {
        visible: !Network.networkingEnabled
        icon: "lan"
        title: "Internet is off"
        description: "Turn it on to see your connections."
        actionText: "Turn on"
        onTriggered: Network.setNetworkingEnabled(true)
    }

    Rectangle {
        visible: Network.networkingEnabled && Network.ethernet
        Layout.fillWidth: true
        implicitHeight: Appearance.sizes.m3ListItemOneLineHeight
        radius: Appearance.rounding.small
        color: Appearance.colors.colSecondaryContainer

        M3.ListItem {
            anchors.fill: parent
            dense: true
            interactive: false
            selected: true
            leadingIcon: "lan"
            text: Network.ethernetName
            supportingText: "Connected"
        }
    }

    RowLayout {
        visible: Network.networkingEnabled
        Layout.fillWidth: true

        PageSectionTitle {
            text: "Wi-Fi networks"
        }
        M3.IconButton {
            materialIcon: "refresh"
            enabled: !Network.wifiScanning
            tooltip: "Scan again"
            onClicked: root.scan()
        }
    }

    M3.LinearProgressIndicator {
        visible: Network.networkingEnabled && Network.wifiScanning
        Layout.fillWidth: true
        indeterminate: true
    }

    StyledListView {
        id: networks

        visible: Network.networkingEnabled
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        spacing: Appearance.spacing.xxs
        animateAppearance: false

        model: ScriptModel {
            values: Network.friendlyWifiNetworks
        }
        delegate: WifiNetworkItem {
            required property WifiAccessPoint modelData

            wifiNetwork: modelData
            width: ListView.view.width
        }

        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            y: Appearance.spacing.xl
            visible: networks.count === 0
            text: Network.wifiScanning ? "Looking for networks…" : "No networks found"
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colOnLayer1
        }
    }

    M3.Button {
        visible: Network.networkingEnabled
        variant: "text"
        text: "Connection details"
        labelSize: Appearance.font.pixelSize.smallie
        leftPadding: Appearance.spacing.m
        rightPadding: Appearance.spacing.m
        onClicked: {
            Quickshell.execDetached(["bash", "-c", Network.ethernet ? Apps.networkEthernet : Apps.network]);
            GlobalStates.sidebarRight?.close();
        }
    }
}
