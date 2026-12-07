import QtQuick
import QtQuick.Layouts

// One row with avatar and name, used by the member list and "Chats in common" so both
// look and behave the same (hover background, hand cursor, 11 pt name).
// Extra items (e.g. an action button) can be placed at the end as children.
Item {
    id: row

    property string avatar
    property string name
    property color avatarColor: Theme.highlight
    property color nameColor: Theme.text
    property string suffix
    default property alias trailing: trailingRow.data

    signal clicked

    width: ListView.view ? ListView.view.width : implicitWidth
    implicitHeight: 48
    height: implicitHeight

    Rectangle {
        anchors.fill: parent
        radius: 4
        color: hover.hovered ? Theme.hover : "transparent"
    }

    HoverHandler {
        id: hover
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        onTapped: row.clicked()
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 6
        anchors.rightMargin: 4
        spacing: Theme.paddingMedium

        Avatar {
            Layout.preferredWidth: 36
            Layout.preferredHeight: 36
            url: row.avatar
            name: row.name
            avatarColor: row.avatarColor
        }

        Text {
            Layout.fillWidth: true
            text: row.name
            color: row.nameColor
            font.weight: Font.DemiBold
            font.pointSize: Theme.fontSize
            elide: Text.ElideRight
        }

        Text {
            visible: row.suffix !== ""
            text: row.suffix
            color: Theme.buttonText
            font.pointSize: Theme.fs(12)
        }

        Row {
            id: trailingRow
            Layout.alignment: Qt.AlignVCenter
        }
    }
}
