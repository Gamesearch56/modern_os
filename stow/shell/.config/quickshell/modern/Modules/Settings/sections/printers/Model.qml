import QtQuick

// Printers keep no config: CUPS owns the queues, lpoptions the default.
QtObject {
    readonly property bool stateless: true
}
