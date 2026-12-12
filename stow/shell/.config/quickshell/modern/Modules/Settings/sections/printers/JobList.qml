// Waiting print jobs, each with a cancel button.
import QtQuick
import QtQuick.Layouts
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"

ColumnLayout {
    id: root

    spacing: Tokens.spacing.sm

    Repeater {
        model: (Printers.jobs || []).length
        MListItem {
            required property int index
            readonly property var job: Printers.jobs[index]
            Layout.fillWidth: true
            compact: true
            hoverHighlight: false
            iconName: "document-print"
            titleValue: String(job.id || "")
            subtitleValue: Printers.printerLabel((Printers.printers || []).find(p => p.name === job.printer) || { name: job.printer })
            MIconButton {
                iconName: "process-stop"
                key: "printers.cancelJob"
                busy: Printers.busyOp === "cancel" && Printers.busyName === job.id
                enabled: !Printers.busy
                onClicked: Printers.cancel(String(job.id))
            }
        }
    }
}
