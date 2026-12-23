import QtQuick
import qs.services

QuickToggleModel {
    name: "Night light"
    // Lit while the screen is actually warm; the mode says why.
    toggled: Hyprsunset.temperatureActive
    statusText: Hyprsunset.mode === "auto" ? `Auto · ${toggled ? "on" : "off"} now` : toggled ? "On" : "Off"
    icon: "nightlight"
    hasMenu: true
    mainAction: () => {
        // On goes back to the schedule; a schedule that has it on right now is switched off.
        if (Hyprsunset.mode === "on")
            Hyprsunset.setMode("auto");
        else
            Hyprsunset.setMode(toggled ? "off" : "on");
    }
    Component.onCompleted: Hyprsunset.fetchState()
    tooltipText: toggled ? "Night light is warming the screen" : "Night light"
}
