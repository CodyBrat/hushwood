import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { Config } from '../src/config.js';
import { Grid, Solids } from '../src/solids.js';

const read = (name) => JSON.parse(fs.readFileSync(new URL(`../public/data/${name}.json`, import.meta.url)));
const { parts, groups } = read('map');
const { rooms } = read('rooms');
const mine = new Grid(parts, groups, 1), hers = new Grid(parts, groups, 2);

const flood = (grid, x, z, ...open) => { grid.open = new Set(open); return grid.flood(x, z); };
const near = (grid, steps, [x, , z], reach) => {
  let best = null;
  for (let cx = Math.floor(x - reach); cx <= Math.ceil(x + reach); cx++) for (let cz = Math.floor(z - reach); cz <= Math.ceil(z + reach); cz++) {
    if (cx < grid.x0 || cx > grid.x1 || cz < grid.z0 || cz > grid.z1 || Math.hypot(cx - x, cz - z) > reach) continue;
    const d = steps[grid.id(cx, cz)];
    if (d >= 0 && (best === null || d < best)) best = d;
  }
  return best;
};
const spots = (tag) => parts.filter((p) => p.tags?.includes(tag) || (groups[p.g]?.tags?.includes?.(tag) && p.prompt));
const allReached = (tag, grid, steps, reach) => {
  const list = spots(tag);
  assert(list.length > 0, `no ${tag} in the map`);
  for (const p of list) assert(near(grid, steps, p.p, reach) !== null, `${tag} at ${p.p} is unreachable`);
};

test('locks hold until they are opened', () => {
  assert.equal(near(mine, flood(mine, 0, 172), [0, 0, 40], 2), null);
  const early = flood(mine, 0, 38);
  allReached('FuseSpot', mine, early, 6);
  allReached('FuseBox', mine, early, 8);
  assert.equal(near(mine, early, [30, 0, -58], 3), null, 'isolation is shut before the power');
  const power = flood(mine, 0, 38, 'Power');
  assert.equal(near(mine, power, [58, 0, -60], 3), null, 'office is shut before the code');
  allReached('PageSpot', mine, power, 6);
  allReached('BatterySpot', mine, power, 6);
});

test('everything can be reached once open, by you and by her', () => {
  const full = flood(mine, 0, 38, 'Power', 'Code', 'Front');
  allReached('KeySpot', mine, full, 6);
  allReached('HideSpot', mine, full, 6);
  allReached('Note', mine, full, 7);
  assert(near(mine, full, [0, 0, 190], 2) !== null, 'gate');
  for (const r of rooms) assert(near(mine, full, [(r.x0 + r.x1) / 2, 0, (r.z0 + r.z1) / 2], 7) !== null, r.name);
  const walk = flood(hers, 0, 38, 'Power', 'Code', 'Front');
  allReached('PatrolPoint', hers, walk, 0.9);
  allReached('HideSpot', hers, walk, Config.Hunter.DragRange + 1);
  assert(near(hers, walk, [0, 0, 190], 2) !== null, 'she can follow to the gate');
});

test('routes stay clear of walls and are quick to find', () => {
  hers.open = new Set(['Power', 'Code', 'Front']);
  const points = spots('PatrolPoint').map((p) => ({ x: p.p[0], y: 0, z: p.p[2] }));
  const start = performance.now();
  let count = 0;
  for (const a of points) for (const b of points) {
    if (a === b) continue;
    const route = hers.path(a, b);
    assert(route, `no route ${JSON.stringify(a)} to ${JSON.stringify(b)}`);
    let at = hers.nearestFree(a.x, a.z, 4);
    for (const p of route) { assert(hers.straight(...at, p.x, p.z)); at = [p.x, p.z]; }
    count++;
  }
  const each = (performance.now() - start) / count;
  assert(each < 12, `${each.toFixed(1)} ms a route`);
});

test('a walking body never ends up inside a wall', () => {
  const doors = parts.filter((p) => p.n === 'Panel' && p.f !== 'Props');
  const solids = new Solids(parts);
  for (const d of doors) { const s = solids.of(d); if (s) s.on = false; }
  mine.open = new Set(['Power', 'Code', 'Front']);
  let seed = 7;
  const random = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  const p = { x: 0, y: 0, z: 38 };
  let angle = 0, farthest = 0;
  for (let i = 0; i < 40000; i++) {
    if (i % 25 === 0) angle += (random() - 0.5) * 2.4;
    p.x += Math.cos(angle) * 0.35; p.z += Math.sin(angle) * 0.35;
    solids.slide(p, 1, 5);
    farthest = Math.max(farthest, Math.hypot(p.x, p.z - 38));
    assert(Math.abs(p.x) < 80 && p.z > -92 && p.z < 205, `left the map at ${p.x}, ${p.z}`);
  }
  assert(farthest > 60, 'got around the building');
});

test('the last run is tight but winnable', () => {
  const open = ['Power', 'Code', 'Front'];
  const toDoor = near(mine, flood(mine, 58, -66, ...open), [0, 0, 49], 2) * 0.82; // grid steps overstate diagonals
  const herRun = near(hers, flood(hers, 23, -73, ...open), [0, 0, 49], 2) * 0.82;
  const P = Config.Player, sprint = 1 / P.StaminaDrain;
  const average = P.WalkSpeed + ((P.SprintSpeed - P.WalkSpeed) * sprint) / (sprint + P.StaminaToSprint / P.StaminaRegen + 4);
  const lead = herRun / Config.Hunter.EnragedSpeed + Config.Hunter.RageDelay - toDoor / average;
  assert(lead > 1 && lead < 14, `${lead.toFixed(1)} s ahead at the doors`);
});
