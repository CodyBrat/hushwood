import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { drawPlan, roomAt } from '../src/plan.js';
import { Story } from '../src/story.js';

const read = (name) => JSON.parse(fs.readFileSync(new URL(`../public/data/${name}.json`, import.meta.url)));
const plan = read('rooms'), { parts, groups } = read('map');
const draw = (more = {}) => drawPlan(plan, { player: { x: 0, z: 40, yaw: 0 }, been: new Set(), locked: new Set(), goal: null, ...more });

test('the map matches the building', () => {
  const doors = parts.filter((p) => p.n === 'Panel' && groups[p.g]?.tags?.includes?.('Door'));
  assert(doors.length > 10);
  for (const d of doors) assert(plan.openings.some((o) => {
    const [along, across] = o.axis === 'z' ? [d.p[0], d.p[2]] : [d.p[2], d.p[0]];
    return Math.abs(across - o.line) < 1 && Math.abs(along - o.at) < o.width / 2 && (o.lock ?? '') === (groups[d.g].attrs.Lock ?? '');
  }), `door at ${d.p} is missing`);
  const box = parts.find((p) => p.prompt && groups[p.g]?.tags?.[0] === 'FuseBox');
  assert.equal(roomAt(plan.rooms, box.p[0], box.p[2]), 'Generator');
  assert(Math.hypot(box.p[0] - 15, box.p[2] + 60) < 3, 'the fuse box mark is in the right place');
});

test('it circles the right place at every stage', () => {
  const S = Story.Plan.Stages, inside = (stage) => roomAt(plan.rooms, ...S[stage].at);
  for (const stage of Object.keys(Story.Objectives)) assert(S[stage] || ['Won', 'Lost'].includes(stage), stage);
  assert.deepEqual(['Fuses', 'Insert', 'Pages', 'Code', 'Key'].map(inside), ['Generator', 'Generator', 'Isolation', 'Office', 'Office']);
  const key = parts.find((p) => p.tags?.includes?.('KeySpot'));
  assert.equal(roomAt(plan.rooms, key.p[0], key.p[2]), 'Office');
  for (const p of parts) if (p.tags?.includes?.('FuseSpot')) assert(roomAt(plan.rooms, p.p[0], p.p[2]), 'fuses are in rooms, as the map says');
});

test('you are shown where you stand, facing the right way, even outside', () => {
  assert.match(draw({ player: { x: 10, z: -20, yaw: 0 } }), /translate\(10\.0 -20\.0\) rotate\(0\)/);
  assert.match(draw({ player: { x: 0, z: 0, yaw: Math.PI / 2 } }), /rotate\(-90\)/, 'turning left points the arrow left');
  assert.match(draw({ player: { x: 0, z: 172, yaw: 0 } }), /translate\(0\.0 64\.0\)/);
});

test('locked doors and visited rooms show, and clear', () => {
  const reds = (s) => s.split('#9c2318').length, ticks = (s) => s.split('#3d5a3a').length - 1;
  assert.equal(reds(draw({ locked: new Set(['Power', 'Code']) })) - reds(draw()), 2);
  assert.equal(ticks(draw({ been: new Set(['Lobby', 'Ward', 'LongHall']) })), 2);
});
