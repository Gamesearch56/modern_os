import QtQuick
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"

Item {
    implicitWidth: Tokens.spacing.xxl
    implicitHeight: Tokens.spacing.xxl

    MIconButton {
        tip: false
        tabFocus: false
        anchors.centerIn: parent
        iconName: "x-office-calendar-symbolic"
        key: "calendar.title"
        onClicked: Settings.openAt("bar", "clock")
    }
}
