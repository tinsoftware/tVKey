#!/usr/bin/env bash
# Dựng bản web gõ thử vào dist/web (có tvkey.wasm riêng) và dist/tvkey-playground.html (một tệp, mở là chạy).
set -euo pipefail
cd "$(dirname "$0")/.."
cargo build --release -p tvkey-ffi --target wasm32-unknown-unknown
mkdir -p dist/web
cp web/playground/index.html web/playground/tvkey.js dist/web/
cp target/wasm32-unknown-unknown/release/tvkey.wasm dist/web/
node - <<'JS'
const fs = require('fs');
const wasm = fs.readFileSync('dist/web/tvkey.wasm').toString('base64');
const sdk = fs.readFileSync('web/playground/tvkey.js', 'utf8').replace(/^export /gm, '');
const line = "import { TVKey, CHARSET } from './tvkey.js';";
const html = fs.readFileSync('web/playground/index.html', 'utf8');
if (!html.includes(line)) throw new Error('không thấy dòng import trong index.html');
fs.writeFileSync('dist/tvkey-playground.html', html.replace(line, () => `globalThis.TVKEY_WASM = "${wasm}";\n${sdk}`));
JS
ls -l dist/web dist/tvkey-playground.html
