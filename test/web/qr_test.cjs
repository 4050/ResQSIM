const vm = require("node:vm"), fs = require("node:fs"), assert = require("node:assert/strict");

const context = {};

context.window = context;

context.self = context;

vm.createContext(context);

for (const path of [ "web/vendor/qr.min.js", "web/qr.js" ]) vm.runInContext(fs.readFileSync(path, "utf8"), context);

for (const data of [ "RQS-DEVICE1:monitor:012345", "RQS-DEVICE1:ventilator:987654", "https://incandescent-gumption-f68359.netlify.app/#room=012345", ...[ "a", "o" ].map((t => "RQS-QR1:" + "f".repeat(32) + ":RQS1|" + t + "|ventilator|abcd|" + "p".repeat(22) + "|" + "a".repeat(43) + "|192.168.0.10:5000")) ]) {
    const rows = context.resqQr.matrix(data).split("\n");
    const cell = Math.floor(480 / (rows.length + 8)), n = cell * (rows.length + 8), pixels = new Uint8ClampedArray(n * n * 4).fill(255);
    for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) if (rows[Math.floor(y / cell) - 4]?.[Math.floor(x / cell) - 4] === "1") pixels.fill(0, (y * n + x) * 4, (y * n + x) * 4 + 3);
    assert.equal(context.jsQR(pixels, n, n).data, data);
    console.log("decoded", data.length, rows.length);
}