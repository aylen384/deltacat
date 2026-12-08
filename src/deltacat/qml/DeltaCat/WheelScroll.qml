import QtQuick

// Wheel scrolling with a fixed, animated step per notch; touchpads keep pixel deltas.
WheelHandler {
    id: handler

    required property Flickable flickable
    // Desktop "lines per wheel step" setting (default 3).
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
        return Math.max(f.originY, Math.min(f.originY + f.contentHeight - f.height, y))
    }

    onWheel: event => {
        event.accepted = true
        const f = flickable
        // Nothing to scroll if everything fits (clamping would then push a bottom-to-top
        // timeline away from its resting position).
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
        // Accumulate while animating so fast wheel spins aren't lost.
        const base = animation.running ? animation.to : f.contentY
        const to = clamp(base - event.angleDelta.y / 120 * pixelsPerNotch)
        animation.stop()
        animation.from = f.contentY
        animation.to = to
        animation.start()
    }
}
