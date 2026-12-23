pragma Singleton

import Quickshell

/**
 * How each user-selected power mode is handed to the `power` CLI. The settings app is a second
 * process with no PowerProfile service of its own, so both take the command from here.
 */
Singleton {
    function command(mode: string): list<string> {
        // `power mode` has no balanced mode: let auto set the refresh rate for the current
        // source, then pin the profile.
        if (mode === "balanced")
            return ["bash", "-c", "power mode auto; power profile balanced"];
        return ["power", "mode", mode];
    }
}
