import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.m3 as M3
import qs.modules.common.widgets
import qs.services

/**
 * The frame of a control's own page: back, title and switch on top, the content, and a way
 * back to the notifications it covers. It slides in from the side it was opened from.
 */
Rectangle {
    id: root

    property string title
    property bool hasSwitch: true
    property bool checked: false
    property bool switchEnabled: true
    default property alias contentData: content.data
    property alias spacing: content.spacing

    signal switched(bool checked)
    signal closeRequested()

    radius: Appearance.rounding.normal
    color: Appearance.colors.colLayer1

    transform: Translate {
        id: shift
    }

    ParallelAnimation {
        running: true

        NumberAnimation {
            target: shift
            property: "x"
            from: Appearance.sizes.controlPanelPageShift
            to: 0
            duration: Appearance.animation.elementMoveEnter.duration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.expressiveDefaultSpatial
        }
        NumberAnimation {
            target: root
            property: "opacity"
            from: 0.4
            to: 1
            duration: Appearance.animation.elementMoveFast.duration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Appearance.spacing.s
        spacing: Appearance.spacing.s

        RowLayout {
            Layout.fillWidth: true
            Layout.rightMargin: Appearance.spacing.xs
            spacing: Appearance.spacing.xs

            M3.IconButton {
                materialIcon: "arrow_back"
                tooltip: "Back to all controls"
                onClicked: root.closeRequested()
            }
            StyledText {
                Layout.fillWidth: true
                text: root.title
                font.pixelSize: Appearance.font.pixelSize.small
                font.variableAxes: Appearance.font.variableAxes.title
                color: Appearance.colors.colOnSurface
                elide: Text.ElideRight
            }
            M3.Switch {
                visible: root.hasSwitch
                enabled: root.switchEnabled
                scale: 1
                checked: root.checked
                onToggled: root.switched(checked)
            }
        }

        ColumnLayout {
            id: content
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Appearance.spacing.s
        }

        Rectangle {
            visible: Notifications.list.length > 0
            Layout.fillWidth: true
            implicitHeight: notificationsRow.implicitHeight
            radius: Appearance.rounding.small
            color: Appearance.colors.colLayer3

            M3.ListItem {
                id: notificationsRow
                anchors.fill: parent
                dense: true
                leadingIcon: "notifications"
                text: Notifications.list.length === 1 ? "1 notification" : `${Notifications.list.length} notifications`
                trailingIcon: "expand_less"
                onClicked: root.closeRequested()
            }
        }
    }
}
