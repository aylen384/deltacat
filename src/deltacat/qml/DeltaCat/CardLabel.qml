import QtQuick
import QtQuick.Layouts

// Bold title over a small secondary line (hidden when empty), for cards and list rows.
ColumnLayout {
    property alias title: titleText.text
    property alias titleElide: titleText.elide
    property alias subtitle: subtitleText.text

    Layout.fillWidth: true
    spacing: 0

    Text {
        id: titleText
        Layout.fillWidth: true
        color: Theme.text
        font.weight: Font.DemiBold
        elide: Text.ElideRight
    }

    Text {
        id: subtitleText
        Layout.fillWidth: true
        visible: text !== ""
        color: Theme.buttonText
        font.pointSize: Theme.fs(12)
        elide: Text.ElideRight
    }
}
