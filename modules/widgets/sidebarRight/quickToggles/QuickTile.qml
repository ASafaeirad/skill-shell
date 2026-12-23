import QtQuick
import qs.modules.common
import qs.modules.common.m3 as M3
import qs.modules.common.models.quickToggles

/**
 * One quick setting. A setting with a page has two targets: the icon switches it, the rest
 * opens the page. Without one, the whole tile is the switch.
 */
M3.Button {
    id: root

    required property string type
    property bool editing: false
    readonly property QuickToggleModel toggleModel: modelLoader.item
    readonly property string page: root.pages[root.type] ?? ""

    signal pageRequested(string page)
    signal removeRequested()
    signal moveRequested(int offset)

    readonly property var pages: ({
        "network": "internet",
        "bluetooth": "bluetooth",
        "nightLight": "nightLight"
    })
    readonly property var modelMap: ({
        "bluetooth": bluetoothComp,
        "camera": cameraComp,
        "colorPicker": colorPickerComp,
        "darkMode": darkModeComp,
        "easyEffects": easyEffectsComp,
        "gameMode": gameModeComp,
        "idleInhibitor": idleInhibitorComp,
        "network": networkComp,
        "nightLight": nightLightComp,
        "screenSnip": screenSnipComp
    })

    tileLayout: true
    variant: "tonal"
    selectedVariant: "tonal"
    selected: root.toggleModel?.toggled ?? false
    enabled: root.editing || (root.toggleModel?.available ?? false)
    materialIcon: root.toggleModel?.icon ?? "close"
    text: root.toggleModel?.name ?? ""
    supportingText: !root.toggleModel?.hasStatusText ? "" : (root.toggleModel.statusText || (root.selected ? "On" : "Off"))
    trailingIcon: root.editing ? "close" : root.page !== "" ? "chevron_right" : ""
    leadingAction: root.page !== "" && !root.editing ? () => root.toggleModel?.mainAction() : null
    altAction: root.editing ? null : root.page !== "" ? () => root.pageRequested(root.page) : (root.toggleModel?.altAction ?? null)

    onClicked: {
        if (root.editing)
            root.removeRequested();
        else if (root.page !== "")
            root.pageRequested(root.page);
        else
            root.toggleModel?.mainAction();
    }

    WheelHandler {
        // One wheel notch. A touchpad sends it in many small steps.
        readonly property int notch: 120
        property real scrolled: 0

        enabled: root.editing
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            scrolled += event.angleDelta.y;
            if (Math.abs(scrolled) < notch)
                return;
            root.moveRequested(scrolled < 0 ? 1 : -1);
            scrolled = 0;
        }
    }

    M3.Tooltip {
        extraVisibleCondition: text !== "" && !root.editing
        text: root.toggleModel?.tooltipText ?? ""
    }

    Loader {
        id: modelLoader
        sourceComponent: root.modelMap[root.type] ?? null
    }

    Component { id: bluetoothComp; BluetoothToggle {} }
    Component { id: cameraComp; CameraToggle {} }
    Component { id: colorPickerComp; ColorPickerToggle {} }
    Component { id: darkModeComp; DarkModeToggle {} }
    Component { id: easyEffectsComp; EasyEffectsToggle {} }
    Component { id: gameModeComp; GameModeToggle {} }
    Component { id: idleInhibitorComp; IdleInhibitorToggle {} }
    Component { id: networkComp; NetworkToggle {} }
    Component { id: nightLightComp; NightLightToggle {} }
    Component { id: screenSnipComp; ScreenSnipToggle {} }
}
