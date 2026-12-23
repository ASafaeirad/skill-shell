import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.modules.common.m3 as M3
import qs.modules.common.widgets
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

    component AudioRow: LevelRow {
        id: audioRow

        required property var audio

        enabled: !!audio
        canMute: true
        muted: audio?.muted ?? false
        value: audio?.volume ?? 0
        onMuteToggled: audio.muted = !audio.muted
        onMoved: value => {
            audio.volume = value;
            // Reaching for the level means wanting to hear it.
            if (audio.muted)
                audio.muted = false;
        }
    }

    component LevelRow: RowLayout {
        id: row

        property string icon
        property string label
        property real value
        property bool canMute: false
        property bool muted: false
        property list<real> dividerValues: []
        property string tooltipText: `${Math.round(value * 100)}%`

        signal moved(real value)
        signal muteToggled()
        signal openMixer()

        Layout.fillWidth: true
        Layout.preferredHeight: Appearance.sizes.controlPanelRowHeight
        spacing: Appearance.spacing.s

        M3.IconButton {
            visible: row.canMute
            materialIcon: row.icon
            toggleable: true
            selected: row.muted
            selectedVariant: "tonal"
            tooltip: `${row.muted ? "Unmute" : "Mute"} ${row.label}\nRight-click for apps and devices`
            onClicked: row.muteToggled()
            altAction: () => row.openMixer()
        }
        MaterialSymbol {
            visible: !row.canMute
            Layout.preferredWidth: Appearance.sizes.m3IconButtonSize
            horizontalAlignment: Text.AlignHCenter
            text: row.icon
            iconSize: Appearance.font.pixelSize.larger
            color: Appearance.colors.colOnSurfaceVariant
        }
        M3.Slider {
            Layout.fillWidth: true
            configuration: M3.Slider.Configuration.M
            stopIndicatorValues: []
            dividerValues: row.dividerValues
            muted: row.muted
            value: row.value
            tooltipContent: row.tooltipText
            onMoved: row.moved(value)
        }
        StyledText {
            Layout.preferredWidth: Appearance.sizes.controlPanelValueWidth
            horizontalAlignment: Text.AlignRight
            text: row.muted ? "Muted" : `${Math.round(row.value * 100)}%`
            font.family: Appearance.font.family.monospace
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colOnLayer1
        }
    }
}
