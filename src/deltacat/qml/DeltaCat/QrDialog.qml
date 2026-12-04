import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtMultimedia
import DeltaCat.Native

// Like the Android app's QR screen: show your own invite code, or scan / paste one.
Popup {
    id: dialog

    property int tab: 0
    property var invite: ({})
    property var result: null // checkQr() of a scanned/entered code
    property string error
    // Pick mode (login page): only scan/paste, then hand the text to pickCallback.
    property bool pickOnly: false
    property var pickCallback: null
    // Opened for a link from outside (command line / browser): no camera.
    property bool linkMode: false

    readonly property bool canScan: scanner.available && scanner.cameraAllowed && devices.videoInputs.length > 0

    function show(t) {
        linkMode = false
        tab = t || 0
        open()
    }

    // Show what a link does and offer the action (like after scanning it).
    function openLink(text) {
        linkMode = true
        pickOnly = false
        tab = 1
        open()
        handle(text)
    }

    function handle(text) {
        if (pickOnly) {
            const cb = pickCallback
            close()
            if (cb && text.trim())
                cb(text.trim())
            return
        }
        error = ""
        const info = Backend.checkQr(text)
        if (!info.kind)
            return
        result = info
    }

    function apply() {
        const info = result
        if (info.kind === "url") {
            Qt.openUrlExternally(info.text)
            close()
            return
        }
        const err = Backend.applyQr(info.data)
        if (err)
            error = err
        else
            close()
    }

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(440, parent.width - 32)
    // Tall for the camera view, compact for the confirmation step.
    height: result !== null ? Math.min(implicitHeight, parent.height - 32) : Math.min(600, parent.height - 32)
    modal: true
    focus: true
    padding: 20

    onOpened: {
        contentItem.forceActiveFocus()
        result = null
        error = ""
        linkField.text = ""
        if (!pickOnly)
            invite = Backend.myInvite()
    }
    onClosed: result = null

    background: Rectangle {
        color: Theme.window
        radius: 6
        border.color: Theme.separator
    }

    Overlay.modal: Rectangle {
        color: Qt.rgba(0, 0, 0, 0.5)
    }

    MediaDevices {
        id: devices
    }

    QrScanner {
        id: scanner
        videoSink: viewfinder.videoSink
        active: camera.active
        onFound: text => dialog.handle(text)
    }

    CaptureSession {
        camera: Camera {
            id: camera
            active: dialog.opened && dialog.tab === 1 && dialog.result === null && dialog.canScan && !dialog.linkMode
        }
        videoOutput: viewfinder
    }

    contentItem: ColumnLayout {
        spacing: 12

        TabBar {
            id: tabs
            Layout.fillWidth: true
            visible: dialog.result === null && !dialog.pickOnly
            currentIndex: dialog.tab
            onCurrentIndexChanged: dialog.tab = currentIndex
            background: null

            Repeater {
                model: [qsTr("My QR code"), qsTr("Scan")]

                delegate: TabButton {
                    id: tabButton

                    required property string modelData

                    text: modelData

                    contentItem: Text {
                        text: tabButton.text
                        color: tabButton.checked ? Theme.highlight : Theme.buttonText
                        font.pointSize: Theme.fontSize
                        font.weight: Font.DemiBold
                        horizontalAlignment: Text.AlignHCenter
                    }

                    background: Rectangle {
                        color: "transparent"

                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: 2
                            color: tabButton.checked ? Theme.highlight : Theme.separator
                        }
                    }

                    HoverHandler {
                        cursorShape: Qt.PointingHandCursor
                    }
                }
            }
        }

        Text {
            visible: dialog.pickOnly
            text: qsTr("Scan a code")
            color: Theme.text
            font.pointSize: Theme.fs(18)
            font.weight: Font.Bold
        }

        // ---------------------------------------------------------------- My QR code
        ColumnLayout {
            visible: dialog.result === null && dialog.tab === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 12

            Text {
                Layout.fillWidth: true
                text: qsTr("Anyone who scans this code can start an end-to-end encrypted chat with you.")
                color: Theme.buttonText
                font.pointSize: Theme.fs(12)
                wrapMode: Text.Wrap
            }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                // The image picks a size near the requested one so its modules are whole pixels.
                Layout.preferredWidth: qrImage.implicitWidth + 28
                Layout.preferredHeight: qrImage.implicitHeight + 28
                color: "white"
                radius: 6

                Image {
                    id: qrImage
                    anchors.centerIn: parent
                    source: dialog.invite.qrImage || ""
                    sourceSize: Qt.size(232, 232)
                    smooth: false
                }
            }

            Item {
                Layout.fillHeight: true
            }

            RowLayout {
                Layout.alignment: Qt.AlignRight
                spacing: 8

                NButton {
                    text: qsTr("Copy link")
                    primary: false
                    onClicked: {
                        Backend.copyText(dialog.invite.link || "")
                        Backend.showNotice(qsTr("Invite link copied to clipboard"))
                    }
                }

                NButton {
                    text: qsTr("Close")
                    onClicked: dialog.close()
                }
            }
        }

        // ---------------------------------------------------------------- Scan
        ColumnLayout {
            visible: dialog.result === null && dialog.tab === 1
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 160
                radius: 6
                color: "black"
                clip: true

                VideoOutput {
                    id: viewfinder
                    anchors.fill: parent
                    fillMode: VideoOutput.PreserveAspectCrop
                    visible: camera.active
                }

                // Viewfinder frame
                Rectangle {
                    visible: camera.active
                    anchors.centerIn: parent
                    width: Math.min(parent.width, parent.height) * 0.7
                    height: width
                    color: "transparent"
                    border.color: Qt.alpha("white", 0.8)
                    border.width: 2
                    radius: 8
                }

                Text {
                    anchors.centerIn: parent
                    width: parent.width - 40
                    visible: !camera.active
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    color: "#caccd1"
                    font.pointSize: Theme.fs(12)
                    text: !scanner.available ? qsTr("Scanning needs the zxing-cpp Python module.\nInstall it with: pip install --user zxing-cpp")
                        : !scanner.cameraAllowed || devices.videoInputs.length === 0 ? qsTr("No camera found.")
                        : camera.errorString || qsTr("Starting camera…")
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                NTextField {
                    id: linkField
                    Layout.fillWidth: true
                    placeholderText: dialog.pickOnly ? qsTr("Or paste the link…") : qsTr("Or paste an invite link…")
                    onAccepted: if (text.trim()) dialog.handle(text)
                }

                NButton {
                    text: qsTr("Go")
                    enabled: linkField.text.trim() !== ""
                    onClicked: dialog.handle(linkField.text)
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                NButton {
                    text: qsTr("Paste")
                    primary: false
                    onClicked: {
                        const t = Backend.clipboardText()
                        if (t.trim())
                            dialog.handle(t)
                        else
                            Backend.showNotice(qsTr("The clipboard is empty"))
                    }
                }

                NButton {
                    text: qsTr("Scan image…")
                    primary: false
                    enabled: scanner.available
                    onClicked: imageDialog.open()
                }

                Item {
                    Layout.fillWidth: true
                }

                NButton {
                    text: qsTr("Close")
                    onClicked: dialog.close()
                }
            }
        }

        // ---------------------------------------------------------------- Result
        ColumnLayout {
            visible: dialog.result !== null
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 12

            Text {
                Layout.fillWidth: true
                text: dialog.result ? dialog.result.title : ""
                color: Theme.text
                font.pointSize: Theme.fs(18)
                font.weight: Font.Bold
                wrapMode: Text.Wrap
            }

            TextEdit {
                Layout.fillWidth: true
                visible: text !== ""
                text: dialog.result ? dialog.result.text : ""
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.Wrap
                color: Theme.buttonText
                selectionColor: Theme.highlight
                font.pointSize: Theme.fontSize
            }

            Text {
                Layout.fillWidth: true
                visible: dialog.error !== ""
                text: dialog.error
                color: Theme.red
                wrapMode: Text.Wrap
                font.pointSize: Theme.fontSize
            }

            Item {
                Layout.fillHeight: true
            }

            RowLayout {
                Layout.alignment: Qt.AlignRight
                spacing: 8

                NButton {
                    text: dialog.linkMode ? qsTr("Cancel") : qsTr("Back")
                    primary: false
                    onClicked: {
                        if (dialog.linkMode) {
                            dialog.close()
                            return
                        }
                        dialog.result = null
                        dialog.error = ""
                    }
                }

                NButton {
                    visible: !!(dialog.result && dialog.result.action)
                    text: dialog.result ? dialog.result.action : ""
                    onClicked: dialog.apply()
                }
            }
        }
    }

    NFileDialog {
        id: imageDialog
        title: qsTr("Choose an image with a QR code")
        nameFilters: [qsTr("Images (*.png *.jpg *.jpeg *.webp *.gif *.bmp)")]
        onAccepted: urls => {
            const text = scanner.decodeFile(urls[0])
            if (text)
                dialog.handle(text)
            else
                Backend.showNotice(qsTr("No QR code found in this image"))
        }
    }
}
