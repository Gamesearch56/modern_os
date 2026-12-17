import QtQuick
import QtQuick.Layouts
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"
import "../../"

// Privacy dot (Services/PrivacyWatch): shown by the bar itself, first in
// the right island, only while the microphone, a camera or the screen is
// in use. One small icon per kind with a dot; a click lists which apps,
// and a click on an app brings up its window (PrivacyWatch.reveal).
Item {
    id: root
    property var barScreen: null
    implicitWidth: row.implicitWidth + Tokens.spacing.md * 2
    implicitHeight: BarLayout.height

    readonly property var kinds: [
        { on: PrivacyWatch.mic, icon: "audio-input-microphone-symbolic", key: "mic", apps: PrivacyWatch.micApps },
        { on: PrivacyWatch.camera, icon: "camera-web-symbolic", key: "camera", apps: PrivacyWatch.cameraApps },
        { on: PrivacyWatch.screen, icon: "video-display-symbolic", key: "screen", apps: PrivacyWatch.screenApps }
    ].filter(k => k.on)

    // One row per app of each kind ("unknown" when a stream names none).
    readonly property var rows: {
        const out = [];
        for (const k of root.kinds) {
            const apps = k.apps.length ? k.apps : [""];
            for (const a of apps)
                out.push({ icon: k.icon, key: k.key, app: a, canReveal: a.length > 0 && PrivacyWatch.pidsOf(a).length > 0 });
        }
        return out;
    }

    Accessible.role: Accessible.Button
    Accessible.name: root.kinds.map(k => I18n.t("privacy." + k.key + "On")).join(", ")

    BarIslandHit {
        checked: popup.open
        onClicked: popup.open = !popup.open
    }

    RowLayout {
        id: row
        anchors.centerIn: parent
        z: 1
        spacing: Tokens.spacing.sm + Tokens.spacing.xxs // each icon carries its dot on its corner

        Repeater {
            model: root.kinds
            Item {
                required property var modelData
                implicitWidth: Tokens.icon.sm + Tokens.spacing.xs
                implicitHeight: Tokens.icon.sm
                MIcon {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    name: modelData.icon
                    size: Tokens.icon.sm
                    color: Colors.color.onSurface
                }
                // The dot: the theme accent for mic and camera, the error
                // colour for a shared screen.
                Rectangle {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    width: Tokens.spacing.sm
                    height: width
                    radius: width / 2
                    color: modelData.key === "screen" ? Colors.color.error : Colors.color.tertiary
                }
            }
        }
    }

    BarLayerPopup {
        id: popup
        open: false
        anchorItem: root
        barScreen: root.barScreen
        panelWidth: Tokens.spacing.xxl * 11
        panelHeight: list.implicitHeight + Tokens.spacing.md * 2
        hAlign: Qt.AlignHCenter

        BarPanelChrome {
            id: list
            width: parent.width
            titleKey: "privacy.title"

            Repeater {
                model: root.rows
                MListItem {
                    required property var modelData
                    Layout.fillWidth: true
                    iconName: modelData.icon
                    titleKey: "privacy." + modelData.key + "On"
                    subtitleValue: modelData.app.length ? modelData.app : I18n.t("privacy.unknownApp")
                    hoverHighlight: modelData.canReveal
                    pointerHover: modelData.canReveal
                    Accessible.description: modelData.canReveal ? I18n.t("privacy.showApp", { name: modelData.app }) : ""
                    onClicked: {
                        if (modelData.canReveal && PrivacyWatch.reveal(modelData.app))
                            popup.open = false;
                    }
                    MIcon {
                        visible: modelData.canReveal
                        name: "go-next-symbolic"
                        size: Tokens.icon.sm
                        color: Colors.color.onSurfaceVariant
                    }
                }
            }
            MText {
                key: "privacy.hint"
                styleName: "bodySmall"
                color: Colors.color.onSurfaceVariant
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }
    }
}
