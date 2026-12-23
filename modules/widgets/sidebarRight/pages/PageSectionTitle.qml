import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

StyledText {
    Layout.fillWidth: true
    Layout.leftMargin: Appearance.spacing.m
    font.pixelSize: Appearance.font.pixelSize.smallie
    font.variableAxes: Appearance.font.variableAxes.title
    color: Appearance.colors.colOnSurface
}
