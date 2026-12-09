import QtQuick

Rectangle {
    id: root

    property string url
    property string name
    property color avatarColor: Theme.highlight
    property bool showOnline: false
    // The ring around the dot: the background behind the avatar.
    property color onlineRingColor: Theme.window

    implicitWidth: Theme.avatarSize
    implicitHeight: Theme.avatarSize
    radius: width / 2
    color: img.status === Image.Ready ? "transparent" : avatarColor

    function initial(n) {
        n = (n || "").replace(/^[~#@\s]+/, "")
        if (!n.length)
            return "?"
        return String.fromCodePoint(n.codePointAt(0)).toUpperCase()
    }

    Text {
        anchors.centerIn: parent
        visible: img.status !== Image.Ready
        text: root.initial(root.name)
        color: "white"
        font.pixelSize: root.height * 0.45
        font.weight: Font.DemiBold
    }

    Image {
        id: img
        anchors.fill: parent
        source: root.url ? "image://avatar/" + encodeURIComponent(root.url) : ""
        sourceSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(height * Screen.devicePixelRatio))
        asynchronous: true
    }

    // Green "recently seen" dot.
    Rectangle {
        visible: root.showOnline
        width: Math.round(Math.max(10, root.width * 0.3))
        height: width
        radius: width / 2
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: -Math.round(root.width * 0.02)
        color: Theme.green
        border.width: root.width > 48 ? 3 : 2
        border.color: root.onlineRingColor
    }
}
