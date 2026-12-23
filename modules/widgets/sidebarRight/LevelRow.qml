import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.m3 as M3
import qs.modules.common.widgets

RowLayout {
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
