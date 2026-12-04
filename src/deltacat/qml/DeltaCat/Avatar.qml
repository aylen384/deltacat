import QtQuick

Rectangle {
    id: root

    property string url
    property string name
    property color avatarColor: Theme.highlight
    property bool showOnline: false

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
        smooth: true
    }
}
