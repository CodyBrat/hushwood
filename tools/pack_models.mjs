// Unpacks the sculpted models (src/client/Models in hushwood-roblox, cloned beside this folder) into small binary files the browser can load.
// node tools/pack_models.mjs
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';

const FROM = '../hushwood-roblox/src/client/Models', TO = 'public/models', TEX = 'public/textures';
const DIGIT = new Uint8Array(128);
[...'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'].forEach((c, i) => { DIGIT[c.charCodeAt(0)] = i; });

const index = {};
for (const name of fs.readdirSync(FROM)) {
  const init = fs.readFileSync(path.join(FROM, name, 'init.luau'), 'utf8');
  const number = (key) => Number(init.match(new RegExp(`${key} = ([\\d.]+)`))?.[1]);
  const vector = (key) => init.match(new RegExp(`${key} = Vector3.new\\(([^)]*)\\)`))[1].split(',').map(Number);
  const stream = (key) => {
    let text = '';
    for (let i = 1; i <= number(`${key}Parts`); i++) text += fs.readFileSync(path.join(FROM, name, `${key}${i}.luau`), 'utf8').match(/"([^"]*)"/)[1];
    return Buffer.from(text, 'latin1');
  };
  if (init.includes('Palette')) {
    const w = number('Width'), h = number('Height');
    const palette = init.match(/Palette = \{([^}]*)\}/)[1].split(',').map((n) => Number(n) >>> 0);
    const src = stream('P'), rgba = Buffer.alloc(w * h * 4);
    for (let i = 0; i < w * h; i++) rgba.writeUInt32LE(palette[DIGIT[src[i]]], i * 4);
    execFileSync('ffmpeg', ['-v', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'rgba', '-s', `${w}x${h}`, '-i', '-', `${TEX}/${name}.png`], { input: rgba, maxBuffer: 1 << 28 });
    console.log(`${name}: image ${w} x ${h}`);
    continue;
  }
  const count = number('Vertices'), tris = number('Triangles'), textured = init.includes('Textured = true');
  const size = vector('Size'), center = vector('Center'), v = stream('V'), f = stream('F'), stride = textured ? 10 : 9;
  const pair = (at) => (DIGIT[v[at]] * 64 + DIGIT[v[at + 1]]) / 4095;
  // positions are unit-sized around the centre; the game scales them to fit
  const position = new Float32Array(count * 3), look = new Float32Array(count * (textured ? 2 : 3));
  for (let i = 0; i < count; i++) {
    const at = i * stride;
    for (let k = 0; k < 3; k++) position[i * 3 + k] = pair(at + k * 2) - 0.5;
    if (textured) for (let k = 0; k < 2; k++) look[i * 2 + k] = pair(at + 6 + k * 2);
    else for (let k = 0; k < 3; k++) look[i * 3 + k] = (DIGIT[v[at + 6 + k]] / 63) ** 2;
  }
  const corner = (at) => DIGIT[f[at]] * 4096 + DIGIT[f[at + 1]] * 64 + DIGIT[f[at + 2]];
  const faces = [];
  for (let i = 0; i < tris; i++) {
    const a = corner(i * 9), b = corner(i * 9 + 3), c = corner(i * 9 + 6);
    if (a !== b && b !== c && a !== c) faces.push(a, b, c);
  }
  const indices = new Uint32Array(faces);
  fs.writeFileSync(`${TO}/${name}.bin`, Buffer.concat([position, look, indices].map((a) => Buffer.from(a.buffer))));
  index[name] = { vertices: count, indices: indices.length, textured, size, center, double: init.includes('DoubleSided = true') };
  console.log(`${name}: ${count} vertices, ${indices.length / 3} triangles`);
}
fs.writeFileSync(`${TO}/index.json`, JSON.stringify(index, null, 1));
