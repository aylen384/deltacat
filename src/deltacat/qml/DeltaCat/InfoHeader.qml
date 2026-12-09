import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Header of the user and group info dialogs: picture, name with a pen to edit it, and
// detail lines below it (the children: member count, or own name and last seen).
RowLayout {
    id: root

    property string title
    property alias url: avatar.url
    property alias avatarColor: avatar.avatarColor
    // Hover overlay with a pen, for changing the picture.
    property alias avatarEditable: avatar.editable
    property alias avatarInteractive: avatar.interactive
    property string avatarTip
    // Green dot on the picture.
    property bool online: false
    property bool bot: false
    property bool canEdit: false
    property string editTip
    // The name is shown as `nameField` instead.
    property bool editing: false
    property bool canSave: true
    property string saveTip: qsTr("Save")
    readonly property alias nameField: nameField
    default property alias details: lines.data

    signal avatarTapped
    signal editRequested
    signal editAccepted
    signal editCanceled

    Layout.fillWidth: true
    spacing: Theme.paddingLarge

    EditableAvatar {
        id: avatar
        Layout.preferredWidth: 56
        Layout.preferredHeight: 56
        Layout.alignment: Qt.AlignVCenter
        name: root.title
        onTapped: root.avatarTapped()

        ToolTip.visible: hovered && root.avatarTip !== ""
        ToolTip.text: root.avatarTip
        ToolTip.delay: 500

        Rectangle {
            visible: root.online
            width: 16
            height: 16
            radius: 8
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            color: Theme.green
            border.width: 3
            border.color: Theme.window
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 0

        // A Row with computed widths: a RowLayout would keep the widths of the previous
        // name when the name changes while the dialog is closed.
        Row {
            id: titleRow
            Layout.fillWidth: true
            visible: !root.editing
            spacing: 6

            // One line: a long name is first set smaller (to fit the room left by the badge
            // and pen), and only shortened below that.
            DialogTitle {
                id: titleText

                readonly property real fullSize: Theme.fs(18)
                readonly property real room: titleRow.width - (root.bot ? badge.width + titleRow.spacing : 0) - (root.canEdit ? pen.width + titleRow.spacing : 0)

                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, Math.min(implicitWidth, room))
                text: root.title
                font.pointSize: fullName.advanceWidth > room && room > 0 ? Math.max(Theme.fs(14), Math.floor(2 * fullSize * room / fullName.advanceWidth * 0.97) / 2) : fullSize
                elide: Text.ElideRight

                TextMetrics {
                    id: fullName
                    font.family: titleText.font.family
                    font.weight: titleText.font.weight
                    font.pointSize: titleText.fullSize
                    text: root.title
                }

                HoverHandler {
                    id: titleHover
                    enabled: titleText.truncated
                }

                ToolTip.visible: titleHover.hovered
                ToolTip.text: root.title
                ToolTip.delay: 500
            }

            Rectangle {
                id: badge
                anchors.verticalCenter: parent.verticalCenter
                visible: root.bot
                implicitWidth: botLabel.implicitWidth + 10
                implicitHeight: botLabel.implicitHeight + 4
                radius: 3
                color: Qt.alpha(Theme.highlight, 0.25)

                Text {
                    id: botLabel
                    anchors.centerIn: parent
                    text: qsTr("Bot")
                    color: Theme.text
                    font.pointSize: Theme.fs(11)
                    font.weight: Font.Bold
                }
            }

            IconButton {
                id: pen
                anchors.verticalCenter: parent.verticalCenter
                visible: root.canEdit
                iconName: "edit"
                iconSize: 16
                tip: root.editTip
                onClicked: root.editRequested()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: root.editing
            spacing: 6

            NTextField {
                id: nameField
                Layout.fillWidth: true
                label: qsTr("Name")
                onAccepted: if (root.canSave) root.editAccepted()
                Keys.onEscapePressed: root.editCanceled()
            }

            IconButton {
                iconName: "check"
                tip: root.saveTip
                enabled: root.canSave
                onClicked: root.editAccepted()
            }

            IconButton {
                iconName: "close"
                tip: qsTr("Cancel (Esc)")
                onClicked: root.editCanceled()
            }
        }

        ColumnLayout {
            id: lines
            Layout.fillWidth: true
            Layout.topMargin: 2
            spacing: 0
        }
    }
}
