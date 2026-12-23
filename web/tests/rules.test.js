import test from 'node:test';
import assert from 'node:assert/strict';
import { Config } from '../src/config.js';
import { Objectives } from '../src/objectives.js';
import { noiseRadius } from '../src/noise.js';
import { Brain } from '../src/brain.js';

test('objectives follow the chapter in order', () => {
  const o = new Objectives(3, [7, 0, 3]);
  assert(!o.insertFuses(), 'fuses cannot be inserted early');
  assert(!o.takePage(0), 'no pages without power');
  o.takeFuse();
  assert(o.lock() && !o.lock(), 'doors lock once');
  o.takeFuse(); o.takeFuse();
  assert.equal(o.stage, 'Insert');
  assert(o.insertFuses() && o.power && o.stage === 'Pages');
  assert(!o.takeKey(), 'no key before the code');
  assert(o.takePage(0) && !o.takePage(0), 'a page counts once');
  assert.equal(o.known(), '7 _ _');
  assert(!o.tryCode('111'));
  o.takePage(2); o.takePage(1);
  assert.equal(o.stage, 'Code');
  assert.equal(o.known(), '7 0 3');
  assert(!o.finish(true), 'cannot win from indoors');
  assert(o.tryCode('703') && o.takeKey() && !o.power && o.unlockFront() && o.finish(true));
  assert(!o.finish(false), 'a finished round stays finished');
});

test('three fuses found before the doors close still count', () => {
  const o = new Objectives(3, [1, 2, 3]);
  o.takeFuse(); o.takeFuse(); o.takeFuse(); o.lock();
  assert.equal(o.stage, 'Insert');
});

test('noise depends on stance and surface', () => {
  const N = Config.Noise;
  assert.equal(noiseRadius(N, 0, 'Sprint', 'Glass'), 0);
  assert(noiseRadius(N, 6, 'Crouch', 'Moss') < 2);
  assert(noiseRadius(N, 21, 'Sprint', 'Glass') > 100);
  assert(noiseRadius(N, 13, 'Walk', 'Moss') < noiseRadius(N, 13, 'Walk', 'Floor'));
});

const R = Config.Hunter;
const at = (x, z = 0) => ({ x, y: 0, z });
const make = () => new Brain(R, () => at(50), () => at(5, 5));
const awake = () => { const b = make(); b.wake(0.1); b.step(0.2, {}); return b; };
const run = (b, seconds, senses) => { for (let i = 0; i < Math.ceil(seconds / 0.125); i++) b.step(0.125, senses); return b; };
const seen = (d) => ({ position: at(d), distance: d, range: R.SightRange });

test('she sleeps, wakes, notices fairly and investigates', () => {
  assert.equal(run(make(), 30, { sighting: seen(5) }).state, 'Dormant');
  assert.equal(awake().state, 'Patrol');
  assert.equal(run(awake(), 0.8, { sighting: seen(55) }).state, 'Patrol', 'a glimpse at range is forgiven');
  assert.equal(run(awake(), 2.2, { sighting: seen(55) }).state, 'Chase', 'a long look is not');
  assert.equal(run(awake(), 0.6, { sighting: seen(3) }).state, 'Chase');
  assert.equal(run(awake(), 1, { sound: { position: at(9, 9) } }).state, 'Investigate');
});

test('she loses you round corners, searches, then gives up', () => {
  const b = awake();
  run(b, 0.6, { sighting: seen(3) });
  assert.equal(run(b, 1, { tracked: at(8) }).state, 'Chase');
  assert.equal(b.lastKnown.x, 8);
  run(b, 0.5, { tracked: at(8) });
  run(b, 1.5, { tracked: at(40) });
  assert.equal(b.lastKnown.x, 8, 'does not track you through walls');
  assert.equal(run(b, 1, {}).state, 'Search');
  assert.equal(run(b, R.SearchTime + 1, {}).state, 'Patrol');
  b.sated();
  assert.equal(run(b, 5, { sighting: seen(3) }).state, 'Rest', 'ignores you while resting');
  b.enrage(1);
  const hunted = run(b, 3, { nearest: seen(90) });
  assert.equal(hunted.state, 'Chase');
  assert.equal(hunted.speed, R.EnragedSpeed);
});

test('she does not flicker between states, and speeds are fair', () => {
  const b = awake();
  let changes = 0, last = 'Patrol';
  for (let i = 1; i <= 160; i++) {
    const s = b.step(0.125, { sighting: i % 3 === 0 ? null : seen(12) }).state;
    if (s !== last) { changes++; last = s; }
  }
  assert(changes / 20 < 2, `${changes} changes in 20 s`);
  assert(Config.Player.SprintSpeed > R.ChaseSpeed && Config.Player.WalkSpeed < R.ChaseSpeed);
});
