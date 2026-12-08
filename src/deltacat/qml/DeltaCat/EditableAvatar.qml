import QtQuick

// Avatar that can be clicked, with an "edit" overlay on hover.
Item {
    id: root

    property alias url: avatar.url
    property alias name: avatar.name
    property alias avatarColor: avatar.avatarColor
    // Show the edit overlay on hover.
    property bool editable: true
    // Hand cursor and taps.
    property bool interactive: true
    readonly property alias hovered: hover.hovered

    signal tapped

    Avatar {
        id: avatar
        anchors.fill: parent
    }

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        visible: root.editable && hover.hovered
        color: Qt.rgba(0, 0, 0, 0.5)

        Icon {
            anchors.centerIn: parent
            width: 24
            height: 24
            iconName: "edit"
            color: "white"
        }
    }

    HoverHandler {
        id: hover
        enabled: root.interactive
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        enabled: root.interactive
        onTapped: root.tapped()
    }
}
