import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { Config } from '../src/config.js';
import { Hunter } from '../src/hunter.js';
import { Grid, Solids, flatGap } from '../src/solids.js';

const { parts, groups } = JSON.parse(fs.readFileSync(new URL('../public/data/map.json', import.meta.url)));
const solids = new Solids(parts), grid = new Grid(parts, groups, 2), rules = Config.Hunter;
for (const p of parts) if (p.n === 'Panel') { const s = solids.of(p); if (s) s.on = false; } // she pushes doors open
grid.open = new Set(['Power', 'Code']);
const points = parts.filter((p) => p.tags?.includes?.('PatrolPoint')).map((p) => ({ x: p.p[0], y: 0, z: p.p[2] }));
const hiding = parts.filter((p) => p.at?.Inside);
const setup = (player) => {
  const result = { caught: false };
  const her = new Hunter({ rules, points, solids, grid, player: { noise: 0, out: false, hidden: false, dragPoint: null, lit: true, crouched: false, ...player }, openDoors() {}, onCaught() { result.caught = true; } });
  return [her, result];
};
const run = (her, seconds, until = () => false) => { let t = 0; for (; t < seconds && !until(); t += 1 / 60) her.update(1 / 60); return t; };

test('she can drag you out of every hiding place she saw you enter', () => {
  assert.equal(hiding.length, 15);
  for (const h of hiding) {
    const [x, , z] = h.at.Exit.p, at = { x, y: 0, z }, [her, result] = setup({ position: at, hidden: true, dragPoint: at });
    her.placeAt([...points].filter((p) => flatGap(p, at) > 9).sort((a, b) => flatGap(a, at) - flatGap(b, at))[0]);
    her.brain.startChase({ position: at });
    run(her, 12, () => result.caught);
    assert(result.caught, `safe at ${x}, ${z} (${her.state} at ${her.position.x}, ${her.position.z})`);
  }
});

test('but never notices you if she did not', () => {
  for (const h of hiding) {
    const [x, , z] = h.at.Exit.p, [her, result] = setup({ position: { x, y: 0, z }, hidden: true });
    her.placeAt({ x, z });
    her.brain.enter('Patrol');
    run(her, 6);
    assert(!result.caught && her.state !== 'Chase');
  }
});

test('ten minutes of patrol: she never gets stuck or walks through a wall', () => {
  const [her] = setup({ position: { x: 0, y: 0, z: 180 }, out: true });
  her.placeAt(points[0]);
  her.brain.wake(0.1);
  const visited = new Set();
  let still = 0, last = { ...her.position };
  for (let i = 0; i < 600 * 60; i++) {
    her.update(1 / 60);
    const gap = flatGap(her.position, last);
    still = gap < 0.01 ? still + 1 / 60 : 0;
    last = { ...her.position };
    assert(still < 2, `stood still at ${last.x.toFixed(1)}, ${last.z.toFixed(1)}`);
    assert(gap < 0.5, 'jumped');
    if (i % 30 === 0) {
      assert(!grid.blocked[grid.id(Math.round(last.x), Math.round(last.z))] || grid.nearestFree(last.x, last.z, 1.5), 'inside something');
      points.forEach((p, n) => { if (flatGap(p, last) < 5) visited.add(n); });
    }
  }
  assert(visited.size > points.length * 0.6, `visited ${visited.size} of ${points.length} places`);
});

test('she catches a player who stands still in the open, at 2 to 3 metres', () => {
  const at = { x: 0, y: 0, z: 38 }, [her, result] = setup({ position: at });
  her.placeAt({ x: 0, z: 16 });
  her.yaw = Math.PI;
  her.brain.enter('Patrol');
  her.brain.timeInState = 1; // she ignores sounds for a moment after changing her mind
  her.hear(at, 60);
  run(her, 6, () => result.caught);
  assert(result.caught);
  const metres = flatGap(her.position, at) * 0.28;
  assert(metres > 1.5 && metres < 3, `${metres.toFixed(2)} m`);
});
