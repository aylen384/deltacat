// Injected into every frame of a webxdc app before its own scripts: removes WebRTC,
// which could otherwise reveal the user's IP address to other peers.
(() => {
  const names = [
    "RTCPeerConnection",
    "webkitRTCPeerConnection",
    "RTCDataChannel",
    "RTCIceCandidate",
    "RTCSessionDescription",
    "RTCRtpSender",
    "RTCRtpReceiver",
    "RTCRtpTransceiver",
    "RTCDtlsTransport",
    "RTCIceTransport",
    "RTCSctpTransport",
    "RTCCertificate",
    "RTCDTMFSender",
    "RTCPeerConnectionIceEvent",
    "RTCPeerConnectionIceErrorEvent",
    "RTCTrackEvent",
    "RTCDataChannelEvent",
  ];
  const lock = (w) => {
    for (const name of names) {
      try {
        Object.defineProperty(w, name, { value: undefined, writable: false, configurable: false });
      } catch (e) {}
    }
  };
  lock(window);
  // Frames the app creates get the same treatment as soon as it touches them.
  for (const type of [window.HTMLIFrameElement, window.HTMLFrameElement, window.HTMLObjectElement]) {
    if (!type) continue;
    const desc = Object.getOwnPropertyDescriptor(type.prototype, "contentWindow");
    if (!desc || !desc.get) continue;
    Object.defineProperty(type.prototype, "contentWindow", {
      configurable: false,
      enumerable: desc.enumerable,
      get() {
        const w = desc.get.call(this);
        if (w) lock(w);
        return w;
      },
    });
    const docDesc = Object.getOwnPropertyDescriptor(type.prototype, "contentDocument");
    if (docDesc && docDesc.get) {
      Object.defineProperty(type.prototype, "contentDocument", {
        configurable: false,
        enumerable: docDesc.enumerable,
        get() {
          const d = docDesc.get.call(this);
          if (d && d.defaultView) lock(d.defaultView);
          return d;
        },
      });
    }
  }
})();
