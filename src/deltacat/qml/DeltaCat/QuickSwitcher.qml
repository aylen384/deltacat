import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Ctrl+K room switcher, like nheko's. Also picks the chat for an app's "send to chat".
Popup {
    id: switcher

    property var results: []
    property int current: 0
    // Pick mode: called with the chosen chat id instead of opening the chat.
    property var pickCallback: null
    property var cancelCallback: null
    property string pickTitle

    onCurrentChanged: list.positionViewAtIndex(current, ListView.Contain)

    parent: Overlay.overlay
    x: Math.round((parent.width - width) / 2)
    y: Math.round(parent.height / 6)
    width: Math.min(520, parent.width - 40)
    height: Math.min(implicitHeight, parent.height - y - 20)
    padding: 8
    modal: true
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    function refresh() {
        results = Backend.searchChats(field.text)
        current = 0
        list.positionViewAtBeginning()
    }

    // Let the user choose a chat; `callback(chatId)` or `cancelled()` is called.
    function pick(title, callback, cancelled) {
        pickTitle = title
        pickCallback = callback
        cancelCallback = cancelled || null
        open()
    }

    onClosed: {
        const cancelled = cancelCallback
        pickCallback = null
        cancelCallback = null
        if (cancelled)
            cancelled()
    }

    function activate(i) {
        if (i < 0 || i >= results.length)
            return
        const r = results[i]
        if (pickCallback) {
            const callback = pickCallback
            cancelCallback = null
            close()
            callback(r.chatId)
            return
        }
        if (r.archived !== Backend.showArchived)
            Backend.setShowArchived(r.archived)
        Backend.selectChat(r.chatId)
        close()
    }

    onOpened: {
        field.text = ""
        refresh()
        field.forceActiveFocus()
    }

    Overlay.modal: Rectangle {
        color: Qt.rgba(0, 0, 0, 0.4)
    }

    background: Rectangle {
        color: Theme.window
        radius: 6
        border.color: Theme.separator
    }

    contentItem: ColumnLayout {
        spacing: 6

        Text {
            Layout.fillWidth: true
            Layout.margins: 4
            visible: !!switcher.pickCallback
            text: switcher.pickTitle
            color: Theme.text
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }

        NTextField {
            id: field
            Layout.fillWidth: true
            placeholderText: qsTr("Search for a chat…")
            onTextChanged: switcher.refresh()
            onAccepted: switcher.activate(switcher.current)
            Keys.onUpPressed: switcher.current = Math.max(0, switcher.current - 1)
            Keys.onDownPressed: switcher.current = Math.min(switcher.results.length - 1, switcher.current + 1)
            Keys.onTabPressed: switcher.current = (switcher.current + 1) % Math.max(1, switcher.results.length)
        }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, 8 * 44)
            clip: true
            model: switcher.results
            currentIndex: switcher.current
            boundsBehavior: Flickable.StopAtBounds
            highlightMoveDuration: 0
            ScrollBar.vertical: ScrollBar {}

            WheelScroll {
                flickable: list
            }

            delegate: ItemDelegate {
                id: item

                required property var modelData
                required property int index

                readonly property bool isCurrent: index === switcher.current

                width: ListView.view.width
                height: 44
                topPadding: 0
                bottomPadding: 0
                leftPadding: 8
                rightPadding: 8
                hoverEnabled: true
                onClicked: switcher.activate(index)
                onHoveredChanged: if (hovered) switcher.current = index

                background: Rectangle {
                    radius: 4
                    color: item.isCurrent ? Theme.highlight : "transparent"
                }

                contentItem: RowLayout {
                    spacing: Theme.paddingMedium

                    Avatar {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        url: item.modelData.avatar
                        name: item.modelData.name
                        avatarColor: item.modelData.color
                    }

                    Text {
                        Layout.fillWidth: true
                        text: item.modelData.name
                        color: item.isCurrent ? Theme.highlightedText : Theme.text
                        elide: Text.ElideRight
                        font.weight: item.modelData.unread > 0 ? Font.Bold : Font.Normal
                    }

                    Text {
                        visible: item.modelData.archived
                        text: qsTr("archived")
                        color: item.isCurrent ? Theme.highlightedText : Theme.buttonText
                        font.pointSize: Theme.fs(11)
                    }

                    Badge {
                        count: item.modelData.unread
                        color: item.isCurrent ? "white" : Theme.highlight
                        textColor: item.isCurrent ? Theme.highlight : "white"
                    }
                }
            }
        }

        Text {
            visible: switcher.results.length === 0
            Layout.alignment: Qt.AlignHCenter
            Layout.margins: 8
            text: qsTr("No chats found")
            color: Theme.buttonText
        }
    }
}
