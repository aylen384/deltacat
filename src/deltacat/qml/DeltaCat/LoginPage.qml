import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Modeled after nheko's login page (logo, narrow centered form) with the options of
// Delta Chat Android: create a new profile, or bring an existing one.
Rectangle {
    id: page

    property int mode: 0 // 0 = new profile, 1 = existing profile
    readonly property var login: Backend.login

    // Scan or paste a code; the text is passed to the callback.
    signal scanRequested(var callback)

    // A link opened from outside while no profile is set up: prefill the link field.
    function openLink(url) {
        mode = 0
        newLink.text = url
    }

    color: Theme.window

    component SectionTitle: Text {
        Layout.fillWidth: true
        Layout.topMargin: 12
        color: Theme.highlight
        font.pointSize: Theme.fs(12)
        font.weight: Font.Bold
        font.capitalization: Font.AllUppercase
    }

    component Hint: Text {
        Layout.fillWidth: true
        color: Theme.buttonText
        font.pointSize: Theme.fs(12)
        wrapMode: Text.Wrap
    }

    // Link field with scan button and a line saying what the link will do.
    component LinkInput: ColumnLayout {
        id: linkInput

        property alias text: field.text
        property string placeholder
        readonly property var check: field.text.trim() ? Backend.checkLoginLink(field.text) : ({})
        signal submitted

        Layout.fillWidth: true
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            NTextField {
                id: field
                Layout.fillWidth: true
                placeholderText: linkInput.placeholder
                onAccepted: if (linkInput.check.ok) linkInput.submitted()
            }

            IconButton {
                iconName: "qr"
                tip: qsTr("Scan QR code")
                onClicked: page.scanRequested(text => field.text = text)
            }
        }

        Hint {
            visible: !!linkInput.check.text
            text: linkInput.check.text || ""
            color: linkInput.check.ok ? Theme.buttonText : Theme.red
        }
    }

    Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: Math.max(height, form.implicitHeight + 64)
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}

        WheelScroll {
            flickable: flick
        }

        ColumnLayout {
            id: form
            width: Math.min(440, parent.width - 48)
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.max(32, (parent.height - implicitHeight) / 2)
            spacing: 14
            enabled: !page.login.busy

            Image {
                Layout.alignment: Qt.AlignHCenter
                source: "deltacat.svg"
                Layout.preferredWidth: 88
                Layout.preferredHeight: 88
                sourceSize: Qt.size(176, 176)
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "DeltaCat"
                color: Theme.text
                font.pointSize: Theme.fs(26)
                font.weight: Font.DemiBold
            }

            TabBar {
                id: tabs
                Layout.fillWidth: true
                currentIndex: page.mode
                onCurrentIndexChanged: page.mode = currentIndex
                background: null

                Repeater {
                    model: [qsTr("New profile"), qsTr("I already have a profile")]

                    delegate: TabButton {
                        id: tab

                        required property string modelData

                        text: modelData

                        contentItem: Text {
                            text: tab.text
                            color: tab.checked ? Theme.highlight : Theme.buttonText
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
                                color: tab.checked ? Theme.highlight : Theme.separator
                            }
                        }

                        HoverHandler {
                            cursorShape: Qt.PointingHandCursor
                        }
                    }
                }
            }

            // ------------------------------------------------------------ New profile
            ColumnLayout {
                visible: page.mode === 0
                Layout.fillWidth: true
                spacing: 12

                NTextField {
                    id: nameField
                    Layout.fillWidth: true
                    label: qsTr("Your name")
                    placeholderText: qsTr("optional")
                }

                Hint {
                    text: relayRow.visible ? qsTr("Your profile is created on this chatmail relay. Enter its domain (e.g. nine.testrun.org) or a DCACCOUNT: link.")
                                           : qsTr("A new profile with a free chatmail address will be created on the fastest available relay.")
                }

                RowLayout {
                    id: relayRow
                    visible: false
                    Layout.fillWidth: true

                    NTextField {
                        id: relayField
                        Layout.fillWidth: true
                        label: qsTr("Relay")
                        placeholderText: "nine.testrun.org"
                        onAccepted: createButton.clicked()
                    }
                }

                Text {
                    text: relayRow.visible ? qsTr("Use the fastest relay instead") : qsTr("Choose a relay…")
                    color: Theme.highlight
                    font.pointSize: Theme.fs(12)

                    HoverHandler {
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        onTapped: {
                            relayRow.visible = !relayRow.visible
                            if (!relayRow.visible)
                                relayField.text = ""
                        }
                    }
                }

                NButton {
                    id: createButton
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 220
                    text: qsTr("Create profile")
                    enabled: !relayRow.visible || relayField.text.trim() !== ""
                    onClicked: Backend.createProfile(nameField.text, relayRow.visible ? relayField.text : "")
                }

                SectionTitle {
                    text: qsTr("Got an invite or profile link?")
                }

                Hint {
                    text: qsTr("Invite links create your profile and start the chat right away. Profile links (DCACCOUNT:/DCLOGIN:) set up the profile on that server.")
                }

                LinkInput {
                    id: newLink
                    placeholder: "https://i.delta.chat/… / DCACCOUNT:…"
                    onSubmitted: newLinkButton.clicked()
                }

                NButton {
                    id: newLinkButton
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 220
                    text: qsTr("Continue")
                    enabled: !!newLink.check.ok
                    onClicked: Backend.loginWithLink(newLink.text, nameField.text)
                }
            }

            // ------------------------------------------------------------ Existing profile
            ColumnLayout {
                visible: page.mode === 1
                Layout.fillWidth: true
                spacing: 12

                SectionTitle {
                    text: qsTr("Add as second device")
                }

                Hint {
                    text: qsTr("On your other device open Settings → Add second device, then scan the code shown there (or paste it). Both devices need to be on the same network.")
                }

                LinkInput {
                    id: secondLink
                    placeholder: "DCBACKUP…"
                    onSubmitted: secondButton.clicked()
                }

                NButton {
                    id: secondButton
                    text: qsTr("Add as second device")
                    enabled: secondLink.check.kind === "backup2"
                    onClicked: Backend.loginWithLink(secondLink.text, "")
                }

                SectionTitle {
                    text: qsTr("Restore from backup")
                }

                Hint {
                    text: qsTr("Import a backup file exported by Delta Chat (Settings → Backup).")
                }

                NButton {
                    text: qsTr("Choose backup file…")
                    primary: false
                    onClicked: backupDialog.open()
                }

                SectionTitle {
                    text: qsTr("Log in with email")
                }

                EmailLoginForm {
                    objectName: "loginEmailForm"
                    Layout.fillWidth: true
                    busy: !!page.login.busy
                    onSubmitted: params => {
                        Backend.loginWithParams(params)
                        clearPassword()
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                visible: page.login.error !== ""
                text: page.login.error
                color: Theme.red
                wrapMode: Text.Wrap
                font.pointSize: Theme.fontSize
            }

            NButton {
                Layout.alignment: Qt.AlignHCenter
                visible: Backend.accounts.count > 1
                primary: false
                text: qsTr("Cancel")
                onClicked: Backend.cancelLogin()
            }
        }
    }

    // Outside the form layout: as a layout child it would add an extra spacing gap.
    NFileDialog {
        id: backupDialog
        title: qsTr("Choose a Delta Chat backup")
        nameFilters: [qsTr("Delta Chat backups (*.tar)"), qsTr("All files (*)")]
        onAccepted: urls => Backend.importBackup(urls[0])
    }

    // Progress overlay
    Rectangle {
        anchors.fill: parent
        visible: page.login.busy
        color: Qt.alpha(Theme.window, 0.92)

        TapHandler {}

        Column {
            anchors.centerIn: parent
            width: Math.min(360, parent.width - 48)
            spacing: Theme.paddingLarge

            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                running: page.login.busy
            }

            ProgressBar {
                id: progress
                width: parent.width
                from: 0
                to: 1000
                value: page.login.progress
                background: Rectangle {
                    implicitHeight: 4
                    color: Theme.separator
                    radius: 2
                }
                contentItem: Item {
                    Rectangle {
                        width: progress.visualPosition * parent.width
                        height: parent.height
                        radius: 2
                        color: Theme.highlight
                    }
                }
            }

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: page.login.status
                color: Theme.text
                font.pointSize: Theme.fontSize
            }

            NButton {
                anchors.horizontalCenter: parent.horizontalCenter
                primary: false
                text: qsTr("Cancel")
                onClicked: Backend.cancelLogin()
            }
        }
    }
}
