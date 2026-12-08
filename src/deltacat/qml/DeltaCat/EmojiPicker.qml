import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Popup {
    id: picker

    property var callback: null
    property bool showQuick: true
    property int category: 0
    property string query: ""
    property var index: null // [{e, n}], built on first open
    readonly property var results: {
        const q = query.trim().toLowerCase()
        if (!q || !index)
            return []
        const words = q.split(/\s+/)
        return index.filter(it => words.every(w => it.n.indexOf(w) >= 0)).map(it => it.e)
    }

    function buildIndex() {
        if (index)
            return
        const all = [...new Set([].concat(...Emojis.categories.map(c => c.emojis)))]
        const names = Backend.emojiNames(all)
        index = all.map((e, i) => ({ e: e, n: names[i] }))
    }

    parent: Overlay.overlay
    width: 352
    height: showQuick ? 444 : 400
    padding: 8
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    function openFor(item, cb, quick) {
        callback = cb
        showQuick = quick
        const p = item.mapToItem(parent, 0, 0)
        x = Math.max(8, Math.min(p.x + item.width - width, parent.width - width - 8))
        y = p.y - height - 4 >= 8 ? p.y - height - 4 : Math.min(p.y + item.height + 4, parent.height - height - 8)
        buildIndex()
        searchField.text = ""
        open()
        searchField.forceActiveFocus()
    }

    function pick(emoji) {
        const cb = callback
        close()
        if (cb)
            cb(emoji)
    }

    background: Rectangle {
        color: Theme.window
        border.color: Theme.separator
        radius: 6
    }

    component EmojiButton: AbstractButton {
        id: button

        property int emojiSize: 22
        property int radius: 4
        property bool selected: false

        hoverEnabled: true

        background: Rectangle {
            radius: button.radius
            color: button.hovered ? Theme.hover : "transparent"

            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 2
                visible: button.selected
                color: Theme.highlight
            }
        }

        contentItem: Text {
            text: button.text
            font.pointSize: Theme.fs(button.emojiSize)
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }

    contentItem: ColumnLayout {
        spacing: 6

        NTextField {
            id: searchField
            Layout.fillWidth: true
            placeholderText: qsTr("Search emoji…")
            onTextChanged: picker.query = text
            onAccepted: {
                if (picker.results.length > 0)
                    picker.pick(picker.results[0])
            }
        }

        Row {
            visible: picker.showQuick && picker.query === ""
            Layout.alignment: Qt.AlignHCenter
            spacing: 2

            Repeater {
                model: Emojis.quickReactions

                delegate: EmojiButton {
                    required property string modelData

                    width: 40
                    height: 40
                    radius: 20
                    emojiSize: 24
                    text: modelData
                    onClicked: picker.pick(modelData)
                }
            }
        }

        Rectangle {
            visible: picker.showQuick && picker.query === ""
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.separator
        }

        Row {
            visible: picker.query === ""
            Layout.alignment: Qt.AlignHCenter
            spacing: 2

            Repeater {
                model: Emojis.categories

                delegate: EmojiButton {
                    required property var modelData
                    required property int index

                    width: 40
                    height: 34
                    emojiSize: 18
                    selected: picker.category === index
                    text: modelData.emojis[0]
                    onClicked: picker.category = index

                    ToolTip.visible: hovered
                    ToolTip.text: modelData.name
                    ToolTip.delay: 500
                }
            }
        }

        GridView {
            id: grid
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            cellWidth: Math.floor(width / 8)
            cellHeight: 40
            model: picker.query !== "" ? picker.results : Emojis.categories[picker.category].emojis
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}

            WheelScroll {
                flickable: grid
            }

            delegate: EmojiButton {
                required property string modelData

                width: grid.cellWidth
                height: grid.cellHeight
                text: modelData
                onClicked: picker.pick(modelData)
            }

            Text {
                anchors.centerIn: parent
                visible: picker.query !== "" && picker.results.length === 0
                text: qsTr("No emoji found")
                color: Theme.buttonText
            }
        }
    }
}
