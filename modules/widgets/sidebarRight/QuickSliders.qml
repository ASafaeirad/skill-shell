import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.services

/**
 * Brightness, volume and microphone levels. The icon beside an audio level mutes it, and
 * opens the mixer on right click.
 */
Rectangle {
    id: root

    readonly property var options: Config.options.sidebar.quickSliders
    readonly property var brightnessMonitor: Brightness.getMonitorForScreen(root.QsWindow.window?.screen)
    // Below this point the brightness slider dims with gamma, the backlight being at its lowest.
    readonly property real gammaRange: 0.3

    signal openMixer(bool isSink)

    implicitHeight: rows.implicitHeight + Appearance.spacing.s * 2
    radius: Appearance.rounding.normal
    color: Appearance.colors.colLayer1

    ColumnLayout {
        id: rows

        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: Appearance.spacing.s
            rightMargin: Appearance.spacing.m
        }
        spacing: Appearance.spacing.xs

        LevelRow {
            readonly property real backlight: root.brightnessMonitor?.brightness ?? 0
            readonly property bool gammaDimmed: Hyprsunset.gamma < 100

            visible: root.options.showBrightness
            enabled: !!root.brightnessMonitor
            icon: value < root.gammaRange ? "wb_twilight" : "light_mode"
            dividerValues: [root.gammaRange]
            value: gammaDimmed ? (Hyprsunset.gamma - Hyprsunset.gammaLowerLimit) / (100 - Hyprsunset.gammaLowerLimit) * root.gammaRange
                : root.gammaRange + backlight * (1 - root.gammaRange)
            tooltipText: gammaDimmed ? `Gamma ${Hyprsunset.gamma}%` : `Backlight ${Math.round(backlight * 100)}%`
            onMoved: value => {
                if (value >= root.gammaRange) {
                    root.brightnessMonitor.setBrightness((value - root.gammaRange) / (1 - root.gammaRange));
                    if (gammaDimmed)
                        Hyprsunset.setGamma(100);
                } else {
                    if (backlight !== 0)
                        root.brightnessMonitor.setBrightness(0);
                    Hyprsunset.setGamma(value / root.gammaRange * (100 - Hyprsunset.gammaLowerLimit) + Hyprsunset.gammaLowerLimit);
                }
            }
        }

        AudioRow {
            visible: root.options.showVolume
            label: "volume"
            icon: muted ? "volume_off" : "volume_up"
            audio: Audio.sink?.audio ?? null
            onOpenMixer: root.openMixer(true)
        }

        AudioRow {
            visible: root.options.showMic
            label: "microphone"
            icon: muted ? "mic_off" : "mic"
            audio: Audio.source?.audio ?? null
            onOpenMixer: root.openMixer(false)
        }
    }
}
