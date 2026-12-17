import QtQuick
import QtQuick.Layouts
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"

MStatusCard {
    id: root

    signal setupRequested()

    iconName: "document-save"
    preferSymbolic: false
    iconColor: Colors.color.primary
    titleKey: "settings.backup.engine"
    subtitleKey: {
        if (Snapshots.status === "ready")
            return "settings.backup.ready";
        if (Snapshots.status === "unconfigured")
            return "settings.backup.unconfigured";
        if (Snapshots.status === "missing")
            return "settings.backup.missing";
        if (Snapshots.status === "unsupported")
            return "settings.backup.unsupported";
        return "";
    }

    trailing: Loader {
        active: Snapshots.status === "missing" || Snapshots.status === "unconfigured"
        visible: active
        sourceComponent: Component {
            MButton {
                kind: "filled"
                key: Snapshots.status === "missing" ? "store.title" : "settings.backup.setup"
                enabled: !Snapshots.running
                onClicked: {
                    if (Snapshots.status === "missing")
                        Store.showPackage("snapper");
                    else
                        root.setupRequested();
                }
            }
        }
    }

    MHint {
        visible: ["unconfigured", "missing", "unsupported"].indexOf(Snapshots.status) >= 0
        key: Snapshots.status === "unconfigured" ? "settings.hints.snapperUnconfigured"
            : Snapshots.status === "unsupported" ? "settings.hints.snapperUnsupported"
            : "settings.hints.snapperMissing"
        Layout.fillWidth: true
    }
}
