'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const { Resvg } = require('@resvg/resvg-js');
const jsQR = require('jsqr');
const { PNG } = require('pngjs');

const [, , page, output, appQrPath] = process.argv;
const html = fs.readFileSync(page, 'utf8');
const expectedHost = 'atlas.tail123.ts.net';
assert(html.includes('<strong>' + expectedHost + '</strong>'));
const inline = html.match(/<script>([\s\S]+?)<\/script>/);
assert(inline, 'Missing pairing script');
const target = {};
const document = {
    getElementById(id) {
        assert.equal(id, 'code');
        return target;
    },
};

// Decode the pixels produced by the same script that runs on the PC.
vm.runInNewContext(inline[1], { document }, { timeout: 5000 });
const image = new Resvg(target.innerHTML, { font: { loadSystemFonts: false } }).render();
const decoded = jsQR(image.pixels, image.width, image.height);
assert(decoded, 'Could not read the rendered code');
assert.equal(decoded.data, 'homepc-v1:' + expectedHost);
if (appQrPath) {
    const appQr = PNG.sync.read(fs.readFileSync(appQrPath));
    const native = jsQR(appQr.data, appQr.width, appQr.height);
    assert(native, 'Could not read the Windows app QR');
    assert.equal(native.data, decoded.data, 'Windows app and PowerShell helper disagree');
    console.log('Windows app and PowerShell pairing codes match.');
}
fs.writeFileSync(output, decoded.data, 'utf8');
