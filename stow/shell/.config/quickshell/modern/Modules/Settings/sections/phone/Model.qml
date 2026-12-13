import QtQuick
import "../../../../Commons"

QtObject {
    readonly property string kdeconnectText: JSON.stringify({ enabled: Config.kdeconnect.enabled })
}
