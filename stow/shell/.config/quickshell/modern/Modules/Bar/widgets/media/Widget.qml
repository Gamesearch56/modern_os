import QtQuick
import QtQuick.Layouts
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"

Item {
    id: root
    // Keep this pill in the layout from the first frame. Hiding it until
    // a player exists leaves a hollow circle after MPRIS appears.
    implicitWidth: {
        void Media.trackTitle;
        void Media.trackArtist;
        void Media.hasPlayer;
        void Media.playing;
        void Audio.playback;
        void Typography.scale;
        if (BarLayout.vertical)
            return BarLayout.height;
        return row.implicitWidth + Tokens.spacing.md * 2;
    }
    implicitHeight: BarLayout.height

    readonly property bool _mpris: Media.hasPlayer
    readonly property bool _sound: Media.playing || (!root._mpris && !!Audio.playback)
    readonly property real _art: BarLayout.vertical
        ? BarLayout.height - Tokens.spacing.md
        : Tokens.spacing.xl - Tokens.spacing.xxs
    readonly property real _titleMax: Tokens.spacing.xxl * 4
    readonly property string _label: {
        if (root._mpris) {
            const title = Media.trackTitle || "";
            const artist = Media.trackArtist || "";
            if (title.length > 0 && artist.length > 0)
                return title + " — " + artist;
            if (title.length || artist.length)
                return title || artist;
            if ((Media.identity || "").length)
                return Media.identity;
        }
        if (Audio.playback)
            return Audio.streamTitle(Audio.playback);
        return I18n.t("bar.media");
    }
    readonly property string _artUrl: root._mpris ? (Media.trackArtUrl || "") : ""
    readonly property string _streamIcon: root._mpris ? "" : Audio.streamIcon(Audio.playback)
    readonly property bool _appActive: Media.hasPlayer || !!Audio.playback
    readonly property var _stream: {
        void Audio.streams;
        if (Media.hasPlayer)
            return Audio.findStream(Media.desktopEntry)
                || Audio.findStream(Media.identity)
                || Audio.playback;
        return Audio.playback;
    }

    function _raise() {
        if (root._mpris) {
            const desk = Media.desktopEntry;
            const ident = Media.identity;
            if ((desk.length > 0 && Hypr.raiseDesktop(desk)) || (ident.length > 0 && Hypr.raiseDesktop(ident)))
                return;
            Media.raise();
            return;
        }
        const app = Audio.streamAppId(Audio.playback);
        if (app.length)
            Hypr.raiseDesktop(app);
    }

    function _toggle() {
        if (root._mpris)
            Media.togglePlaying();
        else
            Audio.toggleStreamMute(Audio.playback);
    }

    function _transport(go: string) {
        if (go === "previous")
            Media.previous();
        else if (go === "next")
            Media.next();
        else
            root._toggle();
    }

    function _nudge(steps, fine) {
        const step = fine
            ? (Config.widgets.audio?.scrollStepFinePercent ?? 1)
            : (Config.widgets.audio?.scrollStepPercent ?? 5);
        Audio.adjustStreamVolume(root._stream, steps > 0 ? step : -step);
    }

    function _onWheel(w) {
        root._nudge(w.angleDelta.y > 0 ? 1 : -1, !!(w.modifiers & Qt.ShiftModifier));
        w.accepted = true;
    }

    RowLayout {
        id: row
        anchors.centerIn: BarLayout.vertical ? parent : undefined
        anchors.left: BarLayout.vertical ? undefined : parent.left
        anchors.top: BarLayout.vertical ? undefined : parent.top
        anchors.bottom: BarLayout.vertical ? undefined : parent.bottom
        anchors.leftMargin: BarLayout.vertical ? 0 : Tokens.spacing.md
        spacing: BarLayout.vertical ? 0 : Tokens.spacing.sm

        Rectangle {
            Layout.preferredWidth: root._art
            Layout.preferredHeight: root._art
            Layout.alignment: Qt.AlignVCenter | Qt.AlignHCenter
            radius: Tokens.radius.small
            color: Colors.color.surfaceContainerHighest
            clip: true

            Image {
                anchors.fill: parent
                visible: root._artUrl.length > 0
                source: root._artUrl
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                smooth: true
                sourceSize.width: root._art * 2
                sourceSize.height: root._art * 2
            }

            MIcon {
                anchors.centerIn: parent
                visible: root._artUrl.length === 0
                name: root._streamIcon.length ? root._streamIcon : "audio-x-generic-symbolic"
                size: Tokens.icon.sm
                color: Colors.color.onSurface
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: root._appActive ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root._raise()
                onWheel: (w) => root._onWheel(w)
            }
        }

        MText {
            visible: !BarLayout.vertical && root._label.length > 0
            Layout.alignment: Qt.AlignVCenter
            Layout.maximumWidth: root._titleMax
            value: root._label
            styleName: "titleSmall"
            elide: Text.ElideRight
            wrapMode: Text.NoWrap
            verticalAlignment: Text.AlignVCenter

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: root._appActive ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root._raise()
                onWheel: (w) => root._onWheel(w)
            }
        }

        Repeater {
            model: [
                { icon: "media-skip-backward-symbolic", on: !BarLayout.vertical && root._mpris, go: "previous", ok: Media.canGoPrevious },
                { icon: (root._mpris ? Media.playing : !!Audio.playback) ? "media-playback-pause-symbolic" : "media-playback-start-symbolic", on: !BarLayout.vertical, go: "toggle", ok: true },
                { icon: "media-skip-forward-symbolic", on: !BarLayout.vertical && root._mpris, go: "next", ok: Media.canGoNext }
            ]
            delegate: Item {
                required property var modelData
                visible: modelData.on
                Layout.fillHeight: true
                Layout.preferredWidth: root._art + Tokens.spacing.sm
                Layout.leftMargin: -Tokens.spacing.xs
                Layout.rightMargin: -Tokens.spacing.xs

                MIconButton {
                    tip: false
                    anchors.centerIn: parent
                    width: root._art
                    height: root._art
                    tabFocus: false
                    iconName: modelData.icon
                    size: root._art
                    iconSize: Tokens.icon.sm
                    enabled: modelData.ok
                    pointer: root._appActive
                    // Nothing playing: the "Medien" button has nothing to
                    // play or pause, so it does not light up on hover.
                    layerColor: root._appActive ? Colors.color.primary : "transparent"
                    acceptWheel: true
                    onClicked: root._transport(modelData.go)
                    onWheel: (steps, fine) => root._nudge(steps, fine)
                }

                MouseArea {
                    anchors.fill: parent
                    z: -1
                    enabled: modelData.ok && root._appActive
                    hoverEnabled: true
                    cursorShape: root._appActive ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root._transport(modelData.go)
                    onWheel: (w) => root._onWheel(w)
                }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        z: -1
        hoverEnabled: true
        cursorShape: root._appActive ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root._raise()
        onWheel: (w) => root._onWheel(w)
    }

    HoverHandler {
        enabled: root._appActive && !!root._stream
        onHoveredChanged: {
            const p = sliderLoader.item;
            if (p)
                p.setPillHovered(hovered);
        }
    }

    Loader {
        id: sliderLoader
        source: Qt.resolvedUrl("HoverSlider.qml")
        onLoaded: {
            const p = sliderLoader.item;
            if (!p)
                return;
            p.anchorItem = root;
            p.stream = Qt.binding(() => root._stream);
            p.appActive = Qt.binding(() => root._appActive);
        }
    }
}
