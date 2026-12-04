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
        const seen = {}
        const all = []
        for (const c of Emojis.categories)
            for (const e of c.emojis)
                if (!seen[e]) {
                    seen[e] = true
                    all.push(e)
                }
        const names = Backend.emojiNames(all)
        index = all.map((e, i) => ({ e: e, n: names[i] }))
    }

    parent: Overlay.overlay
    width: 352
    height: showQuick ? 444 : 400
    padding: 8
    modal: false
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

                delegate: AbstractButton {
                    id: quickButton

                    required property string modelData

                    width: 40
                    height: 40
                    hoverEnabled: true
                    onClicked: picker.pick(modelData)

                    background: Rectangle {
                        radius: 20
                        color: quickButton.hovered ? Theme.hover : "transparent"
                    }

                    contentItem: Text {
                        text: quickButton.modelData
                        font.pointSize: Theme.fs(24)
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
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

                delegate: AbstractButton {
                    id: catButton

                    required property var modelData
                    required property int index

                    width: 40
                    height: 34
                    hoverEnabled: true
                    onClicked: picker.category = index

                    background: Rectangle {
                        color: catButton.hovered ? Theme.hover : "transparent"
                        radius: 4

                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: 2
                            visible: picker.category === catButton.index
                            color: Theme.highlight
                        }
                    }

                    contentItem: Text {
                        text: catButton.modelData.emojis[0]
                        font.pointSize: Theme.fs(18)
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }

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

            delegate: AbstractButton {
                id: emojiButton

                required property string modelData

                width: grid.cellWidth
                height: grid.cellHeight
                hoverEnabled: true
                onClicked: picker.pick(modelData)

                background: Rectangle {
                    radius: 4
                    color: emojiButton.hovered ? Theme.hover : "transparent"
                }

                contentItem: Text {
                    text: emojiButton.modelData
                    font.pointSize: Theme.fs(22)
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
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
