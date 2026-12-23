// One play-through of the chapter, from the car to the gate: rules, doors, items, hiding and being caught.
import * as THREE from 'three';
import { Config } from './config.js';
import { Batch } from './shapes.js';
import { Hunter } from './hunter.js';
import { Hush } from './hush.js';
import { Objectives } from './objectives.js';
import { roomAt } from './plan.js';
import { setFor, surfaceMaterial, tintFor } from './assets.js';
import { Grid, Solids, flatGap } from './solids.js';
import { Story } from './story.js';

const shuffle = (list) => {
  const out = [...list];
  for (let i = out.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [out[i], out[j]] = [out[j], out[i]]; }
  return out;
};
const spot = (part) => new THREE.Vector3(...part.p);

export class Game {
  constructor({ kit, world, player, sound, ui }) {
    Object.assign(this, { kit, world, player, sound, ui });
    const { parts, groups } = kit.map;
    this.tagged = (tag) => parts.filter((p) => p.tags?.includes?.(tag));
    this.solids = player.solids;
    this.grid = new Grid(parts, groups, 2);
    this.hush = new Hush(kit, world.scene);
    this.points = this.tagged('PatrolPoint').map((p) => ({ x: p.p[0], y: 0, z: p.p[2] }));
    this.gate = parts.filter((p) => groups[p.g]?.name === 'GateGrowth').map((p) => this.solids.of(p)).filter(Boolean);
    for (const door of world.doors) door.solid = this.solids.of(door.panel);
    this.spawns = Object.fromEntries(parts.filter((p) => p.f === 'Spawns').map((p) => [p.n, p.p]));
    this.hiding = parts.filter((p) => p.at?.Inside).map((p) => ({ part: p, kind: groups[p.g].attrs.Kind }));
    this.notes = this.tagged('Note');
    this.fuseBox = parts.find((p) => p.prompt && groups[p.g]?.tags?.[0] === 'FuseBox');
    this.generator = parts.find((p) => groups[p.g]?.tags?.[0] === 'Generator' && p.n === 'Block');
    this.items = [];
    this.timers = [];
    this.time = 0;
    ui.onCode = (code) => this.submitCode(code);
    player.onStep = () => this.step();
    this.reset();
  }

  after(seconds, action) { this.timers.push({ at: this.time + seconds, action }); }

  reset() {
    const R = Config.Round;
    for (const item of this.items) this.world.scene.remove(item.object);
    this.items = [];
    this.timers = [];
    this.objectives = new Objectives(R.FusesNeeded, Array.from({ length: R.PagesNeeded }, () => Math.floor(Math.random() * 10)));
    this.candles = R.Candles;
    this.hunter = null;
    this.hum?.stop();
    this.hum = null;
    this.caught = null;
    this.over = false;
    this.dread = this.beat = 0;
    this.hunted = false;
    this.hush.root.visible = false;
    this.lastCode = -9;
    this.been = new Set();
    this.grid.open = new Set();
    for (const door of this.world.doors) {
      door.locked = door.lock;
      this.swing(door, door.startsOpen, 0, true);
    }
    for (const g of this.world.growth) g.visible = true;
    for (const s of this.gate) s.on = true;
    for (const f of this.world.fuses) f.visible = false;
    const [x, , z] = this.spawns.Arrival;
    this.player.reset(x, z);
    shuffle(this.tagged('FuseSpot')).slice(0, R.FusesNeeded).forEach((p) => this.place('Fuse', p, () => {
      if (!this.objectives.takeFuse()) return false;
      this.ui.toast(Story.Toasts.Fuse);
      this.wake();
      return true;
    }));
    shuffle(this.tagged('BatterySpot')).slice(0, R.BatteriesPlaced).forEach((p) => this.place('Battery', p, () => {
      this.player.battery = Math.min(1, this.player.battery + Config.Player.BatteryPickup);
      this.ui.toast(Story.Toasts.Battery);
      return true;
    }));
    this.refresh();
  }
  refresh() {
    this.ui.objective(this.objectives);
    const { stage } = this.objectives, outside = stage === 'Arrive' || stage === 'Outside';
    this.sound.bed('Forest', outside, 3);
    this.sound.bed('Drone', !outside && stage !== 'Won', 4);
  }

  // ---------------------------------------------------------------- items
  place(name, part, taken, label = null) {
    const { groups, parts } = this.kit.items, index = groups.findIndex((g) => g.name === name), object = new THREE.Group(), prompt = parts.find((p) => p.g === index && p.prompt).prompt;
    for (const piece of parts.filter((p) => p.g === index)) {
      const set = setFor(piece), batch = new Batch();
      batch.add(piece, { tile: 2, tint: tintFor(this.kit, set, piece.c, new THREE.Vector3()), bevel: 0.03, base: new THREE.Matrix4() });
      const material = surfaceMaterial(this.kit, set, piece.m === 'Glass' ? { roughness: 0.15, emissive: new THREE.Color(0.35, 0.17, 0.03), emissiveIntensity: 0.6 } : {});
      const mesh = new THREE.Mesh(batch.geometry(), material);
      mesh.castShadow = mesh.receiveShadow = true;
      object.add(mesh);
    }
    object.position.copy(spot(part));
    object.rotation.y = Math.random() * 6.28;
    this.world.scene.add(object);
    const item = { object, at: object.position.clone(), range: prompt.range, label: label ?? `${prompt.action} ${prompt.object.toLowerCase()}` };
    item.use = () => {
      if (!taken()) return;
      this.world.scene.remove(object);
      this.items = this.items.filter((i) => i !== item);
      this.sound.play(name === 'Page' ? 'Paper' : 'Pickup');
      this.refresh();
    };
    this.items.push(item);
  }
  scatterPages() {
    // One page is always in the wing the power just opened.
    const spots = this.tagged('PageSpot'), isolation = shuffle(spots.filter((p) => p.a?.Zone === 'Isolation')), open = shuffle(spots.filter((p) => p.a?.Zone !== 'Isolation'));
    shuffle([isolation[0], ...open.slice(0, Config.Round.PagesNeeded - 1)]).forEach((p, i) => this.place('Page', p, () => {
      if (!this.objectives.takePage(i)) return false;
      this.ui.note(Story.page(i, this.objectives.digits[i]));
      return true;
    }));
  }

  // ---------------------------------------------------------------- doors
  swing(door, open, seconds = 0.55, silent = false) {
    door.open = open;
    door.goal = open ? THREE.MathUtils.degToRad(96) * door.swing : 0;
    door.from = door.angle;
    door.time = 0;
    door.duration = seconds;
    if (door.solid) door.solid.on = false; // a moving panel never wedges anyone
    if (seconds === 0) this.turnDoor(door, 0);
    if (!silent) this.sound.play(door.name === 'Front doors' && !open ? 'DoorSlam' : 'DoorCreak', { at: door.position, pitch: 0.9 + Math.random() * 0.2 });
  }
  turnDoor(door, dt) {
    if (door.time >= 1) return;
    door.time = door.duration ? Math.min(1, door.time + dt / door.duration) : 1;
    door.angle = door.from + (door.goal - door.from) * (1 - (1 - door.time) ** 2);
    door.pose();
    if (door.time >= 1 && !door.open && door.solid) door.solid.on = true;
  }
  unlock(lock, open) {
    this.grid.open.add(lock);
    for (const door of this.world.doors) if (door.locked === lock) {
      door.locked = '';
      if (open) this.swing(door, true);
    }
  }
  useDoor(door) {
    const T = Story.Toasts, { stage, power } = this.objectives;
    switch (door.locked) {
      case '':
        if (door.time < 1) return;
        this.swing(door, !door.open);
        return this.noise(door.position, Config.Noise.DoorRadius);
      case 'Power': return this.ui.toast(T.NoPower);
      case 'Code': return power ? this.ui.keypad() : this.ui.toast(T.NoPower);
      default:
        if (stage === 'Escape') this.openFront();
        else if (stage !== 'Arrive') this.ui.toast(T.FrontLocked);
    }
  }

  // ---------------------------------------------------------------- story beats
  lockIn() {
    if (!this.objectives.lock()) return;
    for (const door of this.world.doors) if (door.locked === 'Front') this.swing(door, false, 0.16);
    this.ui.toast(Story.Toasts.Slam);
    this.refresh();
  }
  wake() {
    if (this.hunter) return;
    this.hunter = new Hunter({
      rules: Config.Hunter, points: this.points, solids: this.solids, grid: this.grid, player: this.player,
      openDoors: (at, reach) => { for (const d of this.world.doors) if (!d.open && d.locked === '' && flatGap(d.position, at) < reach) this.swing(d, true, 0.16); },
      onCaught: () => this.catch(),
    });
    this.hunter.appear(Config.Hunter.WakeTime);
    this.hush.root.visible = true;
    this.after(2.2, () => this.ui.toast(Story.Toasts.Wake));
  }
  noise(at, radius) { this.hunter?.hear(at, radius); }
  usePower() {
    if (!this.objectives.insertFuses()) return this.ui.toast(Story.Toasts.NeedFuses);
    for (const f of this.world.fuses) f.visible = true;
    this.unlock('Power', false);
    this.scatterPages();
    this.refresh();
    this.ui.toast(Story.Toasts.Power);
    this.wake();
    const at = spot(this.generator);
    this.sound.play('Generator', { at });
    this.noise(at, 120); // time to leave this room
  }
  submitCode(code) {
    if (this.time - this.lastCode < 0.5) return;
    this.lastCode = this.time;
    const door = this.world.doors.find((d) => d.locked === 'Code');
    if (!this.objectives.tryCode(code)) {
      this.ui.refuse();
      this.ui.toast(Story.Toasts.CodeWrong);
      this.sound.play('Alarm', { at: door.position });
      return this.noise(door.position, Config.Noise.WrongCodeRadius);
    }
    this.sound.play('Click');
    this.closeScreens();
    this.unlock('Code', true);
    this.refresh();
    this.ui.toast(Story.Toasts.CodeRight);
    const [desk] = this.tagged('KeySpot');
    this.place('Page', desk, () => {
      this.ui.note(Story.File);
      this.place('Key', desk, () => {
        if (!this.objectives.takeKey()) return false;
        this.ui.toast(Story.Toasts.Key);
        this.hunter.enrage({ x: 23, z: -76 }); // the isolation wing, behind you, with a head start for you
        return true;
      });
      return true;
    }, 'Read the sealed file');
  }
  openFront() {
    if (!this.objectives.unlockFront()) return;
    this.unlock('Front', true);
    for (const g of this.world.growth) g.visible = false;
    for (const s of this.gate) s.on = false;
    this.refresh();
    this.ui.toast(Story.Toasts.Unlocked);
  }
  finish(won) {
    if (!this.objectives.finish(won)) return;
    this.over = true;
    this.player.out = true;
    this.closeScreens();
    this.refresh();
    this.sound.bed('Chase', false, 2);
    this.hum?.stop();
    this.hum = null;
    this.ui.hud(false);
    this.ui.card(1, won ? 3 : 1.2, won ? Story.Won : Story.Lost, true);
    this.onOver?.();
  }

  // ---------------------------------------------------------------- hiding
  hide({ part, kind }) {
    const p = this.player, { Inside, Exit } = part.at, dx = Exit.p[0] - Inside.p[0], dz = Exit.p[2] - Inside.p[2];
    const yaw = Math.atan2(-dx, -dz), bed = kind === 'Bed';
    p.dragPoint = this.hunter?.watching ? { x: Exit.p[0], y: 0, z: Exit.p[2] } : null;
    p.hidden = { x: Inside.p[0], y: bed ? 1.35 : 5.3, z: Inside.p[2], yaw, exit: Exit.p, since: this.time };
    p.crouching = false;
    Object.assign(p.view, { yaw, pitch: 0 });
    p.position.x = Inside.p[0];
    p.position.z = Inside.p[2];
    this.sound.play('DoorCreak', { pitch: 1.35, volume: 0.45 });
  }
  leaveHiding() {
    const p = this.player, h = p.hidden;
    if (!h || this.time - h.since < 0.4 || this.caught) return;
    p.position.x = h.exit[0];
    p.position.z = h.exit[2];
    p.hidden = p.dragPoint = null;
    this.solids.slide(p.position, Config.Player.Radius, 5.2);
  }

  // ---------------------------------------------------------------- caught
  catch() {
    const p = this.player;
    if (this.caught) return;
    this.ui.hush();
    if (p.hidden) this.ui.toast(Story.Toasts.Dragged);
    this.caught = { t: 0 };
    p.out = true;
    p.hidden = p.dragPoint = null;
    this.closeScreens();
    this.sound.play('Jumpscare');
    this.after(1.75, () => this.ui.card(1, 0.12));
    this.after(2, () => {
      this.candles -= 1;
      if (this.candles <= 0) return this.finish(false);
      this.after(1, () => this.ui.toast(Story.Toasts.Candle(this.candles)));
      this.after(Config.Round.RespawnDelay, () => {
        const [x, , z] = this.spawns.Inside;
        this.caught = null;
        p.reset(x, z, 0, true);
        this.ui.card(0, 1.6);
      });
    });
  }
  // She fills the frame, closer than she should be able to get.
  caughtView(camera, dt) {
    const t = (this.caught.t += dt), close = 1 - (1 - Math.min(1, t / 0.28)) ** 3, face = this.hush.face(new THREE.Vector3());
    const ahead = new THREE.Vector3(-Math.sin(this.hunter.yaw), 0, -Math.cos(this.hunter.yaw));
    const goal = face.clone().addScaledVector(ahead, 5.5 - 3.1 * close - 0.25 * Math.min(t, 2)).add(new THREE.Vector3(0, -0.35, 0));
    const turn = new THREE.Quaternion().setFromRotationMatrix(new THREE.Matrix4().lookAt(goal, face.clone().add(new THREE.Vector3(0, -0.12, 0)), camera.up));
    camera.position.lerp(goal, Math.max(close, 0.35));
    camera.quaternion.slerp(turn, Math.max(close, 0.35));
    const shake = this.player.calm ? 0 : 0.05 * Math.max(0, 1.1 - t * 0.5), n = (s) => Math.sin(t * 61 + s) * 0.6 + Math.sin(t * 97 + s * 3) * 0.4;
    camera.quaternion.multiply(new THREE.Quaternion().setFromEuler(new THREE.Euler(n(1) * shake, n(5) * shake, n(9) * shake * 1.6)));
    return close;
  }

  // ---------------------------------------------------------------- the paper map
  readPlan() {
    const { position: p, view } = this.player;
    this.sound.play('Paper');
    this.ui.plan(this.kit.rooms, {
      player: { x: p.x, z: p.z, yaw: view.yaw }, been: this.been, stage: this.objectives.stage,
      locked: new Set(this.world.doors.filter((d) => d.locked && !d.open).map((d) => d.locked)),
    });
  }

  // ---------------------------------------------------------------- using things
  closeScreens() {
    this.ui.close();
    this.onScreensClosed?.();
  }
  candidates() {
    const list = [...this.items];
    for (const d of this.world.doors) if (d.prompt) list.push({ at: d.position, range: d.prompt.range ?? 8, label: `${d.open ? 'Close' : 'Open'} ${d.name.toLowerCase()}`, use: () => this.useDoor(d) });
    for (const h of this.hiding) list.push({ at: spot(h.part), range: h.part.prompt.range, label: h.kind === 'Bed' ? 'Hide under the bed' : 'Hide in the locker', hold: h.part.prompt.hold, use: () => this.hide(h) });
    for (const n of this.notes) list.push({ at: spot(n), range: n.prompt.range, label: 'Read', use: () => { this.sound.play('Paper'); this.ui.note(Story.Notes[n.a.NoteId]); } });
    if (!this.objectives.power && !['Key', 'Escape', 'Outside'].includes(this.objectives.stage)) list.push({ at: spot(this.fuseBox), range: this.fuseBox.prompt.range, label: 'Insert the fuses', hold: this.fuseBox.prompt.hold, use: () => this.usePower() });
    return list;
  }
  // What you are looking at, if it is close enough to use.
  target(camera) {
    if (this.player.hidden || this.caught || this.over) return null;
    const look = new THREE.Vector3(0, 0, -1).applyQuaternion(camera.quaternion), to = new THREE.Vector3();
    let best = null, score = Infinity;
    for (const c of this.candidates()) {
      const gap = flatGap(c.at, this.player.position);
      if (gap > c.range) continue;
      to.copy(c.at).sub(camera.position).normalize();
      const angle = look.angleTo(to), s = angle + gap * 0.03;
      if (angle < 0.75 + Math.max(0, 0.5 - gap * 0.1) && s < score) { best = c; score = s; }
    }
    return best;
  }

  step() {
    const p = this.player, surface = p.surface === 'Floor' && p.outside ? 'Leaves' : p.surface;
    this.sound.step(surface, p.stance);
    if (surface === 'Glass') this.sound.play('Glass', { pitch: 0.85 + Math.random() * 0.33, volume: { Crouch: 0.3, Walk: 0.7, Sprint: 1 }[p.stance] });
  }

  update(dt) {
    this.time += dt;
    for (const timer of this.timers.filter((t) => t.at <= this.time)) {
      this.timers.splice(this.timers.indexOf(timer), 1);
      timer.action();
    }
    for (const door of this.world.doors) this.turnDoor(door, dt);
    const { player: p, objectives: o } = this;
    if (!this.over && !p.out) {
      const room = roomAt(this.kit.rooms.rooms, p.position.x, p.position.z);
      if (room) this.been.add(room);
      if (o.stage === 'Arrive' && p.position.z < 46) this.lockIn();
      if (o.stage === 'Outside' && p.position.z > Config.Round.EscapeZ) this.finish(true);
    }
    const h = this.hunter;
    if (h && !this.over) {
      h.update(dt);
      this.hush.update(dt, this.time, h);
      if (!this.hum) {
        this.head = { x: 0, y: 6.5, z: 0 };
        this.hum = this.sound.play('Lullaby', { at: this.head });
      }
      if (this.head) { this.head.x = h.position.x; this.head.z = h.position.z; }
      if (this.hum) this.hum.source.playbackRate.value = h.state === 'Chase' ? 1.22 : 1;
    }
    // Dread: the picture closes in and your heart speeds up as she gets near.
    const near = h && !this.over ? Math.max(0, 1 - flatGap(h.position, p.position) / 60) : 0, hunted = !!h && !this.over && h.state === 'Chase' && !this.caught;
    this.dread += ((hunted ? Math.max(near, 0.7) : near) - this.dread) * Math.min(1, dt * 3);
    this.beat -= dt;
    if (this.dread > 0.18 && this.beat <= 0 && !this.over) {
      this.beat = 1.15 - this.dread * 0.75;
      this.sound.play('Heartbeat', { pitch: 0.95 + this.dread * 0.2, volume: 0.4 + this.dread * 0.6 });
    }
    if (hunted !== this.hunted) {
      this.hunted = hunted;
      this.sound.bed('Chase', hunted, hunted ? 0.35 : 3.5);
      if (hunted) this.sound.play('Spotted');
    }
  }
}
export { Solids };
