import QtQuick
import Quickshell
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services

QuickToggleModel {
    name: "Internet"
    statusText: !Network.networkingEnabled ? "Off" : Network.ethernet ? Network.ethernetName : Network.active?.ssid ?? "Not connected"
    tooltipText: "Turn all connections on or off"
    icon: Network.networkingEnabled ? Network.materialSymbol : "lan"
    toggled: Network.networkingEnabled
    mainAction: () => {
        Network.setNetworkingEnabled(!Network.networkingEnabled);
    }
    hasMenu: true
    altAction: () => {
        Quickshell.execDetached(["bash", "-c", `${Network.ethernet ? Apps.networkEthernet : Apps.network}`]);
        GlobalStates.sidebarRight?.close();
    }
}

