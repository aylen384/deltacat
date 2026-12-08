import QtQuick

// Clickable highlighted text, e.g. to show or hide optional fields.
Text {
    id: link

    signal clicked

    color: Theme.highlight
    font.pointSize: Theme.fs(12)

    HoverHandler {
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        onTapped: link.clicked()
    }
}
