pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.widgets.bar
import qs.services
import Quickshell
import QtQuick
import QtQuick.Layouts

MouseArea {
    id: root
    readonly property var temperature: Weather.data.temp ?? Weather.data.tempValue
    readonly property bool hasTemperature: Number.isFinite(temperature)
    property bool hovered: false
    implicitWidth: rowLayout.implicitWidth + Appearance.font.pixelSize.smaller * 2
    implicitHeight: Appearance.sizes.barHeight

    acceptedButtons: Qt.LeftButton | Qt.RightButton
    hoverEnabled: !Config.options.bar.tooltips.clickToShow

    onPressed: mouse => {
        if (mouse.button === Qt.RightButton) {
            Weather.getData();
            Quickshell.execDetached(["notify-send", 
                "Weather",
                "Refreshing (manually triggered)"
                , "-a", "Shell"
            ])
            mouse.accepted = false
        }
    }

    RowLayout {
        id: rowLayout
        anchors.centerIn: parent

        MaterialSymbol {
            fill: 0
            text: root.hasTemperature ? (Icons.getWeatherIcon(Weather.data.wCode) ?? "cloud") : "cloud_off"
            iconSize: Appearance.font.pixelSize.large
            color: root.hasTemperature ? Appearance.colors.colOnLayer1 : Appearance.colors.colSubtext
            Layout.alignment: Qt.AlignVCenter
        }

        StyledText {
            visible: root.hasTemperature
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colOnLayer1
            text: WeatherUtils.formatTemperature(Weather.data)
            Layout.alignment: Qt.AlignVCenter
        }
    }

    WeatherPopup {
        id: weatherPopup
        hoverTarget: root.hasTemperature ? root : null
    }

    StyledPopup {
        hoverTarget: root.hasTemperature ? null : root

        StyledText {
            anchors.centerIn: parent
            text: "Weather unavailable. Right-click to refresh."
            font.pixelSize: Appearance.font.pixelSize.small
        }
    }
}
