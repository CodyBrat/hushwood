// Downloads the CC0 texture sets from ambientCG and makes web-sized copies.
// node web/tools/make_textures.mjs [folder that already holds the unzipped sets]
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFile } from 'node:child_process';
import { promisify } from 'node:util';

const run = promisify(execFile);
const OUT = 'web/public/textures';
// name in the game: [ambientCG set, studs per repeat]
const SETS = {
  Brick: ['Bricks097', 9], Cardboard: ['Ground054', 3], CeramicTiles: ['Tiles107', 9], Concrete: ['Concrete044D', 12],
  CorrodedMetal: ['Rust007', 6], DiamondPlate: ['DiamondPlate008C', 5], Fabric: ['Fabric030', 3], Moss: ['Moss002', 5],
  Ground: ['Ground048', 9], ForestFloor: ['Ground037', 14], Leather: ['Leather026', 4], Marble: ['Marble012', 8],
  Metal: ['Metal053C', 5], Plaster: ['Plaster003', 9], Bark: ['Bark012', 4], Wood: ['Planks023A', 7], WoodPlanks: ['WoodFloor051', 9],
};
const cache = process.argv[2] ?? fs.mkdtempSync(path.join(os.tmpdir(), 'ambientcg-'));
const info = {};
await Promise.all(Object.entries(SETS).map(async ([name, [set, tile]]) => {
  const dir = path.join(cache, set), file = (kind) => path.join(dir, `${set}_1K-JPG_${kind}.jpg`);
  if (!fs.existsSync(file('Color'))) {
    const zip = `${dir}.zip`;
    fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(zip, Buffer.from(await (await fetch(`https://ambientcg.com/get?file=${set}_1K-JPG.zip`)).arrayBuffer()));
    await run('unzip', ['-qo', zip, '-d', dir]);
  }
  const shrink = (from, to, size, q) => run('ffmpeg', ['-v', 'error', '-y', '-i', from, '-vf', `scale=${size}:${size}`, '-q:v', String(q), to]);
  await Promise.all([
    shrink(file('Color'), `${OUT}/${name}_color.jpg`, 1024, 5),
    shrink(file('NormalGL'), `${OUT}/${name}_normal.jpg`, 1024, 4),
    shrink(file('Roughness'), `${OUT}/${name}_rough.jpg`, 512, 6),
  ]);
  // the average colour lets the game tint each part to the colour chosen in the map
  const { stdout } = await run('ffmpeg', ['-v', 'error', '-i', file('Color'), '-vf', 'scale=64:64:flags=area', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-'], { encoding: 'buffer' });
  const mean = [0, 0, 0];
  for (let i = 0; i < stdout.length; i++) { const c = stdout[i] / 255; mean[i % 3] += c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4; }
  info[name] = { source: `ambientCG ${set} (CC0)`, tile, mean: mean.map((m) => +(m / (stdout.length / 3)).toFixed(4)) };
}));
fs.writeFileSync(`${OUT}/index.json`, JSON.stringify(info, null, 1));
console.log(`${Object.keys(info).length} texture sets written`);
