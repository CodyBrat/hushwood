// The Hush's senses and legs: tells the brain what she sees and hears, and walks where it says.
import { Brain } from './brain.js';
import { noiseStrength } from './noise.js';
import { flatGap } from './solids.js';

const THINK = 0.125, REPATH = 0.4, STUCK = 1.2;
const pick = (list) => list[Math.floor(Math.random() * list.length)];

// `player` provides: position, eye, crouched, lit, noise, hidden, dragPoint, out (caught or escaped)
export class Hunter {
  constructor({ rules, points, solids, grid, player, openDoors, onCaught }) {
    Object.assign(this, { rules, points, solids, grid, player, openDoors, onCaught });
    this.position = { x: 0, y: 0, z: 0 };
    this.yaw = 0;
    this.speed = 0;
    this.sounds = [];
    this.route = [];
    this.pathGoal = null;
    this.clock = this.thinkIn = this.nextPath = this.held = this.stuckFor = this.stuckCount = 0;
    this.lastSeen = -99;
    this.arrived = false;
    this.lastSpot = { ...this.position };
    this.brain = new Brain(rules, (quiet) => this.pickNear(quiet && !player.out ? player.position : this.position, quiet ? 50 : 90), (around) => this.pickNear(around, 45));
  }
  get state() { return this.brain.state; }
  pickNear(around, reach) {
    const near = this.points.filter((p) => flatGap(p, around) <= reach && flatGap(p, this.position) > 6);
    return pick(near.length ? near : this.points);
  }
  appear(delay) { // as far from the player as the building allows
    const far = [...this.points].sort((a, b) => flatGap(b, this.player.position) - flatGap(a, this.player.position))[0];
    this.placeAt(far);
    this.brain.wake(delay);
  }
  placeAt(p) {
    Object.assign(this.position, { x: p.x, y: 0, z: p.z });
    this.lastSpot = { ...this.position };
    this.route = [];
    this.pathGoal = null;
  }
  enrage(p) {
    this.placeAt(p);
    this.brain.enrage(this.rules.RageDelay);
  }
  hear(position, radius) { this.sounds.push({ position: { ...position }, radius }); }
  hold(seconds) {
    this.held = seconds;
    this.route = [];
    this.pathGoal = null;
    this.speed = 0;
  }
  faceTo(p) { this.yaw = Math.atan2(-(p.x - this.position.x), -(p.z - this.position.z)); }
  get watching() { return this.state === 'Chase' && this.clock - this.lastSeen < 1.2; }

  look() {
    const { player, rules, position } = this, gap = flatGap(player.position, position);
    const range = (player.lit ? rules.SightRange : rules.SightRangeDark) * (player.crouched ? 0.8 : 1);
    if (gap > range) return { seen: false, gap, range };
    if (gap > rules.TouchRange) {
      const facing = (-Math.sin(this.yaw) * (player.position.x - position.x) - Math.cos(this.yaw) * (player.position.z - position.z)) / gap;
      if (facing < Math.cos((rules.SightHalfAngle * Math.PI) / 180)) return { seen: false, gap, range };
    }
    const eye = { x: position.x, y: 7.1, z: position.z }, { x, z } = player.position;
    // Crouching drops you below desks and beds.
    const seen = player.crouched ? this.solids.clear(eye, { x, y: 2, z }) : this.solids.clear(eye, { x, y: 4.6, z }) || this.solids.clear(eye, { x, y: 3, z });
    return { seen, gap, range };
  }
  sense() {
    const { player, position } = this, senses = { arrived: this.arrived };
    if (!player.out && (!player.hidden || player.dragPoint)) {
      const at = { ...(player.dragPoint ?? player.position) };
      let view = { seen: true, gap: flatGap(at, position), range: this.rules.SightRange };
      if (!player.dragPoint) {
        view = this.look();
        this.hear(at, player.noise);
      }
      senses.nearest = { position: at, distance: view.gap, range: view.range };
      if (view.seen) {
        this.lastSeen = this.clock;
        senses.sighting = senses.nearest;
      }
      senses.tracked = at;
    }
    let best = 0;
    for (const sound of this.sounds) {
      const s = noiseStrength(sound.radius, flatGap(sound.position, position));
      if (s > best) { best = s; senses.sound = { position: sound.position, strength: s }; }
    }
    this.sounds.length = 0;
    return senses;
  }
  tryCatch() {
    const { player, position, rules } = this;
    if (player.out || (player.hidden && !player.dragPoint)) return;
    const at = player.dragPoint ?? player.position;
    if (flatGap(at, position) > (player.dragPoint ? rules.DragRange : rules.KillRange)) return;
    if (!player.dragPoint && !this.solids.clear({ x: position.x, y: 4.6, z: position.z }, { x: at.x, y: 3, z: at.z })) return;
    this.brain.sated();
    this.hold(2.6);
    this.faceTo(at);
    this.onCaught();
  }
  think() {
    const { state, goal, speed } = this.brain.step(THINK, this.sense());
    this.speed = speed;
    this.arrived = false;
    if (goal) {
      this.arrived = flatGap(goal, this.position) < 4;
      const moved = !this.pathGoal || flatGap(goal, this.pathGoal) > 3;
      if (!this.arrived && (moved || !this.route.length) && this.clock >= this.nextPath) {
        this.nextPath = this.clock + REPATH;
        this.pathGoal = { ...goal };
        this.route = this.grid.path(this.position, goal) ?? [];
        const end = this.route.at(-1);
        if (!end || flatGap(end, this.position) < 0.6) { // no way there, or as close as she can get: let the brain choose something else
          this.route = [];
          this.arrived = true;
        }
      }
    }
    this.openDoors(this.position, 7);
    if (state === 'Chase') this.tryCatch();
  }
  move(dt) {
    let left = this.speed * dt, target = this.route[0];
    while (target && left > 0) {
      const dx = target.x - this.position.x, dz = target.z - this.position.z, gap = Math.hypot(dx, dz);
      if (gap <= Math.max(left, 0.05)) {
        this.position.x = target.x; this.position.z = target.z;
        left -= gap;
        this.route.shift();
        target = this.route[0];
        continue;
      }
      this.position.x += (dx / gap) * left;
      this.position.z += (dz / gap) * left;
      left = 0;
      let turn = Math.atan2(-dx, -dz) - this.yaw;
      turn = Math.atan2(Math.sin(turn), Math.cos(turn));
      this.yaw += turn * Math.min(1, dt * 7);
    }
    if (flatGap(this.position, this.lastSpot) > 1 || !this.route.length || this.speed <= 0) {
      this.lastSpot = { ...this.position };
      this.stuckFor = 0;
    } else if ((this.stuckFor += dt) > STUCK) {
      this.stuckFor = 0;
      this.route = [];
      this.pathGoal = null;
    }
  }
  update(dt) {
    this.clock += dt;
    if (this.held > 0) { this.held -= dt; return; }
    this.thinkIn -= dt;
    if (this.thinkIn <= 0) {
      this.thinkIn = Math.max(0, this.thinkIn + THINK);
      this.think();
      if (this.held > 0) return;
    }
    this.move(dt);
  }
}
