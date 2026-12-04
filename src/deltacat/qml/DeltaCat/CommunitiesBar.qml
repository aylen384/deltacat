import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The narrow column on the far left. nheko shows communities here, we show Delta Chat profiles.
Rectangle {
    id: root

    signal addAccountRequested
    signal settingsRequested
    signal profileRequested

    implicitWidth: 52
    color: Theme.sidebar

    Rectangle {
        anchors.right: parent.right
        width: 1
        height: parent.height
        color: Theme.separator
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: Theme.paddingMedium
        anchors.bottomMargin: Theme.paddingMedium
        spacing: Theme.paddingMedium

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            model: Backend.accounts
            spacing: 6
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            delegate: Item {
                id: del

                required property int accountId
                required property string name
                required property string tag
                required property string avatar
                required property string color
                required property int unread

                readonly property bool selected: accountId === Backend.currentAccountId

                width: ListView.view.width
                height: 44

                Rectangle {
                    anchors.fill: parent
                    // 1 px less on the right: that's the separator line.
                    anchors.leftMargin: 4
                    anchors.rightMargin: 5
                    radius: 6
                    color: del.selected ? Theme.highlight : hover.hovered ? Qt.alpha(Theme.sidebarText, 0.1) : "transparent"
                }

                Avatar {
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: -0.5
                    width: 34
                    height: 34
                    url: del.avatar
                    name: del.name
                    avatarColor: del.color
                }

                Badge {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.rightMargin: 2
                    anchors.topMargin: -2
                    count: del.selected ? 0 : del.unread
                }

                HoverHandler {
                    id: hover
                    cursorShape: Qt.PointingHandCursor
                }

                // The current profile opens its settings; others are switched to.
                TapHandler {
                    onTapped: del.selected ? root.profileRequested() : Backend.selectAccount(del.accountId)
                }

                ToolTip.visible: hover.hovered
                // The profile label ("Work", "Family") is only shown to you.
                ToolTip.text: del.tag ? del.name + " (" + del.tag + ")" : del.name
                ToolTip.delay: 500
            }
        }

        IconButton {
            Layout.alignment: Qt.AlignHCenter
            iconName: "add"
            iconSize: 24
            iconColor: Theme.sidebarText
            tip: qsTr("Add profile")
            onClicked: root.addAccountRequested()
        }

        IconButton {
            Layout.alignment: Qt.AlignHCenter
            iconName: "settings"
            iconSize: 22
            iconColor: Theme.sidebarText
            tip: qsTr("Settings")
            onClicked: root.settingsRequested()
        }
    }
}
