// Print dialog for Files, the image viewer and the text editor. Stateless:
// the host binds Services/Printers in and turns printRequested into
// Printers.submit(). Printer, copies, two-sided, colour and pages; a
// failure shows its reason and a "Report a problem" link.
import QtQuick
import QtQuick.Layouts
import "../Commons"

MDialog {
    id: root

    property string documentTitle: ""
    property var printers: []
    property string defaultName: ""
    property bool ready: true
    property bool loaded: false
    property bool sending: false
    property string errorKey: ""

    signal printRequested(var options)
    signal settingsRequested()
    signal reportRequested()

    property string _printer: ""
    property int _copies: 1
    property string _sides: "one"
    property string _color: "color"
    property string _pagesMode: "all"
    readonly property bool _have: (root.printers || []).length > 0
    readonly property bool _pagesOk: root._pagesMode === "all" || /^\s*\d+(\s*-\s*\d+)?(\s*,\s*\d+(\s*-\s*\d+)?)*\s*$/.test(pages.text)
    readonly property string _pages: root._pagesMode === "all" ? "" : pages.text.replace(/\s+/g, "")

    titleKey: "printers.dialog.title"
    wide: true
    confirmKey: root._have ? "printers.dialog.print" : "printers.dialog.openSettings"
    confirmEnabled: !root.sending && (!root._have || (root._printer.length > 0 && root._pagesOk))
    busy: root.sending
    busyKey: "printers.dialog.sending"
    cancelKey: "powerMenu.cancel"

    onOpenChanged: {
        if (!open)
            return;
        root._printer = "";
        root._copies = 1;
        root._pagesMode = "all";
        pages.text = "";
        root._pickDefault();
    }
    onPrintersChanged: root._pickDefault()

    function _pickDefault() {
        const list = root.printers || [];
        if (list.some(p => p.name === root._printer))
            return;
        const def = list.find(p => p.name === root.defaultName) || list[0];
        root._printer = def ? String(def.name) : "";
    }

    onConfirmed: {
        if (!root._have) {
            root.settingsRequested();
            return;
        }
        root.printRequested({ printer: root._printer, copies: root._copies, sides: root._sides, color: root._color, pages: root._pages });
    }

    MText {
        Layout.fillWidth: true
        value: root.documentTitle
        styleName: "bodyMedium"
        color: Colors.color.onSurfaceVariant
        elide: Text.ElideMiddle
    }

    MText {
        visible: root.loaded && !root._have
        Layout.fillWidth: true
        key: root.ready ? "printers.dialog.none" : "printers.dialog.noService"
        styleName: "bodyMedium"
        wrapMode: Text.WordWrap
    }

    MLinearProgress {
        visible: !root.loaded
        Layout.fillWidth: true
        indeterminate: true
    }

    ColumnLayout {
        visible: root._have
        Layout.fillWidth: true
        spacing: Tokens.spacing.md

        MField {
            Layout.fillWidth: true
            labelKey: "printers.dialog.printer"
            MSelect {
                model: (root.printers || []).map(p => ({ value: p.name, titleValue: String(p.info || "").length ? String(p.info) : String(p.name) }))
                value: root._printer
                onSelected: (v) => root._printer = String(v)
            }
        }

        MField {
            Layout.fillWidth: true
            labelKey: "printers.dialog.copies"
            RowLayout {
                spacing: Tokens.spacing.sm
                MIconButton {
                    iconName: "list-remove"
                    key: "printers.dialog.fewer"
                    enabled: root._copies > 1
                    onClicked: root._copies = Math.max(1, root._copies - 1)
                }
                MText {
                    value: String(root._copies)
                    styleName: "titleMedium"
                    horizontalAlignment: Text.AlignHCenter
                    Layout.minimumWidth: Tokens.spacing.xxl
                }
                MIconButton {
                    iconName: "list-add"
                    key: "printers.dialog.more"
                    enabled: root._copies < 99
                    onClicked: root._copies = Math.min(99, root._copies + 1)
                }
            }
        }

        MField {
            Layout.fillWidth: true
            labelKey: "printers.dialog.sides"
            MSegmented {
                value: root._sides
                model: [
                    { value: "one", titleKey: "printers.dialog.oneSided" },
                    { value: "long", titleKey: "printers.dialog.twoSided" },
                    { value: "short", titleKey: "printers.dialog.twoSidedShort" }
                ]
                onSelected: (v) => root._sides = String(v)
            }
        }

        MField {
            Layout.fillWidth: true
            labelKey: "printers.dialog.color"
            MSegmented {
                value: root._color
                model: [
                    { value: "color", titleKey: "printers.dialog.colorOn" },
                    { value: "mono", titleKey: "printers.dialog.mono" }
                ]
                onSelected: (v) => root._color = String(v)
            }
        }

        MField {
            Layout.fillWidth: true
            labelKey: "printers.dialog.pages"
            hintKey: root._pagesMode === "some" && !root._pagesOk ? "printers.dialog.pagesBad" : ""
            ColumnLayout {
                spacing: Tokens.spacing.sm
                MSegmented {
                    value: root._pagesMode
                    model: [
                        { value: "all", titleKey: "printers.dialog.pagesAll" },
                        { value: "some", titleKey: "printers.dialog.pagesSome" }
                    ]
                    onSelected: (v) => root._pagesMode = String(v)
                }
                MTextField {
                    id: pages
                    visible: root._pagesMode === "some"
                    Layout.fillWidth: true
                    placeholderKey: "printers.dialog.pagesPlaceholder"
                    maximumLength: 120
                }
            }
        }
    }

    RowLayout {
        visible: root.errorKey.length > 0
        Layout.fillWidth: true
        spacing: Tokens.spacing.sm
        MText {
            Layout.fillWidth: true
            key: root.errorKey
            styleName: "bodySmall"
            color: Colors.color.error
            wrapMode: Text.WordWrap
        }
        MButton {
            kind: "text"
            key: "printers.report"
            onClicked: root.reportRequested()
        }
    }
}
