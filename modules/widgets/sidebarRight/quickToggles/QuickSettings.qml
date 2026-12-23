pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.UPower as UPower
import qs.modules.common
import qs.modules.common.m3 as M3
import qs.modules.common.widgets
import qs.services

/**
 * The quick setting tiles, two to a row, and the power profile under them. While editing, a
 * click removes a tile, the wheel moves it, and the tiles not in use are offered below.
 */
Rectangle {
    id: root

    property bool editing: false
    readonly property list<string> availableTypes: ["network", "bluetooth", "nightLight", "idleInhibitor", "camera", "gameMode", "darkMode", "easyEffects", "screenSnip", "colorPicker"]
    readonly property var tileNames: ({
        "network": "Internet",
        "bluetooth": "Bluetooth",
        "nightLight": "Night light",
        "idleInhibitor": "Keep awake",
        "camera": "Camera",
        "gameMode": "Game mode",
        "darkMode": "Dark mode",
        "easyEffects": "EasyEffects",
        "screenSnip": "Screen snip",
        "colorPicker": "Color picker"
    })
    readonly property list<string> tiles: Array.from(Config.options.sidebar.quickToggles.tiles).filter(type => root.availableTypes.includes(type))
    readonly property list<string> unusedTiles: root.availableTypes.filter(type => !root.tiles.includes(type))

    signal pageRequested(string page)
    signal editingFinished()

    function setTiles(tiles) {
        Config.options.sidebar.quickToggles.tiles = tiles;
    }

    function moveTile(type, offset) {
        const tiles = Array.from(root.tiles);
        const from = tiles.indexOf(type);
        const to = from + offset;
        if (to < 0 || to >= tiles.length)
            return;
        tiles.splice(from, 1);
        tiles.splice(to, 0, type);
        root.setTiles(tiles);
    }

    implicitHeight: content.implicitHeight + Appearance.spacing.s * 2
    radius: Appearance.rounding.normal
    color: Appearance.colors.colLayer1

    ColumnLayout {
        id: content

        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: Appearance.spacing.s
        }
        spacing: Appearance.spacing.s

        RowLayout {
            visible: root.editing
            Layout.fillWidth: true
            Layout.leftMargin: Appearance.spacing.xs

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                SectionTitle {
                    text: "Edit tiles"
                }
                Caption {
                    text: "Click to remove, scroll to move"
                }
            }
            M3.Button {
                variant: "text"
                text: "Done"
                onClicked: root.editingFinished()
            }
        }

        GridLayout {
            Layout.fillWidth: true
            visible: root.tiles.length > 0
            columns: 2
            uniformCellWidths: true
            rowSpacing: Appearance.spacing.s
            columnSpacing: Appearance.spacing.s

            Repeater {
                model: ScriptModel {
                    values: root.tiles
                }
                delegate: QuickTile {
                    required property string modelData

                    Layout.fillWidth: true
                    type: modelData
                    editing: root.editing
                    onPageRequested: page => root.pageRequested(page)
                    onRemoveRequested: root.setTiles(root.tiles.filter(tile => tile !== type))
                    onMoveRequested: offset => root.moveTile(type, offset)
                }
            }
        }

        Flow {
            Layout.fillWidth: true
            visible: root.editing && root.unusedTiles.length > 0
            spacing: Appearance.spacing.s

            Repeater {
                model: root.editing ? root.unusedTiles : []
                delegate: M3.Chip {
                    required property string modelData

                    variant: "assist"
                    materialIcon: "add"
                    text: root.tileNames[modelData]
                    onClicked: root.setTiles([...root.tiles, modelData])
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Appearance.spacing.xxs
            Layout.leftMargin: Appearance.spacing.xs
            Layout.rightMargin: Appearance.spacing.xs

            SectionTitle {
                text: "Power profile"
            }
            Caption {
                horizontalAlignment: Text.AlignRight
                text: {
                    if (!powerModes.enabled)
                        return "Not managed by the shell";
                    const now = powerModes.refreshRate > 0 ? `${powerModes.profile} · ${powerModes.refreshRate} Hz` : powerModes.profile;
                    return powerModes.currentValue === "auto" ? `Now ${now}` : now;
                }
            }
        }

        M3.ButtonGroup {
            id: powerModes

            readonly property string profile: UPower.PowerProfiles.profile === UPower.PowerProfile.PowerSaver ? "power-saver"
                : UPower.PowerProfiles.profile === UPower.PowerProfile.Performance ? "performance" : "balanced"
            readonly property int refreshRate: Math.round(HyprlandData.monitors.find(monitor => monitor.name === root.QsWindow.window?.screen?.name)?.refreshRate ?? 0)

            Layout.fillWidth: true
            variant: "segmented"
            segmentStyle: "filled"
            equalWidth: true
            enabled: Config.options.battery.autoPowerProfile
            configKey: "battery.powerMode"
            options: [
                { "displayName": "Auto", "value": "auto" },
                { "displayName": "Saver", "value": "powersaver" },
                { "displayName": "Balanced", "value": "balanced" },
                { "displayName": "Performance", "value": "performance" }
            ]
            onProfileChanged: refreshSettled.restart()
            onCurrentValueChanged: refreshSettled.restart()

            // Hyprland sends no event for a new refresh rate, and `power` takes a moment to set it.
            Timer {
                id: refreshSettled
                interval: 2500
                onTriggered: HyprlandData.updateMonitors()
            }
        }
    }

    component SectionTitle: StyledText {
        font.pixelSize: Appearance.font.pixelSize.smallie
        font.variableAxes: Appearance.font.variableAxes.title
        color: Appearance.colors.colOnSurface
    }

    component Caption: StyledText {
        Layout.fillWidth: true
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colOnLayer1
        elide: Text.ElideRight
    }
}
