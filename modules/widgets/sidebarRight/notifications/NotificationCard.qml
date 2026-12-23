pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Notifications
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.m3 as M3
import qs.modules.common.widgets
import qs.services

/**
 * One app's notifications: the latest on the card, the rest behind the count. Swipe or
 * middle-click dismisses the lot, right click opens it.
 */
Item {
    id: root

    property var group
    property date now
    property bool showDay: false
    property bool firstInList: false
    property bool expanded: false
    readonly property var notifications: root.group?.notifications ?? []
    readonly property int count: root.notifications.length
    readonly property var latest: root.notifications[root.count - 1] ?? null
    readonly property var earlier: root.notifications.slice(0, -1).reverse()
    readonly property int earlierLimit: 20
    readonly property string day: NotificationUtils.dayLabel(root.group?.time ?? 0, root.now)
    readonly property bool critical: root.latest?.urgency === NotificationUrgency.Critical.toString()
    readonly property bool failed: /\b(error|failed|failure)\b/i.test(`${root.latest?.appName} ${root.latest?.summary}`)
    readonly property bool expandable: root.count > 1 || root.expanded || body.truncated || (root.latest?.actions.length ?? 0) > 0
    readonly property real dismissDistance: 70

    signal expandToggled()

    function dismiss() {
        // Discarding rebuilds the group, so take the ids first.
        const ids = root.notifications.map(notif => notif.notificationId);
        ids.forEach(id => Notifications.discardNotification(id));
    }

    implicitHeight: layout.implicitHeight
    height: implicitHeight

    ColumnLayout {
        id: layout

        anchors.left: parent.left
        anchors.right: parent.right
        spacing: Appearance.spacing.xxs

        StyledText {
            visible: root.showDay
            Layout.topMargin: root.firstInList ? 0 : Appearance.spacing.xs
            Layout.leftMargin: Appearance.spacing.xs
            text: root.day
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
        }

        Rectangle {
            id: card

            Layout.fillWidth: true
            implicitHeight: cardContent.implicitHeight + Appearance.spacing.s * 2
            radius: Appearance.rounding.small
            color: Appearance.colors.colLayer2
            clip: true
            opacity: 1 - Math.min(1, Math.abs(swipe.x) / width)

            transform: Translate {
                id: swipe
                x: dragArea.dragDiffX

                Behavior on x {
                    enabled: !dragArea.dragging
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }
            }

            Behavior on implicitHeight {
                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
            }

            DragManager {
                id: dragArea

                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                automaticallyReset: false
                onDragReleased: diffX => {
                    if (Math.abs(diffX) > root.dismissDistance)
                        root.dismiss();
                    else
                        resetDrag();
                }
                onClicked: mouse => {
                    if (mouse.button === Qt.MiddleButton)
                        root.dismiss();
                    else if (mouse.button === Qt.RightButton && root.expandable)
                        root.expandToggled();
                }
            }

            ColumnLayout {
                id: cardContent

                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: Appearance.spacing.s
                    rightMargin: Appearance.spacing.xs
                }
                spacing: Appearance.spacing.s

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Appearance.spacing.m

                    NotificationAppIcon {
                        implicitSize: Appearance.sizes.m3IconButtonSize
                        tone: root.failed ? "error" : root.critical ? "tertiary" : "primary"
                        appIcon: root.group?.appIcon ?? ""
                        image: root.latest?.image ?? ""
                        summary: root.latest?.summary ?? ""
                        urgency: root.critical ? NotificationUrgency.Critical : NotificationUrgency.Normal
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        StyledText {
                            Layout.fillWidth: true
                            text: root.latest?.summary || root.latest?.appName || ""
                            textFormat: Text.PlainText
                            font.pixelSize: Appearance.font.pixelSize.smallie
                            font.variableAxes: Appearance.font.variableAxes.title
                            color: Appearance.colors.colOnSurface
                            elide: Text.ElideRight
                        }
                        StyledText {
                            id: body

                            visible: text !== ""
                            Layout.fillWidth: true
                            text: NotificationUtils.processNotificationBody(root.latest?.body ?? "", root.latest?.appName ?? "").replace(/<img[^>]*>/gi, "").trim().replace(/\n+/g, " ")
                            textFormat: Text.StyledText
                            wrapMode: Text.Wrap // StyledText only elides when it may wrap
                            maximumLineCount: 1
                            elide: Text.ElideRight
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colOnLayer1
                        }
                        StyledText {
                            visible: text !== ""
                            Layout.fillWidth: true
                            text: {
                                const name = root.latest?.appName ?? "";
                                if (root.day !== "Today")
                                    return name;
                                const time = NotificationUtils.relativeTime(root.group?.time ?? 0, root.now);
                                return name === "" ? time : `${name} · ${time}`;
                            }
                            textFormat: Text.PlainText
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                            elide: Text.ElideRight
                        }
                    }

                    M3.Button {
                        id: expandButton

                        visible: root.expandable
                        variant: "tonal"
                        toggleable: true
                        implicitHeight: Appearance.sizes.m3IconButtonSizeXSmall
                        leftPadding: root.count > 1 ? Appearance.spacing.m : Appearance.spacing.xs
                        rightPadding: Appearance.spacing.xs
                        onClicked: root.expandToggled()
                        content: RowLayout {
                            spacing: Appearance.spacing.xxs

                            StyledText {
                                visible: root.count > 1
                                text: root.count
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: Appearance.colors.colOnSurface
                            }
                            MaterialSymbol {
                                text: root.expanded ? "expand_less" : "expand_more"
                                iconSize: Appearance.font.pixelSize.larger
                                color: Appearance.colors.colOnSurface
                            }
                        }
                    }
                    M3.IconButton {
                        Layout.leftMargin: -Appearance.spacing.xs
                        size: "xsmall"
                        materialIcon: "close"
                        tooltip: root.count > 1 ? `Dismiss all ${root.count}` : "Dismiss"
                        onClicked: root.dismiss()
                    }
                }

                Loader {
                    visible: active
                    active: root.expanded
                    Layout.fillWidth: true
                    Layout.leftMargin: Appearance.sizes.m3IconButtonSize + Appearance.spacing.m
                    Layout.rightMargin: Appearance.spacing.xs
                    sourceComponent: ColumnLayout {
                        spacing: Appearance.spacing.xs

                        M3.Divider {
                            Layout.fillWidth: true
                        }
                        NotificationDetail {
                            visible: body.truncated || hasActions
                            notification: root.latest
                            showSummary: false
                        }
                        Repeater {
                            model: root.earlier.slice(0, root.earlierLimit)
                            delegate: NotificationDetail {
                                required property var modelData
                                notification: modelData
                            }
                        }
                        StyledText {
                            visible: root.earlier.length > root.earlierLimit
                            text: `${root.earlier.length - root.earlierLimit} more`
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                        }
                    }
                }
            }
        }
    }
}
