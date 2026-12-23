pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.m3 as M3
import qs.modules.common.widgets
import qs.services

/**
 * One notification in full, inside an open card: its text with links, and its actions.
 */
ColumnLayout {
    id: root

    property var notification
    property bool showSummary: true
    readonly property var actions: root.notification?.actions ?? []
    readonly property bool hasActions: root.actions.length > 0

    Layout.fillWidth: true
    spacing: Appearance.spacing.xs

    StyledText {
        Layout.fillWidth: true
        text: {
            const body = NotificationUtils.processNotificationBody(root.notification?.body ?? "", root.notification?.appName ?? "")
                .replace(/<img[^>]*>/gi, "").trim().replace(/\n/g, "<br/>");
            // The summary is plain text by specification; the body may carry markup.
            const summary = root.showSummary ? (root.notification?.summary ?? "").replace(/&/g, "&amp;").replace(/</g, "&lt;") : "";
            return [summary, body].filter(part => part !== "").join(" · ");
        }
        textFormat: Text.StyledText
        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colOnLayer1
        onLinkActivated: link => {
            Qt.openUrlExternally(link);
            GlobalStates.sidebarRight?.close();
        }

        PointingHandLinkHover {}
    }

    Flow {
        visible: root.hasActions
        Layout.fillWidth: true
        spacing: Appearance.spacing.xs

        Repeater {
            model: root.actions
            delegate: M3.Chip {
                required property var modelData

                variant: "assist"
                compact: true
                text: modelData.text
                onClicked: Notifications.attemptInvokeAction(root.notification.notificationId, modelData.identifier)
            }
        }
    }
}
