import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.m3 as M3
import qs.modules.common.widgets

/**
 * What a control page shows when it has nothing to list: what is so, and the one thing to do.
 */
Item {
    id: root

    property string icon
    property string title
    property string description
    property string actionText
    property string actionVariant: "filled"

    signal triggered()

    Layout.fillWidth: true
    Layout.fillHeight: true

    ColumnLayout {
        anchors.centerIn: parent
        spacing: Appearance.spacing.s

        MaterialSymbol {
            Layout.alignment: Qt.AlignHCenter
            text: root.icon
            iconSize: Appearance.font.pixelSize.timer
            color: Appearance.colors.colOnLayer1
        }
        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: root.title
            color: Appearance.colors.colOnSurface
        }
        StyledText {
            visible: text !== ""
            Layout.alignment: Qt.AlignHCenter
            Layout.maximumWidth: Appearance.sizes.controlPanelEmptyTextWidth
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: root.description
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colOnLayer1
        }
        M3.Button {
            visible: root.actionText !== ""
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: Appearance.spacing.s
            variant: root.actionVariant
            text: root.actionText
            labelSize: Appearance.font.pixelSize.smallie
            onClicked: root.triggered()
        }
    }
}
