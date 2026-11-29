import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.m3 as M3
import qs.services

ContentPage {
    id: root

    function rulesFromCards() {
        let rules = [];
        for (let i = 0; i < monitorRepeater.count; i++) {
            const card = monitorRepeater.itemAt(i);
            if (!card)
                continue;

            rules.push(card.rule());
        }
        return rules;
    }

    function saveAll() {
        const rules = rulesFromCards();
        Monitors.applyRules(rules);
        Monitors.persist(rules);
    }

    forceWidth: true

    ContentSection {
        icon: "monitor"
        title: "Displays"

        NoticeBox {
            Layout.fillWidth: true
            materialIcon: "bolt"
            text: `Save all changes applies every display card and saves the layout for the monitors connected now (${Monitors.profileLabel}). Hyprland switches to the saved layout whenever this monitor setup is connected again.`
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            M3.Button {
                variant: "tonal"
                materialIcon: "refresh"
                text: "Refresh"
                onClicked: Monitors.refresh()
            }

            Item {
                Layout.fillWidth: true
            }

        }

    }

    Repeater {
        id: monitorRepeater

        model: Monitors.list

        delegate: Rectangle {
            id: card

            required property var modelData
            // ---- Local editable state, seeded from the live monitor ----
            property bool selEnabled: !modelData.disabled
            property string selRes: card.snapResolution(`${modelData.width}x${modelData.height}`)
            property string selRefresh: card.snapRefresh(card.selRes, Number(modelData.refreshRate))
            property var selScale: modelData.scale
            property int selTransform: modelData.transform ?? 0
            property string selMirror: (modelData.mirrorOf && modelData.mirrorOf !== "none") ? modelData.mirrorOf : "none"
            property bool selVrr: modelData.vrr ?? false
            property int posX: modelData.x ?? 0
            property int posY: modelData.y ?? 0
            // ---- Derived option lists from availableModes ("2560x1600@240.00Hz") ----
            readonly property var modeList: modelData.availableModes ?? []
            readonly property var resolutions: {
                const seen = card.modeResolutions();
                return seen.length > 0 ? seen : [card.selRes];
            }
            readonly property var refreshes: refreshesFor(card.selRes)
            readonly property var scaleOptions: [{
                "label": "Auto",
                "value": "auto"
            }, {
                "label": "100%",
                "value": 1
            }, {
                "label": "125%",
                "value": 1.25
            }, {
                "label": "150%",
                "value": 1.5
            }, {
                "label": "175%",
                "value": 1.75
            }, {
                "label": "200%",
                "value": 2
            }, {
                "label": "250%",
                "value": 2.5
            }, {
                "label": "300%",
                "value": 3
            }]
            readonly property var transformOptions: [{
                "label": "Normal",
                "value": 0
            }, {
                "label": "90°",
                "value": 1
            }, {
                "label": "180°",
                "value": 2
            }, {
                "label": "270°",
                "value": 3
            }, {
                "label": "Flipped",
                "value": 4
            }, {
                "label": "Flipped 90°",
                "value": 5
            }, {
                "label": "Flipped 180°",
                "value": 6
            }, {
                "label": "Flipped 270°",
                "value": 7
            }]
            readonly property var mirrorOptions: {
                let opts = [{
                    "label": "None",
                    "value": "none"
                }];
                for (const m of Monitors.list) {
                    if (m.name !== card.modelData.name)
                        opts.push({
                        "label": m.name,
                        "value": m.name
                    });

                }
                return opts;
            }

            // Resolutions advertised in availableModes. Pure on purpose: seeding
            // selRes must not read selRes back through the `resolutions` fallback.
            function modeResolutions() {
                let seen = [];
                for (const m of card.modeList) {
                    const res = m.split("@")[0];
                    if (!seen.includes(res))
                        seen.push(res);

                }
                return seen;
            }

            // Refresh rates advertised for `res`. Pure for the same reason.
            function modeRefreshes(res) {
                let out = [];
                for (const m of card.modeList) {
                    const parts = m.split("@");
                    if (parts[0] !== res)
                        continue;

                    out.push(parts[1].replace("Hz", ""));
                }
                return out;
            }

            function refreshesFor(res) {
                const out = card.modeRefreshes(res);
                return out.length > 0 ? out : [card.selRefresh];
            }

            function snapResolution(res) {
                const options = card.modeResolutions();
                if (options.length === 0 || options.includes(res))
                    return res;

                return options[0];
            }

            // Hyprland reports the *live* refresh rate as a float (59.939) while
            // availableModes carries its own rounded strings ("60.00", "59.94").
            // Rounding the float can name a mode that is not on the list at all,
            // which Hyprland then fails to modeset -- and because currentIndex
            // uses Math.max(0, indexOf(...)), the dropdown would quietly display
            // a different rate than the one Save writes. Snap onto a real option
            // instead. Near-ties prefer the higher rate, so a synthesized
            // pulldown mode (59.94) never wins over its native sibling (60.00).
            function snapRefresh(res, rate) {
                const options = card.modeRefreshes(res);
                if (options.length === 0)
                    return Number(rate).toFixed(2);

                const tolerance = 0.2;
                let best = options[0];
                for (const option of options) {
                    const delta = Math.abs(Number(option) - rate);
                    const bestDelta = Math.abs(Number(best) - rate);
                    const tied = Math.abs(delta - bestDelta) <= tolerance;
                    if (delta < bestDelta - tolerance || (tied && Number(option) > Number(best)))
                        best = option;

                }
                return best;
            }

            function rule() {
                return Monitors.buildRule(Monitors.outputSelector(card.modelData), {
                    "disabled": !card.selEnabled,
                    "mode": `${card.selRes}@${card.selRefresh}`,
                    "position": `${card.posX}x${card.posY}`,
                    "scale": card.selScale,
                    "transform": card.selTransform,
                    "mirror": card.selMirror,
                    "vrr": card.selVrr
                });
            }

            Layout.fillWidth: true
            radius: Appearance.rounding.normal
            color: Appearance.colors.colLayer1
            implicitHeight: cardColumn.implicitHeight + 24

            ColumnLayout {
                id: cardColumn

                anchors.fill: parent
                anchors.margins: 12
                spacing: 8

                // Header: name + description + enable switch
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    MaterialSymbol {
                        text: card.selEnabled ? "desktop_windows" : "desktop_access_disabled"
                        iconSize: Appearance.font.pixelSize.huge
                        color: Appearance.colors.colOnLayer1
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        StyledText {
                            text: card.modelData.name
                            font.pixelSize: Appearance.font.pixelSize.larger
                            font.weight: Font.Medium
                            color: Appearance.colors.colOnLayer1
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: card.modelData.description ?? ""
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                            elide: Text.ElideRight
                        }

                    }

                    StyledText {
                        visible: card.selEnabled
                        text: `${card.modelData.width}×${card.modelData.height} @ ${Number(card.modelData.refreshRate).toFixed(2)}Hz`
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                    }

                    M3.Switch {
                        checked: card.selEnabled
                        onToggled: card.selEnabled = checked
                    }

                }

                // Controls, disabled when the monitor is turned off
                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 16
                    rowSpacing: 6
                    enabled: card.selEnabled
                    opacity: enabled ? 1 : 0.4

                    ContentSubsection {
                        title: "Resolution"
                        Layout.fillWidth: true

                        M3.ExposedDropdownMenu {
                            buttonIcon: "aspect_ratio"
                            model: card.resolutions
                            currentIndex: Math.max(0, card.resolutions.indexOf(card.selRes))
                            onActivated: (index) => {
                                card.selRes = card.resolutions[index];
                                // Reset refresh to the first mode Hyprland advertises for the
                                // new resolution, which is its preferred one.
                                card.selRefresh = card.refreshesFor(card.selRes)[0];
                            }
                        }

                    }

                    ContentSubsection {
                        title: "Refresh rate"
                        Layout.fillWidth: true

                        M3.ExposedDropdownMenu {
                            buttonIcon: "speed"
                            model: card.refreshes
                            currentIndex: Math.max(0, card.refreshes.indexOf(card.selRefresh))
                            onActivated: (index) => {
                                return card.selRefresh = card.refreshes[index];
                            }
                        }

                    }

                    ContentSubsection {
                        title: "Scale"
                        Layout.fillWidth: true

                        M3.ExposedDropdownMenu {
                            buttonIcon: "zoom_in"
                            textRole: "label"
                            model: card.scaleOptions
                            currentIndex: {
                                const i = card.scaleOptions.findIndex((o) => {
                                    return o.value === card.selScale;
                                });
                                return i !== -1 ? i : 1;
                            }
                            onActivated: (index) => {
                                return card.selScale = card.scaleOptions[index].value;
                            }
                        }

                    }

                    ContentSubsection {
                        title: "Orientation"
                        Layout.fillWidth: true

                        M3.ExposedDropdownMenu {
                            buttonIcon: "screen_rotation"
                            textRole: "label"
                            model: card.transformOptions
                            currentIndex: Math.max(0, card.transformOptions.findIndex((o) => {
                                return o.value === card.selTransform;
                            }))
                            onActivated: (index) => {
                                return card.selTransform = card.transformOptions[index].value;
                            }
                        }

                    }

                    ContentSubsection {
                        title: "Mirror"
                        Layout.fillWidth: true

                        M3.ExposedDropdownMenu {
                            buttonIcon: "content_copy"
                            textRole: "label"
                            model: card.mirrorOptions
                            currentIndex: Math.max(0, card.mirrorOptions.findIndex((o) => {
                                return o.value === card.selMirror;
                            }))
                            onActivated: (index) => {
                                return card.selMirror = card.mirrorOptions[index].value;
                            }
                        }

                    }

                    ContentSubsection {
                        title: "Position (x, y)"
                        Layout.fillWidth: true

                        RowLayout {
                            spacing: 8

                            StyledSpinBox {
                                Layout.fillWidth: true
                                from: -32768
                                to: 32768
                                stepSize: 10
                                value: card.posX
                                onValueChanged: card.posX = value
                            }

                            StyledSpinBox {
                                Layout.fillWidth: true
                                from: -32768
                                to: 32768
                                stepSize: 10
                                value: card.posY
                                onValueChanged: card.posY = value
                            }

                        }

                    }

                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    ConfigSwitch {
                        buttonIcon: "sync"
                        text: "Adaptive sync (VRR)"
                        checked: card.selVrr
                        enabled: card.selEnabled
                        onCheckedChanged: card.selVrr = checked
                    }

                }

            }

        }

    }

    PagePlaceholder {
        visible: Monitors.list.length === 0
        Layout.fillWidth: true
        icon: "monitor"
        title: "No monitors detected"
        description: "Is Hyprland running?"
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Item {
            Layout.fillWidth: true
        }

        M3.Button {
            variant: "filled"
            materialIcon: "save"
            text: "Save all changes"
            onClicked: root.saveAll()
        }
    }

}
