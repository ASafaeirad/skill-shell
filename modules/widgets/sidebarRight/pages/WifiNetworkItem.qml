import QtQuick
import QtQuick.Layouts
import qs
import qs.modules.common
import qs.modules.common.m3 as M3
import qs.modules.common.widgets
import qs.services
import qs.services.network

/**
 * One Wi-Fi network. A click connects, or disconnects the current one; a secured network
 * with no stored profile opens its password field first.
 */
Rectangle {
    id: root

    required property WifiAccessPoint wifiNetwork
    readonly property bool connected: root.wifiNetwork?.active ?? false
    // NetworkManager is bringing this network up; the row can't be clicked again yet.
    readonly property bool connecting: Network.wifiConnectTarget === root.wifiNetwork && !root.connected
    readonly property bool secure: root.wifiNetwork?.isSecure ?? false
    readonly property bool saved: Network.isSaved(root.wifiNetwork)
    readonly property bool asking: root.wifiNetwork?.askingPassword ?? false
    readonly property int strength: root.wifiNetwork?.strength ?? 0
    readonly property string signalIcon: root.strength > 80 ? "signal_wifi_4_bar" : root.strength > 60 ? "network_wifi_3_bar" : root.strength > 40 ? "network_wifi_2_bar" : root.strength > 20 ? "network_wifi_1_bar" : "signal_wifi_0_bar"

    function activate() {
        if (root.connected)
            Network.disconnectWifiNetwork();
        else if (root.asking)
            root.wifiNetwork.askingPassword = false;
        else if (root.secure && !root.saved)
            root.wifiNetwork.askingPassword = true;
        else
            Network.connectToWifiNetwork(root.wifiNetwork);
    }

    function submitPassword() {
        if (passwordField.text.length === 0)
            return;
        Network.changePassword(root.wifiNetwork, passwordField.text);
        passwordField.clear();
    }

    onAskingChanged: if (asking) passwordField.forceActiveFocus()

    implicitHeight: content.implicitHeight
    height: implicitHeight
    clip: true
    radius: Appearance.rounding.small
    color: root.asking ? Appearance.colors.colLayer3 : "transparent"

    Behavior on height {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }

    ColumnLayout {
        id: content

        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 0

        M3.ListItem {
            Layout.fillWidth: true
            dense: true
            enabled: !root.connecting
            selected: root.connected
            leadingIcon: root.signalIcon
            text: root.wifiNetwork?.ssid ?? "Unknown"
            supportingText: root.connected ? "Connected"
                : root.connecting ? "Connecting…"
                : root.wifiNetwork?.connectFailed ? (root.secure ? "Couldn't connect. Check the password" : "Couldn't connect")
                : root.saved ? "Saved"
                : root.secure ? "Needs a password" : "Open network"
            trailingIcon: root.connected ? "check" : root.secure ? "lock" : ""
            onClicked: root.activate()
        }

        RowLayout {
            visible: root.asking
            Layout.fillWidth: true
            Layout.margins: Appearance.spacing.s
            Layout.topMargin: Appearance.spacing.xs
            spacing: Appearance.spacing.s

            M3.TextField {
                id: passwordField

                Layout.fillWidth: true
                placeholderText: "Password"
                echoMode: TextInput.Password
                inputMethodHints: Qt.ImhSensitiveData
                onAccepted: root.submitPassword()
            }
            M3.Button {
                text: "Connect"
                labelSize: Appearance.font.pixelSize.smallie
                enabled: passwordField.text.length > 0
                onClicked: root.submitPassword()
            }
        }

        M3.Button {
            visible: root.connected && !root.secure
            Layout.margins: Appearance.spacing.s
            variant: "tonal"
            text: "Open network portal"
            labelSize: Appearance.font.pixelSize.smallie
            onClicked: {
                Network.openPublicWifiPortal();
                GlobalStates.sidebarRight?.close();
            }
        }
    }
}
