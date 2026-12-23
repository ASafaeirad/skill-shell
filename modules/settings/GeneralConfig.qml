import QtQuick
import Quickshell
import Quickshell.Io
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.common.m3 as M3

ContentPage {
    id: root

    property var timeZones: [Config.options.time.worldClock.timeZone]

    Process {
        running: true
        command: ["timedatectl", "list-timezones"]
        stdout: StdioCollector {
            onStreamFinished: {
                const configured = Config.options.time.worldClock.timeZone;
                const loaded = text.trim().split("\n").filter(zone => zone.length > 0);
                if (!loaded.includes(configured))
                    loaded.unshift(configured);
                root.timeZones = loaded;
            }
        }
    }

    forceWidth: true

    ContentSection {
        icon: "battery_android_full"
        title: "Battery"

        ConfigRow {
            uniform: true
            ConfigSpinBox {
                icon: "warning"
                text: "Low warning"
                configKey: "battery.low"
                from: 0
                to: 100
                stepSize: 5
            }
            ConfigSpinBox {
                icon: "dangerous"
                text: "Critical warning"
                configKey: "battery.critical"
                from: 0
                to: 100
                stepSize: 5
            }
        }
        ConfigRow {
            uniform: false
            Layout.fillWidth: false
            ConfigSwitch {
                buttonIcon: "pause"
                text: "Automatic suspend"
                configKey: "battery.automaticSuspend"
                M3.Tooltip {
                    text: "Automatically suspends the system when battery is low"
                }
            }
            ConfigSpinBox {
                enabled: Config.options.battery.automaticSuspend
                text: "at"
                configKey: "battery.suspend"
                from: 0
                to: 100
                stepSize: 5
            }
        }
        ConfigRow {
            uniform: true
            ConfigSpinBox {
                icon: "charger"
                text: "Full warning"
                configKey: "battery.full"
                from: 0
                to: 101
                stepSize: 5
            }
        }
    }

    ContentSection {
        icon: "bolt"
        title: "Power mode"

        ConfigSwitch {
            buttonIcon: "settings_power"
            text: "Manage power profile"
            configKey: "battery.autoPowerProfile"
            M3.Tooltip {
                text: "Lets the shell set the power profile and refresh rate. Off means nothing is applied automatically and the mode below is ignored."
            }
        }

        M3.ButtonGroup {
                    variant: "segmented"
            enabled: Config.options.battery.autoPowerProfile
            configKey: "battery.powerMode"
            options: [
                {
                    "displayName": "Auto",
                    "icon": "autorenew",
                    "value": "auto"
                },
                {
                    "displayName": "Performance",
                    "icon": "local_fire_department",
                    "value": "performance"
                },
                {
                    "displayName": "Balanced",
                    "icon": "balance",
                    "value": "balanced"
                },
                {
                    "displayName": "Power Saver",
                    "icon": "energy_savings_leaf",
                    "value": "powersaver"
                }
            ]
        }
    }

    ContentSection {
        icon: "notification_sound"
        title: "Sounds"
        ConfigRow {
            uniform: true
            ConfigSwitch {
                buttonIcon: "battery_android_full"
                text: "Battery"
                configKey: "sounds.battery"
            }
            ConfigSwitch {
                buttonIcon: "av_timer"
                text: "Pomodoro"
                configKey: "sounds.pomodoro"
            }
        }
    }

    ContentSection {
        icon: "nest_clock_farsight_analog"
        title: "Time"

        ConfigSwitch {
            buttonIcon: "pace"
            text: "Second precision"
            configKey: "time.secondPrecision"
            M3.Tooltip {
                text: "Enable if you want clocks to show seconds accurately"
            }
        }

        ContentSubsection {
            title: "Format"
            tooltip: ""

            M3.ButtonGroup {
                    variant: "segmented"
                currentValue: Config.options.time.format
                onSelected: newValue => {
                    if (newValue === "hh:mm") {
                        Quickshell.execDetached(["bash", "-c", `sed -i 's/\\TIME12\\b/TIME/' '${FileUtils.trimFileProtocol(Directories.config)}/hypr/hyprlock.conf'`]);
                    } else {
                        Quickshell.execDetached(["bash", "-c", `sed -i 's/\\TIME\\b/TIME12/' '${FileUtils.trimFileProtocol(Directories.config)}/hypr/hyprlock.conf'`]);
                    }

                    Config.options.time.format = newValue;
                }
                options: [
                    {
                        displayName: "24h",
                        value: "hh:mm"
                    },
                    {
                        displayName: "12h am/pm",
                        value: "h:mm ap"
                    },
                    {
                        displayName: "12h AM/PM",
                        value: "h:mm AP"
                    },
                ]
            }
        }

        ContentSubsection {
            title: "World clock"
            tooltip: "Choose the time zone shown beside your local clock."

            M3.FilterableExposedDropdownMenu {
                buttonIcon: "globe"
                sourceModel: root.timeZones
                selectedValue: Config.options.time.worldClock.timeZone
                filterPlaceholderText: "Filter time zones"
                onValueActivated: value => {
                    Config.options.time.worldClock.timeZone = value;
                }
            }
        }
    }
}
