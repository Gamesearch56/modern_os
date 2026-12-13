import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Widgets"
import "../../Services"

// Lock screen: what is playing, with previous / play-pause / next, so
// music can be paused without unlocking. Off with
// design.bootScreen.mediaOnLock (Settings → Privacy).
MCard {
    id: root

    signal used()

    level: 2
    padding: Tokens.spacing.md
    implicitHeight: row.implicitHeight + root.padding * 2

    Accessible.role: Accessible.Grouping
    Accessible.name: I18n.t("lock.media", { title: Media.trackTitle })

    RowLayout {
        id: row
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: Tokens.spacing.md

        Rectangle {
            Layout.preferredWidth: Tokens.icon.lg + Tokens.spacing.sm
            Layout.preferredHeight: Tokens.icon.lg + Tokens.spacing.sm
            radius: Tokens.radius.small
            color: Colors.color.surfaceContainerHighest
            clip: true

            Image {
                id: art
                anchors.fill: parent
                source: Media.trackArtUrl
                sourceSize.width: Tokens.icon.lg * 2
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: status === Image.Ready
            }
            MIcon {
                anchors.centerIn: parent
                visible: !art.visible
                name: "audio-x-generic-symbolic"
                size: Tokens.icon.md
                color: Colors.color.onSurfaceVariant
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            MText {
                value: Media.trackTitle
                styleName: "titleSmall"
                elide: Text.ElideRight
                maximumLineCount: 1
                Layout.fillWidth: true
            }
            MText {
                visible: Media.trackArtist.length > 0
                value: Media.trackArtist
                styleName: "bodySmall"
                color: Colors.color.onSurfaceVariant
                elide: Text.ElideRight
                maximumLineCount: 1
                Layout.fillWidth: true
            }
        }

        MIconButton {
            iconName: "media-skip-backward-symbolic"
            key: "lock.previous"
            enabled: Media.canGoPrevious
            onClicked: {
                Media.previous();
                root.used();
            }
        }
        MIconButton {
            iconName: Media.playing ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"
            key: Media.playing ? "lock.pause" : "lock.play"
            onClicked: {
                Media.togglePlaying();
                root.used();
            }
        }
        MIconButton {
            iconName: "media-skip-forward-symbolic"
            key: "lock.next"
            enabled: Media.canGoNext
            onClicked: {
                Media.next();
                root.used();
            }
        }
    }
}
