// window.webxdc for DeltaCat (https://webxdc.org/docs/spec/).
// Served as webxdc.js after qwebchannel.js; talks to Python through the "dc" channel object.
(() => {
  const config = /*CONFIG*/null;

  const ready = new Promise((resolve) => {
    const start = () => new QWebChannel(qt.webChannelTransport, (channel) => resolve(channel.objects.dc));
    if (window.qt && qt.webChannelTransport) start();
    else {
      const timer = setInterval(() => {
        if (window.qt && qt.webChannelTransport) {
          clearInterval(timer);
          start();
        }
      }, 10);
    }
  });

  const call = (name, ...args) => ready.then((dc) => new Promise((resolve) => dc[name](...args, resolve)));

  const toBase64 = (bytes) => {
    let s = "";
    for (let i = 0; i < bytes.length; i += 0x8000) s += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000));
    return btoa(s);
  };
  const fromBase64 = (b64) => Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));

  // Status updates
  let listener = null;
  let serial = 0;
  let running = null;
  let again = false;

  function fetchUpdates() {
    if (running) {
      again = true;
      return running;
    }
    running = (async () => {
      try {
        do {
          again = false;
          const updates = JSON.parse((await call("getUpdates", serial)) || "[]");
          for (const update of updates) {
            serial = Math.max(serial, update.serial);
            if (listener) {
              try {
                listener(update);
              } catch (e) {
                console.error(e);
              }
            }
          }
        } while (again);
      } finally {
        running = null;
      }
    })();
    return running;
  }

  // importFiles() requests waiting for the file dialog
  let importId = 0;
  const imports = new Map();

  // The joined realtime channel
  let channel = null;

  ready.then((dc) => {
    dc.updatesAvailable.connect(() => {
      if (listener) fetchUpdates();
    });
    dc.realtimeData.connect((data) => {
      if (channel && channel.listener) {
        try {
          channel.listener(fromBase64(data));
        } catch (e) {
          console.error(e);
        }
      }
    });
    dc.filesImported.connect((id, json) => {
      const done = imports.get(id);
      imports.delete(id);
      if (done) done(json);
    });
  });

  window.webxdc = {
    selfAddr: config.selfAddr,
    selfName: config.selfName,
    sendUpdateInterval: config.sendUpdateInterval,
    sendUpdateMaxSize: config.sendUpdateMaxSize,

    setUpdateListener(cb, lastSerial = 0) {
      listener = cb;
      serial = lastSerial || 0;
      return fetchUpdates();
    },

    // Deprecated, but still used by older apps.
    getAllUpdates() {
      return call("getUpdates", 0).then((json) => JSON.parse(json || "[]"));
    },

    sendUpdate(update, descr) {
      call("sendUpdate", JSON.stringify(update), descr || "").then((error) => {
        if (error) console.error("webxdc.sendUpdate: " + error);
      });
    },

    async sendToChat(message) {
      if (!message || (!message.file && !message.text)) throw new Error("sendToChat() needs a file or text");
      let file = null;
      if (message.file) {
        const f = message.file;
        if (!f.name) throw new Error("sendToChat(): file.name is missing");
        let data;
        if (f.blob instanceof Blob) data = toBase64(new Uint8Array(await f.blob.arrayBuffer()));
        else if (typeof f.base64 === "string") data = f.base64;
        else if (typeof f.plainText === "string") data = toBase64(new TextEncoder().encode(f.plainText));
        else throw new Error("sendToChat(): the file needs blob, base64 or plainText");
        file = { name: f.name, data };
      }
      const error = await call("sendToChat", JSON.stringify({ text: message.text || "", file }));
      if (error) throw new Error(error);
    },

    importFiles(filter = {}) {
      const id = ++importId;
      return new Promise((resolve) => {
        imports.set(id, (json) =>
          resolve(JSON.parse(json || "[]").map((f) => new File([fromBase64(f.data)], f.name, { type: f.type }))),
        );
        call("importFiles", id, JSON.stringify(filter || {}));
      });
    },

    joinRealtimeChannel() {
      if (channel) throw new Error("The realtime channel is already joined");
      const ch = {
        listener: null,
        setListener(cb) {
          this.listener = cb;
        },
        send(data) {
          if (!(data instanceof Uint8Array)) throw new Error("Realtime data must be a Uint8Array");
          if (channel !== ch) throw new Error("The realtime channel was left");
          call("sendRealtime", toBase64(data));
        },
        leave() {
          if (channel === ch) {
            channel = null;
            call("leaveRealtime");
          }
        },
      };
      channel = ch;
      call("joinRealtime");
      return ch;
    },
  };
})();
