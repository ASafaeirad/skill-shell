pragma Singleton

import qs.services
import qs.modules.common
import Quickshell
import Quickshell.Services.UPower
import QtQuick
import Quickshell.Io

Singleton {
    id: root
    property bool available: UPower.displayDevice.isLaptopBattery
    property var chargeState: UPower.displayDevice.state
    property bool isCharging: chargeState == UPowerDeviceState.Charging
    property bool isPluggedIn: isCharging || chargeState == UPowerDeviceState.PendingCharge
    property real percentage: UPower.displayDevice?.percentage ?? 1
    readonly property bool allowAutomaticSuspend: Config.options.battery.automaticSuspend
    readonly property bool soundEnabled: Config.options.sounds.battery

    property bool isLow: available && (percentage <= Config.options.battery.low / 100)
    property bool isCritical: available && (percentage <= Config.options.battery.critical / 100)
    property bool isSuspending: available && (percentage <= Config.options.battery.suspend / 100)
    property bool isFull: available && (percentage >= Config.options.battery.full / 100)

    property bool isLowAndNotCharging: isLow && !isCharging
    property bool isCriticalAndNotCharging: isCritical && !isCharging
    property bool isSuspendingAndNotCharging: allowAutomaticSuspend && isSuspending && !isCharging
    property bool isFullAndCharging: isFull && isCharging

    property real energyRate: UPower.displayDevice.changeRate
    property real timeToEmpty: UPower.displayDevice.timeToEmpty
    property real timeToFull: UPower.displayDevice.timeToFull

    // When the power source last changed, and the line saying so.
    property double sourceSince: 0
    readonly property string sourceDescription: {
        if (!root.available)
            return `Up for ${DateTime.uptime}`;
        const source = UPower.onBattery ? "On battery" : "Plugged in";
        const minutes = Math.floor((DateTime.clock.date.getTime() - root.sourceSince) / 60000);
        if (root.sourceSince === 0 || minutes < 1)
            return source;
        const hours = Math.floor(minutes / 60);
        if (hours < 1)
            return `${source} for ${minutes} min`;
        return `${source} for ${hours} h${minutes % 60 > 0 ? ` ${minutes % 60} min` : ""}`;
    }

    Connections {
        target: UPower
        function onOnBatteryChanged() {
            // The first change is UPower reporting in, not the cable moving.
            if (root.sourceSince > 0)
                root.sourceSince = Date.now();
        }
    }

    // The change may predate the shell; UPower stamps the adapter whenever its state changes.
    Process {
        running: true
        command: ["bash", "-c", 'busctl get-property org.freedesktop.UPower "$(upower -e | grep -m1 line_power)" org.freedesktop.UPower.Device UpdateTime']
        stdout: StdioCollector {
            onStreamFinished: {
                const seconds = Number(text.trim().split(" ")[1]);
                root.sourceSince = seconds > 0 ? seconds * 1000 : Date.now();
            }
        }
    }

    property real health: (function() {
        const devList = UPower.devices.values;
        for (let i = 0; i < devList.length; ++i) {
            const dev = devList[i];
            if (dev.isLaptopBattery && dev.healthSupported) {
                const health = dev.healthPercentage;
                if (health === 0) {
                    return 0.01;
                } else if (health < 1) {
                    return health * 100;
                } else {
                    return health;
                }
            }
        }
        return 0;
    })()


    function notifyLowBattery() {
        Quickshell.execDetached([
            "notify-send",
            "Low battery",
            "Consider plugging in your device (%1%)".arg(Math.round(percentage * 100)),
            "-u", "critical",
            "-a", "Shell",
            "-h", "string:desktop-entry:illogical-impulse",
            "-h", "string:x-canonical-private-synchronous:battery-low",
        ])
        if (root.soundEnabled) Audio.playSystemSound("dialog-warning");
    }

    function notifyCriticalBattery() {
        // expire-time 0 → popup stays until dismissed; no transient → kept in notification list
        Quickshell.execDetached([
            "notify-send",
            "Critically low battery",
            "Please charge! Battery at %1%.\nAutomatic suspend triggers at %2%".arg(Math.round(percentage * 100)).arg(Config.options.battery.suspend),
            "-u", "critical",
            "-a", "Shell",
            "-t", "0",
            "-h", "string:desktop-entry:illogical-impulse",
            "-h", "string:x-canonical-private-synchronous:battery-critical",
        ]);
        if (root.soundEnabled) Audio.playSystemSound("suspend-error");
    }

    onIsLowAndNotChargingChanged: {
        if (!root.available || !isLowAndNotCharging || isCriticalAndNotCharging) return;
        notifyLowBattery();
    }

    onIsCriticalAndNotChargingChanged: {
        if (!root.available || !isCriticalAndNotCharging) return;
        notifyCriticalBattery();
    }

    Component.onCompleted: {
        // Fire once if already low/critical when the shell starts (property-changed won't)
        Qt.callLater(() => {
            if (!root.available) return;
            if (root.isCriticalAndNotCharging) notifyCriticalBattery();
            else if (root.isLowAndNotCharging) notifyLowBattery();
        });
    }

    onIsSuspendingAndNotChargingChanged: {
        if (root.available && isSuspendingAndNotCharging) {
            Quickshell.execDetached(["bash", "-c", `systemctl suspend || loginctl suspend`]);
        }
    }

    onIsFullAndChargingChanged: {
        if (!root.available || !isFullAndCharging) return;
        Quickshell.execDetached([
            "notify-send",
            "Battery full",
            "Please unplug the charger",
            "-a", "Shell",
            "--hint=int:transient:1",
        ]);

        if (root.soundEnabled) Audio.playSystemSound("complete");
    }

    onIsPluggedInChanged: {
        if (!root.available || !root.soundEnabled) return;
        if (isPluggedIn) {
            Audio.playSystemSound("power-plug")
        } else {
            Audio.playSystemSound("power-unplug")
        }
    }
}
