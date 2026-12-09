import QtQuick
import "../../Services"
import "../../Widgets"

// The edit mode's two questions: leaving with marks unsaved, and writing
// the marks into the video itself instead of a copy.
MDialog {
    id: root

    property string kind: ""

    signal agreed(string kind)

    function ask(kind: string) {
        root.kind = kind;
        root.open = true;
    }

    anchors.fill: parent
    titleKey: root.kind === "overwrite" ? "player.edit.replace.title" : "player.edit.discard.title"
    bodyKey: root.kind === "overwrite" ? "player.edit.replace.body" : "player.edit.discard.body"
    bodyParams: ({ name: PlayerDoc.name })
    confirmKey: root.kind === "overwrite" ? "player.edit.replace.confirm" : "player.edit.discard.confirm"
    cancelKey: "player.edit.cancel"
    destructive: true
    onConfirmed: {
        root.open = false;
        root.agreed(root.kind);
    }
    onCancelled: root.open = false
}
