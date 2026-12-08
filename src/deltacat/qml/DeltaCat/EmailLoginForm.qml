import QtQuick
import QtQuick.Layouts

// Email address + password with expandable server settings ("Advanced"), like Delta Chat
// Desktop / Android. `params()` returns an EnteredLoginParam for add_or_update_transport.
ColumnLayout {
    id: form

    property bool busy: false
    property string submitText: qsTr("Login")
    property bool advancedOpen: false
    // Show the form's own submit button; dialogs can hide it and call submit() instead.
    property bool showSubmit: true
    // Editing an existing relay: the address can't be changed.
    property bool addrEditable: true
    readonly property bool canSubmit: !busy && addr.text.trim() !== "" && (password.text !== "" || !addrEditable)

    signal submitted(var params)

    spacing: 10

    function submit() {
        if (canSubmit)
            submitted(params())
    }

    function params() {
        const p = { addr: addr.text.trim(), password: password.text }
        if (advancedOpen) {
            imap.save(p)
            smtp.save(p)
            if (smtpPassword.text)
                p.smtpPassword = smtpPassword.text
            if (certChecks.currentValue !== "automatic")
                p.certificateChecks = certChecks.currentValue
        }
        return p
    }

    // Prefill from an EnteredLoginParam (e.g. from list_transports()).
    function load(p) {
        addr.text = p.addr || ""
        password.text = p.password || ""
        imap.load(p)
        smtp.load(p)
        smtpPassword.text = p.smtpPassword || ""
        certChecks.currentIndex = Math.max(0, certChecks.indexOfValue(p.certificateChecks || "automatic"))
        advancedOpen = true
    }

    function clearPassword() {
        password.text = ""
        smtpPassword.text = ""
    }

    // Server, port, login name and security of IMAP or SMTP.
    component ServerFields: ColumnLayout {
        id: fields

        property string key // "imap" or "smtp"
        property string title
        property string userPlaceholder

        function save(p) {
            const put = (name, value) => {
                if (value)
                    p[key + name] = value
            }
            put("Server", server.text.trim())
            put("User", user.text.trim())
            put("Port", port.text.trim() ? parseInt(port.text) : 0)
            put("Security", security.currentValue !== "automatic" ? security.currentValue : "")
        }

        function load(p) {
            server.text = p[key + "Server"] || ""
            port.text = p[key + "Port"] ? String(p[key + "Port"]) : ""
            user.text = p[key + "User"] || ""
            security.currentIndex = Math.max(0, security.indexOfValue(p[key + "Security"] || "automatic"))
        }

        Layout.fillWidth: true
        spacing: 10

        Text {
            Layout.topMargin: 4
            text: fields.title
            color: Theme.text
            font.pointSize: Theme.fontSize
            font.weight: Font.Bold
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            NTextField {
                id: server
                Layout.fillWidth: true
                label: qsTr("Server")
                placeholderText: fields.key + ".example.org"
            }

            NTextField {
                id: port
                Layout.preferredWidth: 90
                label: qsTr("Port")
                placeholderText: qsTr("auto")
                validator: IntValidator {
                    bottom: 1
                    top: 65535
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            NTextField {
                id: user
                Layout.fillWidth: true
                label: qsTr("Login name")
                placeholderText: fields.userPlaceholder
            }

            NCombo {
                id: security
                Layout.preferredWidth: 160
                Layout.alignment: Qt.AlignBottom
                model: [
                    { text: qsTr("Automatic"), value: "automatic" },
                    { text: "SSL/TLS", value: "ssl" },
                    { text: "STARTTLS", value: "starttls" },
                    { text: qsTr("Off (plain text)"), value: "plain" }
                ]
            }
        }
    }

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

    LinkText {
        text: (form.advancedOpen ? "▾ " : "▸ ") + qsTr("Advanced server settings")
        onClicked: form.advancedOpen = !form.advancedOpen
    }

    ColumnLayout {
        visible: form.advancedOpen
        enabled: !form.busy
        Layout.fillWidth: true
        spacing: 10

        HintText {
            text: qsTr("Leave fields empty to detect them automatically.")
        }

        ServerFields {
            id: imap
            key: "imap"
            title: qsTr("Incoming (IMAP)")
            userPlaceholder: qsTr("same as email address")
        }

        ServerFields {
            id: smtp
            key: "smtp"
            title: qsTr("Outgoing (SMTP)")
            userPlaceholder: qsTr("same as IMAP")
        }

        PasswordField {
            id: smtpPassword
            Layout.fillWidth: true
            label: qsTr("SMTP password")
            placeholderText: qsTr("same as IMAP")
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
            }
        }
    }

    NButton {
        visible: form.showSubmit
        text: form.submitText
        enabled: form.canSubmit
        onClicked: form.submit()
    }
}
