// Injected into every frame of a webxdc app before its own scripts: removes WebRTC,
// which could otherwise reveal the user's IP address to other peers.
//
// A new same-origin frame (about:blank, srcdoc) is reachable as window[i] before this
// script runs in it, so every frame is also locked from its parent, right away: after
// each DOM insertion (hooked below) and, for frames the HTML parser creates, from a
// MutationObserver (which runs before the parser executes the next script).
// Built-ins are captured up front so the app can't hook into the locking.
(() => {
  const defineProperty = Object.defineProperty;
  const getOwnPropertyDescriptor = Object.getOwnPropertyDescriptor;
  const apply = Reflect.apply;
  const weakSetHas = WeakSet.prototype.has;
  const weakSetAdd = WeakSet.prototype.add;
  const observed = new WeakSet();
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
  // Methods and setters that can insert frames into a document.
  const hooks = [
    ["Node", ["appendChild", "insertBefore", "replaceChild"]],
    ["Element", ["append", "prepend", "replaceChildren", "before", "after", "replaceWith", "moveBefore",
      "insertAdjacentElement", "insertAdjacentHTML", "setHTMLUnsafe", "setHTML", "innerHTML", "outerHTML"]],
    ["CharacterData", ["before", "after", "replaceWith"]],
    ["DocumentType", ["before", "after", "replaceWith"]],
    ["Document", ["append", "prepend", "replaceChildren", "moveBefore", "write", "writeln", "execCommand"]],
    ["DocumentFragment", ["append", "prepend", "replaceChildren", "moveBefore"]],
    ["ShadowRoot", ["innerHTML", "setHTMLUnsafe", "setHTML"]],
    ["Range", ["insertNode", "surroundContents"]],
  ];

  const isLocked = (w) => {
    const d = getOwnPropertyDescriptor(w, "RTCPeerConnection");
    return !!d && !d.configurable && d.value === undefined;
  };

  // Every frame below `w` (also through cross-origin frames, whose own copy of this
  // script handles what this one can't reach).
  const sweep = (w) => {
    let n = 0;
    try {
      n = w.length;
    } catch (e) {
      return;
    }
    for (let i = 0; i < n; i++) {
      let child = null;
      try {
        child = w[i];
      } catch (e) {}
      if (!child) continue;
      try {
        guard(child);
      } catch (e) {}
      sweep(child);
    }
  };
  const sweepAll = () => sweep(top);

  const hook = (w, iface, prop) => {
    const type = w[iface];
    const proto = type && type.prototype;
    const d = proto && getOwnPropertyDescriptor(proto, prop);
    if (!d || !d.configurable) return;
    if (typeof d.value === "function") {
      const fn = d.value;
      d.value = function () {
        try {
          return apply(fn, this, arguments);
        } finally {
          sweepAll();
        }
      };
    } else if (d.set) {
      const set = d.set;
      d.set = function (v) {
        try {
          apply(set, this, [v]);
        } finally {
          sweepAll();
        }
      };
    } else {
      return;
    }
    defineProperty(proto, prop, d);
  };

  const observe = (w) => {
    const doc = w.document;
    if (!doc || apply(weakSetHas, observed, [doc])) return;
    apply(weakSetAdd, observed, [doc]);
    new w.MutationObserver(sweepAll).observe(doc, { __proto__: null, childList: true, subtree: true });
  };

  function guard(w) {
    if (isLocked(w)) {
      // Same window, new document (navigated from its initial about:blank).
      observe(w);
      return;
    }
    for (let i = 0; i < names.length; i++) {
      try {
        defineProperty(w, names[i], { __proto__: null, value: undefined, writable: false, configurable: false });
      } catch (e) {}
    }
    for (let i = 0; i < hooks.length; i++) {
      const props = hooks[i][1];
      for (let j = 0; j < props.length; j++) {
        try {
          hook(w, hooks[i][0], props[j]);
        } catch (e) {}
      }
    }
    // Frame elements: lock the frame's window when the app gets hold of it.
    const types = ["HTMLIFrameElement", "HTMLFrameElement", "HTMLObjectElement"];
    for (let i = 0; i < types.length; i++) {
      const type = w[types[i]];
      if (!type) continue;
      const proto = type.prototype;
      const win = getOwnPropertyDescriptor(proto, "contentWindow");
      if (win && win.get && win.configurable) {
        const get = win.get;
        defineProperty(proto, "contentWindow", {
          __proto__: null,
          configurable: false,
          enumerable: win.enumerable,
          get() {
            const cw = apply(get, this, []);
            if (cw) {
              try {
                guard(cw);
              } catch (e) {}
            }
            return cw;
          },
        });
      }
      const docDesc = getOwnPropertyDescriptor(proto, "contentDocument");
      if (docDesc && docDesc.get && docDesc.configurable) {
        const get = docDesc.get;
        defineProperty(proto, "contentDocument", {
          __proto__: null,
          configurable: false,
          enumerable: docDesc.enumerable,
          get() {
            const d = apply(get, this, []);
            if (d && d.defaultView) {
              try {
                guard(d.defaultView);
              } catch (e) {}
            }
            return d;
          },
        });
      }
    }
    observe(w);
  }

  guard(window);
  sweepAll();
})();
