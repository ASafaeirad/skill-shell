import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.m3 as M3
import qs.modules.common.widgets
import qs.services

/**
 * The control panel's title row: today, the power source, and the panel's own actions.
 */
RowLayout {
    id: root

    property bool menuOpen: false

    signal menuToggled()
    signal settingsRequested()
    signal sessionRequested()

    spacing: Appearance.spacing.xs

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 0

        StyledText {
            Layout.fillWidth: true
            text: Qt.locale().toString(DateTime.clock.date, "dddd, d MMMM")
            font.pixelSize: Appearance.font.pixelSize.small
            font.variableAxes: Appearance.font.variableAxes.title
            color: Appearance.colors.colOnLayer0
            elide: Text.ElideRight
        }
        StyledText {
            Layout.fillWidth: true
            text: Battery.sourceDescription
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
            elide: Text.ElideRight
        }
    }

    M3.IconButton {
        materialIcon: "more_vert"
        toggleable: true
        selected: root.menuOpen
        selectedVariant: "tonal"
        tooltip: root.menuOpen ? "" : "More panel actions"
        onClicked: root.menuToggled()
    }
    M3.IconButton {
        materialIcon: "settings"
        tooltip: "Settings"
        onClicked: root.settingsRequested()
    }
    M3.IconButton {
        Layout.leftMargin: Appearance.spacing.xs
        variant: "tonal"
        materialIcon: "power_settings_new"
        tooltip: "Power options"
        onClicked: root.sessionRequested()
    }
}
