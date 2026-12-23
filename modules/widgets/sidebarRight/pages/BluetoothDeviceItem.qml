import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.m3 as M3
import qs.services

Rectangle {
    id: root

    required property var device
    property bool expanded: false
    readonly property bool connected: root.device?.connected ?? false
    readonly property bool paired: root.device?.paired ?? false

    implicitHeight: content.implicitHeight
    height: implicitHeight
    clip: true
    radius: Appearance.rounding.small
    color: root.expanded ? Appearance.colors.colLayer3 : "transparent"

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
            selected: root.connected
            leadingIcon: Icons.getBluetoothDeviceMaterialSymbol(root.device?.icon || "")
            text: root.device?.name || "Unknown device"
            supportingText: {
                const status = root.connected ? "Connected" : root.paired ? "Paired" : "Not paired";
                return root.device?.batteryAvailable ? `${status} · ${Math.round(root.device.battery * 100)}%` : status;
            }
            trailingIcon: root.expanded ? "expand_less" : "expand_more"
            onClicked: root.expanded = !root.expanded
        }

        RowLayout {
            visible: root.expanded
            Layout.fillWidth: true
            Layout.margins: Appearance.spacing.s
            spacing: Appearance.spacing.s

            Item {
                Layout.fillWidth: true
            }
            M3.Button {
                variant: "text"
                text: root.paired ? "Forget" : "Always connect"
                labelSize: Appearance.font.pixelSize.smallie
                onClicked: root.paired ? root.device.forget() : root.device.pair()
            }
            M3.Button {
                text: root.connected ? "Disconnect" : "Connect"
                labelSize: Appearance.font.pixelSize.smallie
                onClicked: root.connected ? root.device.disconnect() : root.device.connect()
            }
        }
    }
}
