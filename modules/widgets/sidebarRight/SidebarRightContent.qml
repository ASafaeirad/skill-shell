pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.modules.common
import qs.modules.common.m3 as M3
import qs.modules.common.widgets
import qs.modules.widgets.sidebarRight.notifications
import qs.modules.widgets.sidebarRight.pages
import qs.modules.widgets.sidebarRight.quickToggles
import qs.modules.widgets.sidebarRight.volumeMixer
import qs.services

/**
 * The control panel: levels on top, then either the quick settings and notifications or, in
 * their place, the page of one control.
 */
Item {
    id: root

    property string settingsQmlPath: Quickshell.shellPath("settings.qml")
    // "internet" | "bluetooth" | "nightLight", or empty for the main view.
    property string page: ""
    property bool editing: false
    property bool menuOpen: false
    property bool showOutputMixer: false
    property bool showInputMixer: false
    readonly property bool pageOpen: root.page !== ""

    function reset() {
        root.page = "";
        root.editing = false;
        root.menuOpen = false;
        root.showOutputMixer = false;
        root.showInputMixer = false;
    }

    onPageChanged: root.forceActiveFocus()

    // Escape steps back one level at a time; at the main view it is left for the panel to close.
    Keys.onEscapePressed: event => {
        if (root.menuOpen)
            root.menuOpen = false;
        else if (root.pageOpen)
            root.page = "";
        else if (root.editing)
            root.editing = false;
        else
            event.accepted = false;
    }

    Connections {
        target: GlobalStates.sidebarRight
        function onOpenedChanged() {
            if (GlobalStates.sidebarRight.opened) {
                root.forceActiveFocus();
                HyprlandData.updateMonitors();
            } else {
                root.reset();
                Notifications.forgetCleared();
            }
        }
    }

    StyledRectangularShadow {
        target: background
    }
    Rectangle {
        id: background

        anchors.fill: parent
        color: Appearance.colors.colLayer0
        border.width: Appearance.sizes.m3OutlineWidth
        border.color: Appearance.colors.colLayer0Border
        radius: Appearance.rounding.screenRounding - Appearance.sizes.hyprlandGapsOut + 1

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Appearance.spacing.s
            spacing: Appearance.spacing.s

            PanelHeader {
                id: header

                Layout.fillWidth: true
                Layout.margins: Appearance.spacing.xs
                Layout.leftMargin: Appearance.spacing.m
                menuOpen: root.menuOpen
                onMenuToggled: root.menuOpen = !root.menuOpen
                onSettingsRequested: {
                    GlobalStates.sidebarRight?.close();
                    Quickshell.execDetached(["qs", "-p", root.settingsQmlPath]);
                }
                onSessionRequested: GlobalStates.session?.open()
            }

            QuickSliders {
                visible: options.enable && (options.showBrightness || options.showVolume || options.showMic)
                Layout.fillWidth: true
                onOpenMixer: isSink => {
                    if (isSink)
                        root.showOutputMixer = true;
                    else
                        root.showInputMixer = true;
                }
            }

            QuickSettings {
                visible: !root.pageOpen
                Layout.fillWidth: true
                editing: root.editing
                onPageRequested: page => root.page = page
                onEditingFinished: root.editing = false
            }

            NotificationList {
                visible: !root.pageOpen
                Layout.fillWidth: true
                Layout.fillHeight: true
            }

            Loader {
                visible: root.pageOpen
                active: root.pageOpen
                Layout.fillWidth: true
                Layout.fillHeight: true
                sourceComponent: root.page === "internet" ? internetPage
                    : root.page === "bluetooth" ? bluetoothPage
                    : root.page === "nightLight" ? nightLightPage : null
            }
        }
    }

    Component {
        id: internetPage
        InternetPage {
            onCloseRequested: root.page = ""
        }
    }
    Component {
        id: bluetoothPage
        BluetoothPage {
            onCloseRequested: root.page = ""
        }
    }
    Component {
        id: nightLightPage
        NightLightPage {
            onCloseRequested: root.page = ""
        }
    }

    // Any click outside the menu closes it.
    MouseArea {
        anchors.fill: parent
        visible: root.menuOpen
        acceptedButtons: Qt.AllButtons
        onPressed: root.menuOpen = false

        StyledRectangularShadow {
            target: menu
        }
        M3.Menu {
            id: menu

            anchors {
                top: parent.top
                right: parent.right
                topMargin: Appearance.spacing.s + Appearance.spacing.xs + header.height + Appearance.spacing.xxs
                // Under the menu's own button, the third from the end.
                rightMargin: Appearance.spacing.s + Appearance.sizes.m3IconButtonSize * 2 + Appearance.spacing.xs * 4
            }
            width: Appearance.sizes.controlPanelMenuWidth
            height: menuItems.implicitHeight + Appearance.spacing.s * 2

            ColumnLayout {
                id: menuItems

                anchors.fill: parent
                anchors.topMargin: Appearance.spacing.s
                anchors.bottomMargin: Appearance.spacing.s
                spacing: 0

                M3.MenuItem {
                    Layout.fillWidth: true
                    leadingIcon: "edit"
                    text: "Edit tiles"
                    onClicked: {
                        root.menuOpen = false;
                        root.page = "";
                        root.editing = true;
                    }
                }
                M3.MenuItem {
                    Layout.fillWidth: true
                    leadingIcon: "refresh"
                    text: "Reload shell"
                    onClicked: {
                        root.menuOpen = false;
                        Quickshell.execDetached(["hyprctl", "reload"]);
                        Quickshell.reload(true);
                    }
                }
            }
        }
    }

    MixerDialog {
        shown: root.showOutputMixer
        isSink: true
        onDismissed: root.showOutputMixer = false
    }
    MixerDialog {
        shown: root.showInputMixer
        isSink: false
        onDismissed: root.showInputMixer = false
    }

    component MixerDialog: Loader {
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
}
