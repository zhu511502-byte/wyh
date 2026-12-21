#!/usr/bin/env node
// 生成 AppIcon 所需的全部 PNG（无第三方依赖，仅使用 Node 内置 zlib）。
// 用法：node scripts/make_icon.js
'use strict';

const fs = require('fs');
const path = require('path');
const zlib = require('zlib');

const OUT_DIR = path.resolve(__dirname, '..', 'MayQuery', 'Assets.xcassets', 'AppIcon.appiconset');

// ---------- PNG 编码 ----------
const crcTable = (() => {
  const table = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
    table[n] = c >>> 0;
  }
  return table;
})();

function crc32(buf) {
  let crc = 0xffffffff;
  for (let i = 0; i < buf.length; i++) crc = crcTable[(crc ^ buf[i]) & 0xff] ^ (crc >>> 8);
  return (crc ^ 0xffffffff) >>> 0;
}

function chunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length, 0);
  const typeBuf = Buffer.from(type, 'ascii');
  const crcBuf = Buffer.alloc(4);
  crcBuf.writeUInt32BE(crc32(Buffer.concat([typeBuf, data])), 0);
  return Buffer.concat([len, typeBuf, data, crcBuf]);
}

function encodePNG(width, height, rgb) {
  const sig = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8;   // bit depth
  ihdr[9] = 2;   // color type: RGB
  ihdr[10] = 0;  // compression
  ihdr[11] = 0;  // filter
  ihdr[12] = 0;  // interlace
  const stride = width * 3 + 1;
  const raw = Buffer.alloc(stride * height);
  for (let y = 0; y < height; y++) {
    raw[y * stride] = 0; // filter type 0
    rgb.copy(raw, y * stride + 1, y * width * 3, (y + 1) * width * 3);
  }
  const idat = zlib.deflateSync(raw, { level: 9 });
  return Buffer.concat([
    sig,
    chunk('IHDR', ihdr),
    chunk('IDAT', idat),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}

// ---------- 图形绘制 ----------
function clamp01(v) { return v < 0 ? 0 : (v > 1 ? 1 : v); }

function distToSegment(px, py, ax, ay, bx, by) {
  const dx = bx - ax, dy = by - ay;
  const len2 = dx * dx + dy * dy;
  let t = len2 === 0 ? 0 : ((px - ax) * dx + (py - ay) * dy) / len2;
  t = Math.max(0, Math.min(1, t));
  const cx = ax + t * dx, cy = ay + t * dy;
  return Math.hypot(px - cx, py - cy);
}

function inRing(x, y) {
  const cx = 0.43, cy = 0.41;
  const d = Math.hypot(x - cx, y - cy);
  return d <= 0.245 && d >= 0.175;
}

function inHandle(x, y) {
  return distToSegment(x, y, 0.60, 0.58, 0.77, 0.75) <= 0.047;
}

function inCapsule(x, y, x1, x2, yc, r) {
  const cx = Math.max(x1, Math.min(x2, x));
  return Math.hypot(x - cx, y - yc) <= r;
}

function isWhite(x, y) {
  if (inRing(x, y)) return true;
  if (inHandle(x, y)) return true;
  if (inCapsule(x, y, 0.345, 0.535, 0.365, 0.020)) return true;
  if (inCapsule(x, y, 0.345, 0.515, 0.425, 0.020)) return true;
  if (inCapsule(x, y, 0.345, 0.495, 0.485, 0.020)) return true;
  return false;
}

function renderIcon(size) {
  const S = 4;
  const out = Buffer.alloc(size * size * 3);
  for (let py = 0; py < size; py++) {
    for (let px = 0; px < size; px++) {
      let cov = 0;
      for (let sy = 0; sy < S; sy++) {
        for (let sx = 0; sx < S; sx++) {
          const x = (px + (sx + 0.5) / S) / size;
          const y = (py + (sy + 0.5) / S) / size;
          if (isWhite(x, y)) cov++;
        }
      }
      const cx = (px + 0.5) / size;
      const cy = (py + 0.5) / size;
      const t = clamp01((cx + cy) / 2);
      const bgR = 0x25 + (0x17 - 0x25) * t;
      const bgG = 0x63 + (0x2a - 0x63) * t;
      const bgB = 0xeb + (0x5e - 0xeb) * t;
      const a = cov / (S * S);
      const r = Math.round(bgR * (1 - a) + 0xf8 * a);
      const g = Math.round(bgG * (1 - a) + 0xfa * a);
      const b = Math.round(bgB * (1 - a) + 0xff * a);
      const idx = (py * size + px) * 3;
      out[idx] = r;
      out[idx + 1] = g;
      out[idx + 2] = b;
    }
  }
  return out;
}

// ---------- 生成 ----------
const iconFiles = {
  20: 'icon-20.png',
  29: 'icon-29.png',
  40: 'icon-40.png',
  58: 'icon-58.png',
  60: 'icon-60.png',
  76: 'icon-76.png',
  80: 'icon-80.png',
  87: 'icon-87.png',
  120: 'icon-120.png',
  152: 'icon-152.png',
  167: 'icon-167.png',
  180: 'icon-180.png',
  1024: 'icon-1024.png',
};

fs.mkdirSync(OUT_DIR, { recursive: true });
for (const [sizeStr, filename] of Object.entries(iconFiles)) {
  const size = Number(sizeStr);
  const rgb = renderIcon(size);
  const png = encodePNG(size, size, rgb);
  fs.writeFileSync(path.join(OUT_DIR, filename), png);
  console.log(`generated ${filename} (${size}x${size}, ${png.length} bytes)`);
}

const images = [
  { filename: 'icon-40.png', idiom: 'iphone', scale: '2x', size: '20x20' },
  { filename: 'icon-60.png', idiom: 'iphone', scale: '3x', size: '20x20' },
  { filename: 'icon-58.png', idiom: 'iphone', scale: '2x', size: '29x29' },
  { filename: 'icon-87.png', idiom: 'iphone', scale: '3x', size: '29x29' },
  { filename: 'icon-80.png', idiom: 'iphone', scale: '2x', size: '40x40' },
  { filename: 'icon-120.png', idiom: 'iphone', scale: '3x', size: '40x40' },
  { filename: 'icon-120.png', idiom: 'iphone', scale: '2x', size: '60x60' },
  { filename: 'icon-180.png', idiom: 'iphone', scale: '3x', size: '60x60' },
  { filename: 'icon-20.png', idiom: 'ipad', scale: '1x', size: '20x20' },
  { filename: 'icon-40.png', idiom: 'ipad', scale: '2x', size: '20x20' },
  { filename: 'icon-29.png', idiom: 'ipad', scale: '1x', size: '29x29' },
  { filename: 'icon-58.png', idiom: 'ipad', scale: '2x', size: '29x29' },
  { filename: 'icon-40.png', idiom: 'ipad', scale: '1x', size: '40x40' },
  { filename: 'icon-80.png', idiom: 'ipad', scale: '2x', size: '40x40' },
  { filename: 'icon-76.png', idiom: 'ipad', scale: '1x', size: '76x76' },
  { filename: 'icon-152.png', idiom: 'ipad', scale: '2x', size: '76x76' },
  { filename: 'icon-167.png', idiom: 'ipad', scale: '2x', size: '83.5x83.5' },
  { filename: 'icon-1024.png', idiom: 'ios-marketing', scale: '1x', size: '1024x1024' },
];
const contents = { images, info: { author: 'xcode', version: 1 } };
fs.writeFileSync(path.join(OUT_DIR, 'Contents.json'), JSON.stringify(contents, null, 2) + '\n');
console.log('generated Contents.json');
