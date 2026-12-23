import QtQuick
import Quickshell.Io
import qs.modules.common
import qs.modules.common.models.hyprland
import qs.services

QuickToggleModel {
    id: root

    name: "Game mode"
    toggled: !confOpt.value
    icon: "stadia_controller"
    mainAction: () => {
        if (devicesProc.running)
            return;
        devicesProc.running = true;
    }

    function applyGameMode(touchpadKeys) {
        root.toggled = !root.toggled;
        if (root.toggled) {
            // Turning off eye candy is not what makes a game run well. Writing these overrides
            // makes Hyprland reload, and the reload re-applies quickshell/monitors.lua, which
            // declares the panel at 240Hz -- discarding the 60Hz `power` set at runtime for
            // battery. Asking for a 2560x1600 frame every 4.17ms while the machine is still in
            // power-saver is what made game mode feel *slower* than leaving it off, so pin the
            // performance profile for as long as game mode is on.
            //
            // Set the option rather than invoking `power` directly: services/PowerProfile.qml
            // owns when the CLI runs, and a direct call would be reverted the next time it
            // reconciled. No effect while battery.autoPowerProfile is off, by design -- that
            // switch means the shell never touches the power profile at all.
            Persistent.states.gameMode.previousPowerMode = Config.options.battery.powerMode;
            Config.options.battery.powerMode = "performance";
            const entries = {
                "animations:enabled": 0,
                "decoration:shadow:enabled": 0,
                "decoration:blur:enabled": 0,
                "general:gaps_in": 0,
                "general:gaps_out": 0,
                "general:border_size": 1,
                "decoration:rounding": 0,
                "general:allow_tearing": 1
            };
            for (const key of touchpadKeys)
                entries[key] = "false";
            HyprlandConfig.setMany(entries);
        } else {
            // Restore whatever was selected before, defaulting to "auto" when there is nothing
            // recorded (game mode switched on by an older build, or state file lost).
            Config.options.battery.powerMode = Persistent.states.gameMode.previousPowerMode || "auto";
            Persistent.states.gameMode.previousPowerMode = "";
            HyprlandConfig.resetMany(["animations:enabled", "decoration:shadow:enabled", "decoration:blur:enabled", "general:gaps_in", "general:gaps_out", "general:border_size", "decoration:rounding", "general:allow_tearing"].concat(touchpadKeys));
        }
    }
    tooltipText: "Game mode"

    HyprlandConfigOption {
        id: confOpt

        key: "animations:enabled"
    }

    Process {
        id: devicesProc
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    // Hyprland lists touchpads under mice without a device type.
                    const mice = JSON.parse(text).mice ?? [];
                    const keys = mice.filter(device => /touchpad/i.test(device.name))
                        .map(device => `device:${device.name}:enabled`);
                    root.applyGameMode(keys);
                } catch (error) {
                    console.warn("[GameModeToggle] Failed to read input devices:", error);
                }
            }
        }
    }

}
