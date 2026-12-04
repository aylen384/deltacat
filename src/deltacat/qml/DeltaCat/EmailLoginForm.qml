import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Email address + password, with expandable server settings like Delta Chat Desktop /
// Android ("Advanced"). `params()` returns an EnteredLoginParam for add_or_update_transport.
ColumnLayout {
    id: form

    property bool busy: false
    property string submitText: qsTr("Login")
    property bool advancedOpen: false
    // Show the form's own submit button; dialogs can hide it and call submit() instead.
    property bool showSubmit: true
    readonly property bool canSubmit: !busy && addr.text.trim() !== "" && (password.text !== "" || !addrEditable)

    function submit() {
        if (canSubmit)
            submitted(params())
    }

    // Editing an existing relay: the address can't be changed.
    property bool addrEditable: true

    signal submitted(var params)

    spacing: 10

    function params() {
        const p = { addr: addr.text.trim(), password: password.text }
        const put = (key, value) => {
            if (value !== "" && value !== undefined && value !== null)
                p[key] = value
        }
        if (advancedOpen) {
            put("imapServer", imapServer.text.trim())
            put("imapUser", imapUser.text.trim())
            put("smtpServer", smtpServer.text.trim())
            put("smtpUser", smtpUser.text.trim())
            put("smtpPassword", smtpPassword.text)
            if (imapPort.text.trim())
                p.imapPort = parseInt(imapPort.text)
            if (smtpPort.text.trim())
                p.smtpPort = parseInt(smtpPort.text)
            if (imapSecurity.currentValue !== "automatic")
                p.imapSecurity = imapSecurity.currentValue
            if (smtpSecurity.currentValue !== "automatic")
                p.smtpSecurity = smtpSecurity.currentValue
            if (certChecks.currentValue !== "automatic")
                p.certificateChecks = certChecks.currentValue
        }
        return p
    }

    // Prefill from an EnteredLoginParam (e.g. from list_transports()).
    function load(p) {
        addr.text = p.addr || ""
        password.text = p.password || ""
        imapServer.text = p.imapServer || ""
        imapPort.text = p.imapPort ? String(p.imapPort) : ""
        imapUser.text = p.imapUser || ""
        smtpServer.text = p.smtpServer || ""
        smtpPort.text = p.smtpPort ? String(p.smtpPort) : ""
        smtpUser.text = p.smtpUser || ""
        smtpPassword.text = p.smtpPassword || ""
        imapSecurity.currentIndex = Math.max(0, imapSecurity.indexOfValue(p.imapSecurity || "automatic"))
        smtpSecurity.currentIndex = Math.max(0, smtpSecurity.indexOfValue(p.smtpSecurity || "automatic"))
        certChecks.currentIndex = Math.max(0, certChecks.indexOfValue(p.certificateChecks || "automatic"))
        advancedOpen = true
    }

    function clearPassword() {
        password.text = ""
        smtpPassword.text = ""
    }

    readonly property var securityOptions: [
        { text: qsTr("Automatic"), value: "automatic" },
        { text: "SSL/TLS", value: "ssl" },
        { text: "STARTTLS", value: "starttls" },
        { text: qsTr("Off (plain text)"), value: "plain" }
    ]

    NTextField {
        id: addr
        Layout.fillWidth: true
        label: qsTr("Email address")
        placeholderText: "alice@example.org"
        enabled: !form.busy && form.addrEditable
        inputMethodHints: Qt.ImhEmailCharactersOnly
    }

    PasswordField {
        id: password
        Layout.fillWidth: true
        label: qsTr("Password")
        enabled: !form.busy
        onAccepted: form.submit()
    }

    Text {
        text: (form.advancedOpen ? "▾ " : "▸ ") + qsTr("Advanced server settings")
        color: Theme.highlight
        font.pointSize: Theme.fs(12)

        HoverHandler {
            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            onTapped: form.advancedOpen = !form.advancedOpen
        }
    }

    ColumnLayout {
        visible: form.advancedOpen
        Layout.fillWidth: true
        spacing: 10

        Text {
            Layout.fillWidth: true
            text: qsTr("Leave fields empty to detect them automatically.")
            color: Theme.buttonText
            font.pointSize: Theme.fs(12)
            wrapMode: Text.Wrap
        }

        Text {
            Layout.topMargin: 4
            text: qsTr("Incoming (IMAP)")
            color: Theme.text
            font.pointSize: Theme.fontSize
            font.weight: Font.Bold
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            NTextField {
                id: imapServer
                Layout.fillWidth: true
                label: qsTr("Server")
                placeholderText: "imap.example.org"
                enabled: !form.busy
            }

            NTextField {
                id: imapPort
                Layout.preferredWidth: 90
                label: qsTr("Port")
                placeholderText: qsTr("auto")
                validator: IntValidator {
                    bottom: 1
                    top: 65535
                }
                enabled: !form.busy
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            NTextField {
                id: imapUser
                Layout.fillWidth: true
                label: qsTr("Login name")
                placeholderText: qsTr("same as email address")
                enabled: !form.busy
            }

            NCombo {
                id: imapSecurity
                Layout.preferredWidth: 160
                Layout.alignment: Qt.AlignBottom
                model: form.securityOptions
                enabled: !form.busy
            }
        }

        Text {
            Layout.topMargin: 4
            text: qsTr("Outgoing (SMTP)")
            color: Theme.text
            font.pointSize: Theme.fontSize
            font.weight: Font.Bold
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            NTextField {
                id: smtpServer
                Layout.fillWidth: true
                label: qsTr("Server")
                placeholderText: "smtp.example.org"
                enabled: !form.busy
            }

            NTextField {
                id: smtpPort
                Layout.preferredWidth: 90
                label: qsTr("Port")
                placeholderText: qsTr("auto")
                validator: IntValidator {
                    bottom: 1
                    top: 65535
                }
                enabled: !form.busy
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            NTextField {
                id: smtpUser
                Layout.fillWidth: true
                label: qsTr("Login name")
                placeholderText: qsTr("same as IMAP")
                enabled: !form.busy
            }

            NCombo {
                id: smtpSecurity
                Layout.preferredWidth: 160
                Layout.alignment: Qt.AlignBottom
                model: form.securityOptions
                enabled: !form.busy
            }
        }

        PasswordField {
            id: smtpPassword
            Layout.fillWidth: true
            label: qsTr("SMTP password")
            placeholderText: qsTr("same as IMAP")
            enabled: !form.busy
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.fillWidth: true
                text: qsTr("Certificate checks")
                color: Theme.text
                font.pointSize: Theme.fontSize
            }

            NCombo {
                id: certChecks
                Layout.preferredWidth: 220
                model: [
                    { text: qsTr("Automatic"), value: "automatic" },
                    { text: qsTr("Strict"), value: "strict" },
                    { text: qsTr("Accept invalid certificates"), value: "acceptInvalidCertificates" }
                ]
                enabled: !form.busy
            }
        }
    }

    NButton {
        id: submitButton
        visible: form.showSubmit
        text: form.submitText
        enabled: form.canSubmit
        onClicked: form.submit()
    }
}
