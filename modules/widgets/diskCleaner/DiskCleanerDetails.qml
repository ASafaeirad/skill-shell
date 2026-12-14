pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.m3 as M3
import qs.modules.common.widgets

/** The same category breakdown is editable in a group and read-only at confirmation. */
StyledFlickable {
    id: root

    required property var tier
    readonly property bool reviewing: !root.tier
    readonly property var categories: root.reviewing ? DiskCleanerService.selectedCategories
        : DiskCleanerService.categoriesIn(root.tier.key)
    readonly property bool includesTrash: root.categories.some(c => c.id === "trash")
    readonly property bool includesOrphans: root.categories.some(c => c.id === "orphans")

    clip: true
    contentHeight: column.implicitHeight + 2 * Appearance.spacing.lg

    ColumnLayout {
        id: column

        x: Appearance.spacing.lg
        y: Appearance.spacing.lg
        width: root.width - 2 * x
        spacing: Appearance.spacing.s

        StyledText {
            Layout.fillWidth: true
            text: root.reviewing ? "Permanently delete the selected items?"
                : root.tier.description
            font.pixelSize: Appearance.font.pixelSize.normal
            font.variableAxes: Appearance.font.variableAxes.title
            wrapMode: Text.WordWrap
        }
        StyledText {
            Layout.fillWidth: true
            visible: root.includesTrash || root.includesOrphans
            text: [root.includesTrash ? "This empties the entire Trash." : "",
                   root.includesOrphans ? "All orphaned packages and their unused dependencies will be uninstalled." : ""].join(" ").trim()
            color: Appearance.colors.colError
            wrapMode: Text.WordWrap
        }
        StyledText {
            Layout.fillWidth: true
            Layout.bottomMargin: Appearance.spacing.s
            text: "Expand a category to see its largest items. Cleanup applies to the entire category."
            color: Appearance.colors.colSubtext
            font.pixelSize: Appearance.font.pixelSize.smallie
            wrapMode: Text.WordWrap
        }

        StyledText {
            Layout.fillWidth: true
            Layout.bottomMargin: Appearance.spacing.s
            visible: root.reviewing && DiskCleanerService.selectedRootCount > 0
                && DiskCleanerService.selectedRootCount < root.categories.length
            text: "Canceling the password prompt skips only the locked categories."
            color: Appearance.colors.colSubtext
            font.pixelSize: Appearance.font.pixelSize.smallie
            wrapMode: Text.WordWrap
        }

        Repeater {
            model: root.categories

            delegate: M3.Card {
                id: category

                required property var modelData
                property bool expanded: false

                // Reveal the expanded items even when this row was at the bottom.
                onHeightChanged: if (expanded) Qt.callLater(() => {
                    const top = column.y + category.y;
                    const bottom = top + category.height + Appearance.spacing.s;
                    if (bottom > root.contentY + root.height)
                        root.contentY = Math.min(top, bottom - root.height);
                })

                Layout.fillWidth: true
                padding: Appearance.spacing.xxs
                spacing: 0

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    M3.Checkbox {
                        visible: !root.reviewing
                        Accessible.name: category.modelData.label
                        checked: !!DiskCleanerService.selection[category.modelData.id]
                        enabled: !DiskCleanerService.busy
                        onClicked: DiskCleanerService.setSelected(category.modelData.id, checked)
                    }
                    M3.ListItem {
                        Layout.fillWidth: true
                        compact: true
                        leadingIcon: category.modelData.icon
                        text: category.modelData.label
                        Accessible.expanded: category.expanded
                        onClicked: category.expanded = !category.expanded

                        MaterialSymbol {
                            visible: category.modelData.root
                            text: "lock"
                            color: Appearance.colors.colSubtext
                            iconSize: Appearance.font.pixelSize.small
                            HoverHandler { id: lockHover }
                            M3.Tooltip {
                                text: "Requires a password"
                                extraVisibleCondition: lockHover.hovered
                            }
                        }
                        StyledText {
                            text: DiskCleanerService.formatBytes(category.modelData.size)
                            font.features: ({ "tnum": 1 })
                        }
                        MaterialSymbol {
                            text: category.expanded ? "expand_less" : "expand_more"
                            iconSize: Appearance.font.pixelSize.huge
                            color: Appearance.colors.colSubtext
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: Appearance.spacing.lg
                    Layout.rightMargin: Appearance.spacing.lg
                    Layout.bottomMargin: Appearance.spacing.m
                    visible: category.expanded
                    spacing: Appearance.spacing.s

                    M3.Divider {}

                    Repeater {
                        model: category.expanded ? category.modelData.items : []

                        delegate: RowLayout {
                            id: entry

                            required property var modelData
                            Layout.fillWidth: true
                            spacing: Appearance.spacing.m

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: Appearance.spacing.xxs

                                StyledText {
                                    Layout.fillWidth: true
                                    text: entry.modelData.name
                                    textFormat: Text.PlainText
                                    wrapMode: Text.WrapAnywhere
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: Appearance.font.pixelSize.smallie
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    visible: text.length > 0
                                    text: entry.modelData.meta
                                    textFormat: Text.PlainText
                                    wrapMode: Text.Wrap
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: Appearance.colors.colSubtext
                                }
                            }
                            StyledText {
                                text: DiskCleanerService.formatBytes(entry.modelData.size)
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                font.features: ({ "tnum": 1 })
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        visible: !!category.modelData.more

                        StyledText {
                            Layout.fillWidth: true
                            text: category.modelData.more?.label ?? ""
                            font.pixelSize: Appearance.font.pixelSize.smallie
                            color: Appearance.colors.colSubtext
                        }
                        StyledText {
                            text: DiskCleanerService.formatBytes(category.modelData.more?.size ?? 0)
                            font.pixelSize: Appearance.font.pixelSize.smallie
                            font.features: ({ "tnum": 1 })
                            color: Appearance.colors.colSubtext
                        }
                    }
                }
            }
        }
    }
}
