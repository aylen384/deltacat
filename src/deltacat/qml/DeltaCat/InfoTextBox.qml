import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Read-only box for a group's topic or a user's bio (rich text with clickable links).
Rectangle {
    id: root

    property string html
    property string placeholderText
    property int maxHeight: 160

    Layout.fillWidth: true
    Layout.preferredHeight: Math.min(body.implicitHeight + 16, maxHeight)
    radius: 4
    color: Theme.base

    ScrollView {
        id: scroll
        anchors.fill: parent
        anchors.margins: 8
        anchors.rightMargin: 2
        contentWidth: availableWidth
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

        TextEdit {
            id: body
            width: scroll.availableWidth - 6
            text: root.html
            textFormat: TextEdit.RichText
            readOnly: true
            selectByMouse: true
            wrapMode: TextEdit.Wrap
            color: Theme.text
            selectionColor: Theme.highlight
            selectedTextColor: Theme.highlightedText
            // Delta Chat links open here, others (incl. mailto:) outside.
            onLinkActivated: link => Backend.isDeltaChatLink(link) ? Backend.openUrl(link) : Qt.openUrlExternally(link)

            HoverHandler {
                cursorShape: body.hoveredLink ? Qt.PointingHandCursor : Qt.IBeamCursor
            }
        }
    }

    Text {
        x: 8
        y: 8
        visible: root.html === ""
        text: root.placeholderText
        color: Theme.buttonText
    }
}
