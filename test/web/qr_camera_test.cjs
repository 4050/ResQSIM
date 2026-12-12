const vm = require("node:vm"), fs = require("node:fs"), assert = require("node:assert/strict");

const test = async () => {
    let stopped = 0, resolveMedia, media;
    const stream = {
        getTracks: () => [ {
            stop() {
                stopped++;
            }
        } ]
    };
    const ctx = {
        getImageData: () => ({
            data: []
        }),
        drawImage() {}
    };
    const document = {
        addEventListener() {},
        removeEventListener() {},
        body: {
            append() {}
        },
        createElement() {
            return {
                style: {},
                append() {},
                showModal() {},
                remove() {},
                getContext: () => ctx,
                videoWidth: 640,
                videoHeight: 480,
                readyState: 3,
                play: async () => {}
            };
        }
    };
    const window = {
        addEventListener() {},
        removeEventListener() {},
        jsQR: () => ({
            data: "test"
        })
    };
    const navigator = {
        mediaDevices: {
            getUserMedia: () => media
        }
    };
    vm.runInNewContext(fs.readFileSync("web/qr.js", "utf8"), {
        document: document,
        navigator: navigator,
        window: window,
        setTimeout: setTimeout,
        clearTimeout: clearTimeout
    });
    const qr = window.resqQr;
    media = Promise.reject(Error("denied"));
    assert.equal(await qr.scan("", ""), "!camera");
    media = Promise.resolve(stream);
    assert.equal(await qr.scan("", ""), "test");
    assert.equal(stopped, 1);
    media = new Promise((r => resolveMedia = r));
    const result = qr.scan("", "");
    qr.stop();
    resolveMedia(stream);
    assert.equal(await result, "");
    await Promise.resolve();
    assert.equal(stopped, 2);
    console.log("PASS: refused camera, decode cleanup and late permission cleanup");
};

test();