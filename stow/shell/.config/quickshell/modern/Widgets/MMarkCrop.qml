import QtQuick
import "../Commons"

// The crop (or the area being pixelated) on screen: a frame, and with
// `dim` the picture outside it darkened, so what will be cut away shows.
Item {
    id: root

    property rect area: Qt.rect(0, 0, 0, 0)
    property rect crop: Qt.rect(0, 0, 0, 0)
    property bool dim: true

    readonly property bool _shown: root.crop.width > 0 && root.crop.height > 0
    readonly property real _shade: 0.55

    visible: root._shown

    Repeater {
        // Above, below, left of, and right of the crop, inside the picture.
        model: root.dim ? [
            Qt.rect(root.area.x, root.area.y, root.area.width, root.crop.y - root.area.y),
            Qt.rect(root.area.x, root.crop.y + root.crop.height, root.area.width,
                root.area.y + root.area.height - root.crop.y - root.crop.height),
            Qt.rect(root.area.x, root.crop.y, root.crop.x - root.area.x, root.crop.height),
            Qt.rect(root.crop.x + root.crop.width, root.crop.y,
                root.area.x + root.area.width - root.crop.x - root.crop.width, root.crop.height)
        ] : []
        delegate: Rectangle {
            required property rect modelData
            x: modelData.x
            y: modelData.y
            width: Math.max(0, modelData.width)
            height: Math.max(0, modelData.height)
            color: Colors.color.scrim
            opacity: root._shade
        }
    }

    Rectangle {
        x: root.crop.x
        y: root.crop.y
        width: root.crop.width
        height: root.crop.height
        color: "transparent"
        border.color: Colors.color.primary
        border.width: Tokens.stroke.focus
    }
}
