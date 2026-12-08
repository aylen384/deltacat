import QtQuick

// Password field with a show/hide button.
NTextField {
    id: field

    property bool revealed: false

    echoMode: revealed ? TextInput.Normal : TextInput.Password
    rightPadding: eye.width + 8

    IconButton {
        id: eye
        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: field.label ? 6 : 0
        iconName: field.revealed ? "visibilityOff" : "visibility"
        iconSize: 18
        tip: field.revealed ? qsTr("Hide password") : qsTr("Show password")
        onClicked: field.revealed = !field.revealed
    }
}
