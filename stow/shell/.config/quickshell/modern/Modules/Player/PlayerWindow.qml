import Quickshell
import QtQuick
import "../../Commons"
import "../../Widgets"
import "../../Services"
import "actions.js" as ActionList
import "playops.js" as Ops

// One Mediaplayer window: the video fills it, and the controls and the
// pointer only show while the pointer moves inside it, rests on a control,
// a control has key focus, a menu or dialog is open, a song plays, or
// nothing plays yet. Fullscreen uses the same wait. A playing video reports
// a still pointer as movement, and that must not keep the controls up.
// The compositor title carries the file's name for the taskbar and Overview.
FloatingWindow {
    id: win

    property var module: null
    readonly property bool _dialog: dialog.open || editDialog.open
    readonly property bool fullscreen: !!win.screen && win.width >= win.screen.width && win.height >= win.screen.height
    readonly property bool _song: playback.ready && !playback.hasVideo
    readonly property bool _onControls: win._over(top, hover.point.position) || win._over(bar, hover.point.position)
    readonly property bool _keyed: top.activeFocus || bar.activeFocus
    readonly property bool chromeShown: PlayerDoc.empty || playback.failed || win._song || PlayerEdit.active
        || (hover.hovered && (!win._resting || win._onControls))
        || win._keyed || top.menuOpen || bar.menuOpen || win._dialog
    property bool _resting: false
    property point _anchor: Qt.point(-1, -1)

    // The bar's hover flag sticks once the video surface takes the pointer
    // in fullscreen, so the point is tested against the controls themselves.
    function _over(item: var, at: point): bool {
        if (!item || !item.visible || item.width <= 0 || item.height <= 0 || !at)
            return false;
        const local = item.mapFromItem(surface, at.x, at.y);
        return item.contains(local);
    }

    function _wake(at: point, force: bool) {
        if (!at || !isFinite(at.x) || !isFinite(at.y))
            return;
        if (!force && !Ops.idleMove(win._anchor, at))
            return;
        win._anchor = Qt.point(at.x, at.y);
        win._resting = false;
        rest.restart();
    }

    title: PlayerDoc.empty ? I18n.t("player.windowTitleEmpty") : I18n.t("player.windowTitle", { name: PlayerDoc.name })
    color: PlayerDoc.empty || win._song ? Colors.color.surfaceContainerLowest : Colors.color.scrim
    implicitWidth: Tokens.window.playerWidth
    implicitHeight: Tokens.window.playerHeight
    minimumSize: Qt.size(Tokens.spacing.xxl * 10, Tokens.spacing.xxl * 6)

    onClosed: win.module.quit()
    on_DialogChanged: {
        if (!win._dialog)
            Qt.callLater(() => playback.forceActiveFocus());
    }
    Component.onCompleted: playback.forceActiveFocus()

    Item {
        id: surface
        anchors.fill: parent

        HoverHandler {
            id: hover
            cursorShape: win.chromeShown ? Qt.ArrowCursor : Qt.BlankCursor
            onPointChanged: win._wake(point.position, false)
            onHoveredChanged: if (hovered) win._wake(point.position, false)
        }

        Timer {
            id: rest
            interval: Motion.viewerChromeIdleMs
            onTriggered: {
                win._resting = true;
                // Fullscreen can leave this scope focused with no control
                // focused, which would pin the bar up. Keys stay on the video.
                if (chrome.activeFocus && !win._keyed)
                    playback.forceActiveFocus();
            }
        }

        Playback {
            id: playback
            anchors.fill: parent
            visible: !PlayerDoc.empty
            onTapped: actions.run("playPause")
            onDoubleTapped: actions.run("fullscreen")
            onWheeled: (steps) => actions.run(steps > 0 ? "volumeUp" : "volumeDown")
            onZoomed: (zoom) => osd.show(I18n.t("player.osd.zoom", { percent: Math.round(zoom * 100) }))
        }

        InfoPanel {
            id: info
            visible: PlayerPrefs.info && !PlayerDoc.empty
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Tokens.spacing.md
            anchors.topMargin: top.height + Tokens.spacing.md * 2
            pixelWidth: playback.frameWidth
            pixelHeight: playback.frameHeight
            length: playback.duration
            z: 2
        }

        MEmptyState {
            anchors.fill: parent
            visible: PlayerDoc.empty
            iconName: "modern-mediaplayer-symbolic"
            titleKey: "player.empty.title"
            hintKey: "player.empty.hint"
            actionKey: "player.empty.open"
            onActionClicked: win.module.choose()
        }

        FocusScope {
            id: chrome
            anchors.fill: parent
            opacity: win.chromeShown ? 1 : 0
            visible: opacity > 0

            Behavior on opacity {
                NumberAnimation {
                    duration: Motion.mediumMs
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Motion.easingStandard
                }
            }

            TopBar {
                id: top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Tokens.spacing.md
                actions: actions
            }

            Controls {
                id: bar
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: Tokens.spacing.md
                visible: !PlayerDoc.empty
                actions: actions
                playback: playback
            }
        }

        EditBar {
            id: editBar
            visible: PlayerEdit.active
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: bar.height + Tokens.spacing.md * 2
            dialog: editDialog
            playback: playback
        }

        Osd {
            id: osd
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: win.chromeShown ? top.height + Tokens.spacing.md * 2 : Tokens.spacing.lg
        }

        DropArea {
            anchors.fill: parent
            enabled: !PlayerEdit.active
            keys: ["text/uri-list"]
            onDropped: (drop) => {
                if (drop.hasUrls) {
                    PlayerDoc.open(drop.urls.map(u => String(u)));
                    drop.acceptProposedAction();
                }
            }
        }

        MDialog {
            id: dialog
            property var params: ({})
            anchors.fill: parent
            titleKey: "player.notice.title"
            bodyKey: String(dialog.params.key || "player.errors.failed")
            bodyParams: dialog.params
            confirmKey: "player.ok"
            showCancel: false
            onConfirmed: dialog.open = false
            onCancelled: dialog.open = false
        }

        EditDialog {
            id: editDialog
            onAgreed: (kind) => {
                if (kind === "overwrite")
                    editBar.overwrite();
                else
                    PlayerEdit.stop();
            }
        }
    }

    Connections {
        target: PlayerDoc
        function onNoticeChanged() {
            if (!PlayerDoc.notice.length)
                return;
            dialog.params = Object.assign({ key: PlayerDoc.notice }, PlayerDoc.noticeParams);
            dialog.open = true;
            PlayerDoc.clearNotice();
        }
        function onSaved(path, copied) {
            osd.show(I18n.t(copied ? "player.osd.savedCopied" : "player.osd.saved"));
        }
    }

    // The saved video plays next: the copy (on the clipboard as a file),
    // or the rewritten video itself.
    Connections {
        target: PlayerEdit
        function onSaved(path, mode) {
            osd.show(I18n.t(mode === "copy" ? "player.edit.savedCopy" : "player.edit.savedOver"));
            PlayerDoc.open([path]);
        }
    }

    Actions {
        id: actions
        playback: playback
        window: win
        osd: osd
    }

    MActionKeys {
        model: ActionList.bindable()
        actions: actions
        armed: !win._dialog && !PlayerEdit.active
    }

    EditKeys {
        armed: PlayerEdit.active && !win._dialog
        bar: editBar
        playback: playback
    }
}
