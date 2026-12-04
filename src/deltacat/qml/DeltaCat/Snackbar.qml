import QtQuick
import QtQuick.Controls

Popup {
    id: snackbar

    parent: Overlay.overlay
    x: (parent.width - width) / 2
    y: parent.height - height - 80
    width: Math.min(label.implicitWidth + 40, parent.width - 40)
    padding: 12
    closePolicy: Popup.NoAutoClose

    function show(text) {
        label.text = text
        open()
        timer.restart()
    }

    Timer {
        id: timer
        interval: 4000
        onTriggered: snackbar.close()
    }

    background: Rectangle {
        color: Theme.dark ? "#e2e4e9" : "#323232"
        radius: height / 2
    }

    contentItem: Text {
        id: label
        color: Theme.dark ? "#202228" : "white"
        wrapMode: Text.Wrap
        horizontalAlignment: Text.AlignHCenter
    }

    enter: Transition {
        NumberAnimation {
            property: "opacity"
            from: 0
            to: 1
            duration: 150
        }
    }
    exit: Transition {
        NumberAnimation {
            property: "opacity"
            from: 1
            to: 0
            duration: 300
        }
    }
}
