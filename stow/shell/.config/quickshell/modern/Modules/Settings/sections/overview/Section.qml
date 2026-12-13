import QtQuick
import QtQuick.Layouts
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"
import "."

// Overview: software and hardware facts. Live figures and graphs are in
// the Taskmanager (SUPER + DELETE).
ColumnLayout {
    spacing: Tokens.spacing.md

    Component.onCompleted: Diagnostics.watching = true
    Component.onDestruction: Diagnostics.watching = false

    DiagnosticsView {
        Layout.fillWidth: true
    }
}
