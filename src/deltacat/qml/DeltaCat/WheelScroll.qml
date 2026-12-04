import QtQuick

// Replaces Qt Quick's default wheel scrolling with a fixed, animated step per notch.
// Touchpads keep their pixel-precise deltas.
WheelHandler {
    id: handler

    required property Flickable flickable
    // Follows the desktop "lines per wheel step" setting (default 3).
    property real pixelsPerNotch: Math.max(1, Qt.styleHints.wheelScrollLines) * 22

    signal scrollStarted
    signal scrolled

    target: null
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad

    property NumberAnimation animation: NumberAnimation {
        target: handler.flickable
        property: "contentY"
        duration: 160
        easing.type: Easing.OutCubic
        onFinished: handler.scrolled()
    }

    function clamp(y) {
        const f = flickable
        const minY = f.originY
        const maxY = Math.max(minY, f.originY + f.contentHeight - f.height)
        return Math.max(minY, Math.min(maxY, y))
    }

    onWheel: event => {
        event.accepted = true
        const f = flickable
        // Nothing to scroll if everything fits. (In a bottom-to-top timeline the resting
        // position then lies outside [originY, originY + contentHeight - height], so
        // clamping into that range would push the messages away from the bottom.)
        if (f.contentHeight <= f.height) {
            animation.stop()
            return
        }
        f.cancelFlick()
        scrollStarted()
        if (event.pixelDelta.y !== 0) {
            animation.stop()
            f.contentY = clamp(f.contentY - event.pixelDelta.y)
            scrolled()
            return
        }
        // Keep accumulating while an animation runs so fast wheel spins aren't lost.
        const base = animation.running ? animation.to : f.contentY
        const to = clamp(base - event.angleDelta.y / 120 * pixelsPerNotch)
        animation.stop()
        animation.from = f.contentY
        animation.to = to
        animation.start()
    }
}
