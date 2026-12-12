// The print dialog for this window, driven by Services/Printers.
import QtQuick
import "../../Commons"
import "../../Widgets"
import "../../Services"

MPrintDialog {
    anchors.fill: parent
    open: Printers.dialogOpen
    documentTitle: Printers.dialogTitle
    printers: Printers.printers
    defaultName: Printers.defaultName
    ready: Printers.ready
    loaded: Printers.loaded
    sending: Printers.busyOp === "print"
    errorKey: Printers.errorOp === "print" ? Printers.errorKey : ""
    onPrintRequested: (o) => Printers.submit(o)
    onSettingsRequested: {
        Printers.closeDialog();
        Printers.openSettings();
    }
    onReportRequested: Printers.report()
    onCancelled: Printers.closeDialog()
}
