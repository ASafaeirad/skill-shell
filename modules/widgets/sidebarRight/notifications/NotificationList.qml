pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.m3 as M3
import qs.modules.common.widgets
import qs.services

/**
 * Every notification, one card per app, newest first and split by day.
 */
Rectangle {
    id: root

    readonly property bool empty: Notifications.list.length === 0
    readonly property list<string> apps: Notifications.appNameList
    readonly property date now: DateTime.clock.date
    // One card is open at a time.
    property string expandedApp: ""
    property bool hasExpanded: false

    radius: Appearance.rounding.normal
    color: Appearance.colors.colLayer1

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Appearance.spacing.s
        spacing: Appearance.spacing.xs

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Appearance.spacing.xs
            spacing: Appearance.spacing.xs

            StyledText {
                Layout.fillWidth: true
                text: Notifications.silent ? "Notifications silenced" : "Notifications"
                font.pixelSize: Appearance.font.pixelSize.small
                font.variableAxes: Appearance.font.variableAxes.title
                color: Appearance.colors.colOnSurface
                elide: Text.ElideRight
            }
            M3.IconButton {
                materialIcon: Notifications.silent ? "notifications_off" : "notifications"
                toggleable: true
                selected: Notifications.silent
                selectedVariant: "filled"
                tooltip: Notifications.silent ? "Show notifications" : "Silence notifications"
                onClicked: Notifications.silent = !Notifications.silent
            }
            M3.Button {
                visible: !root.empty
                variant: "text"
                text: "Clear all"
                labelSize: Appearance.font.pixelSize.smallie
                leftPadding: Appearance.spacing.m
                rightPadding: Appearance.spacing.m
                onClicked: Notifications.discardAllNotifications()
            }
        }

        StyledListView {
            visible: !root.empty
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: Appearance.spacing.xxs
            popin: false
            // A card changes height when it gains or loses its day label, and these would
            // still animate it to the position computed before that.
            addDisplaced: null
            removeDisplaced: null

            model: ScriptModel {
                values: root.apps
            }
            delegate: NotificationCard {
                required property string modelData
                required property int index
                readonly property string previousDay: index > 0 ? NotificationUtils.dayLabel(Notifications.groupsByAppName[root.apps[index - 1]]?.time ?? 0, root.now) : ""

                width: ListView.view.width
                group: Notifications.groupsByAppName[modelData] ?? null
                now: root.now
                showDay: day !== previousDay
                firstInList: index === 0
                expanded: root.hasExpanded && root.expandedApp === modelData
                onExpandToggled: {
                    root.hasExpanded = !expanded;
                    root.expandedApp = modelData;
                }
            }
        }

        Item {
            visible: root.empty
            Layout.fillWidth: true
            Layout.fillHeight: true

            ColumnLayout {
                anchors.centerIn: parent
                spacing: Appearance.spacing.s

                MaterialSymbol {
                    Layout.alignment: Qt.AlignHCenter
                    text: "notifications"
                    iconSize: Appearance.font.pixelSize.timer
                    color: Appearance.colors.colOnLayer1
                }
                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: "No notifications"
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colOnLayer1
                }
                M3.Button {
                    visible: Notifications.clearedNotifications.length > 0
                    Layout.alignment: Qt.AlignHCenter
                    variant: "tonal"
                    text: "Undo clear"
                    labelSize: Appearance.font.pixelSize.smallie
                    onClicked: Notifications.undoDiscardAll()
                }
            }
        }
    }
}
