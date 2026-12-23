import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.m3 as M3
import qs.modules.common.widgets
import qs.services

ControlPage {
    id: root

    title: "Night light"
    hasSwitch: false // the mode is the switch

    PageSectionTitle {
        text: "Mode"
    }
    M3.ButtonGroup {
        Layout.leftMargin: Appearance.spacing.xs
        Layout.rightMargin: Appearance.spacing.xs
        Layout.fillWidth: true
        variant: "segmented"
        segmentStyle: "filled"
        equalWidth: true
        options: [
            { "displayName": "Off", "value": "off" },
            { "displayName": "Automatic", "value": "auto" },
            { "displayName": "On", "value": "on" }
        ]
        currentValue: Hyprsunset.mode
        onSelected: value => Hyprsunset.setMode(value)
    }
    Note {
        text: Hyprsunset.mode === "auto" ? `Turns on and off by schedule. ${Hyprsunset.temperatureActive ? "On" : "Off"} now.`
            : Hyprsunset.mode === "on" ? "Night light stays on." : "Night light stays off."
    }

    PageSectionTitle {
        text: "Warmth"
    }
    SettingSlider {
        label: "Intensity"
        from: 6500
        to: 1200
        value: Config.options.light.night.colorTemperature
        valueText: `${Math.round((value - from) / (to - from) * 100)}%`
        tooltipText: `${Math.round(value)}K`
        onMoved: value => Config.options.light.night.colorTemperature = value
    }
    Note {
        text: "Higher is warmer."
    }

    PageSectionTitle {
        text: "Screen"
    }
    SettingSlider {
        label: "Gamma"
        from: Hyprsunset.gammaLowerLimit
        to: 100
        value: Hyprsunset.gamma
        valueText: `${Math.round(value)}%`
        onMoved: value => Hyprsunset.setGamma(value)
    }
    Note {
        text: "Gamma dims the picture without changing the backlight."
    }

    Item {
        Layout.fillHeight: true
    }

    component Note: StyledText {
        Layout.fillWidth: true
        Layout.leftMargin: Appearance.spacing.m
        Layout.rightMargin: Appearance.spacing.m
        Layout.bottomMargin: Appearance.spacing.s
        wrapMode: Text.Wrap
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colOnLayer1
    }

    component SettingSlider: RowLayout {
        id: setting

        property string label
        property real from: 0
        property real to: 1
        property real value
        property string valueText
        property string tooltipText: valueText

        signal moved(real value)

        Layout.fillWidth: true
        Layout.preferredHeight: Appearance.sizes.controlPanelRowHeight
        Layout.leftMargin: Appearance.spacing.m
        Layout.rightMargin: Appearance.spacing.xs
        spacing: Appearance.spacing.s

        StyledText {
            Layout.preferredWidth: Appearance.sizes.controlPanelLabelWidth
            text: setting.label
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colOnSurface
        }
        M3.Slider {
            Layout.fillWidth: true
            configuration: M3.Slider.Configuration.S
            stopIndicatorValues: []
            from: setting.from
            to: setting.to
            value: setting.value
            tooltipContent: setting.tooltipText
            onMoved: setting.moved(value)
        }
        StyledText {
            Layout.preferredWidth: Appearance.sizes.m3IconButtonSize
            horizontalAlignment: Text.AlignRight
            text: setting.valueText
            font.family: Appearance.font.family.monospace
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colOnLayer1
        }
    }
}
