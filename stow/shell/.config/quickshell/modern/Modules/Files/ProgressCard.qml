// A thin card for a long copy. It only covers its own rectangle, so the
// rest of the file manager keeps working. Dragging moves it inside the window.
import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Widgets"
import "../../Services"

MCard {
    id: card

    visible: FilesProgress.card
    z: 40
    level: 2
    padding: Tokens.spacing.sm
    borderWidth: Tokens.stroke.hairline
    borderColor: Colors.color.outlineVariant
    width: Math.min(parent ? parent.width - Tokens.spacing.lg * 2 : implicitWidth, Tokens.spacing.xxl * 12)
    height: col.implicitHeight + padding * 2
    x: {
        if (!parent)
            return 0;
        const home = (parent.width - width) / 2 + drag.offsetX;
        const limit = Math.max(Tokens.spacing.md, parent.width - width - Tokens.spacing.md);
        return Math.max(Tokens.spacing.md, Math.min(limit, home));
    }
    y: {
        if (!parent)
            return 0;
        const home = parent.height - height - Tokens.spacing.lg + drag.offsetY;
        const limit = Math.max(Tokens.spacing.md, parent.height - height - Tokens.spacing.md);
        return Math.max(Tokens.spacing.md, Math.min(limit, home));
    }

    readonly property string _eta: {
        const n = Math.max(1, FilesProgress.eta);
        if (n >= 3600)
            return I18n.t("files.progress.hours", { n: Math.max(1, Math.round(n / 3600)) });
        if (n >= 60)
            return I18n.t("files.progress.minutes", { n: Math.max(1, Math.round(n / 60)) });
        return I18n.t("files.progress.seconds", { n: n });
    }

    MTitleDrag {
        id: drag
        anchors.fill: parent
        z: 0
        systemMove: false
        space: card.parent
    }

    ColumnLayout {
        id: col
        z: 1
        width: parent.width
        spacing: Tokens.spacing.xs

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.sm

            MText {
                Layout.fillWidth: true
                value: FilesProgress.name
                styleName: "titleSmall"
                elide: Text.ElideRight
            }

            MIconButton {
                close: true
                iconName: "window-close"
                key: "files.progress.close"
                onClicked: FilesProgress.dismiss()
            }
        }

        MText {
            Layout.fillWidth: true
            value: FilesProgress.dest
            styleName: "bodySmall"
            color: Colors.color.onSurfaceVariant
            elide: Text.ElideMiddle
        }

        MLinearProgress {
            Layout.fillWidth: true
            value: FilesProgress.total > 0 ? FilesProgress.done / FilesProgress.total : 0
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.sm

            MText {
                Layout.fillWidth: true
                value: card._eta
                styleName: "labelMedium"
                color: Colors.color.onSurfaceVariant
                elide: Text.ElideRight
            }

            MButton {
                kind: "text"
                key: "files.cancel"
                onClicked: FilesProgress.requestCancel()
            }
        }
    }
}
