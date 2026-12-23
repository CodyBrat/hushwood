// You: input, walking, breath, battery and the first-person camera.
import * as THREE from 'three';
import { Config } from './config.js';
import { noiseRadius } from './noise.js';

const P = Config.Player;

export class Input {
  constructor(canvas) {
    this.canvas = canvas;
    this.held = new Set();
    this.pressed = [];
    this.look = { x: 0, y: 0 };
    this.sensitivity = 1;
    this.free = false; // true when the browser refuses to capture the mouse: drag to look instead
    addEventListener('keydown', (e) => {
      if (['Space', 'Tab', 'ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight'].includes(e.code) && this.active) e.preventDefault();
      if (e.repeat) return;
      this.held.add(e.code);
      this.pressed.push(e);
    });
    addEventListener('keyup', (e) => this.held.delete(e.code));
    addEventListener('blur', () => this.held.clear());
    addEventListener('mousemove', (e) => {
      if (!this.locked && !(this.free && e.buttons)) return;
      if (Math.abs(e.movementX) > 400 || Math.abs(e.movementY) > 400) return; // browsers sometimes report a wild jump
      this.look.x += e.movementX;
      this.look.y += e.movementY;
    });
  }
  get locked() { return document.pointerLockElement === this.canvas; }
  get active() { return this.locked || this.free; }
  async capture() {
    this.free = false;
    try {
      await this.canvas.requestPointerLock();
    } catch {
      this.free = true;
    }
  }
  release() {
    this.free = false;
    this.held.clear();
    if (this.locked) document.exitPointerLock();
  }
  down(...codes) { return codes.some((c) => this.held.has(c)); }
}

export class Player {
  constructor(camera, solids, input) {
    Object.assign(this, { camera, solids, input });
    this.position = { x: 0, y: 0, z: 0 };
    this.view = { yaw: 0, pitch: 0 };
    this.onStep = () => {};
    this.calm = matchMedia('(prefers-reduced-motion: reduce)').matches;
    this.reset(0, 0);
  }
  reset(x, z, yaw = 0, keepBattery = false) {
    Object.assign(this.position, { x, y: 0, z });
    Object.assign(this.view, { yaw, pitch: 0 });
    Object.assign(this, { vx: 0, vz: 0, stamina: 1, spent: false, light: true, stance: 'Walk', crouching: false, surface: 'Floor', noise: 0, hidden: null, dragPoint: null, out: false, stride: 0, bob: 0, eyeAt: P.EyeHeight, ground: 0, side: 1 });
    if (!keepBattery) this.battery = 1;
  }
  get lit() { return this.light && this.battery > 0 && !this.hidden; }
  get crouched() { return this.stance === 'Crouch'; }
  get outside() { return this.position.z > 54 || this.position.z < -86 || Math.abs(this.position.x) > 74; }

  turn() {
    const { look, sensitivity } = this.input, k = 0.0021 * sensitivity;
    this.view.yaw -= look.x * k;
    this.view.pitch = THREE.MathUtils.clamp(this.view.pitch - look.y * k, -1.45, 1.45);
    look.x = look.y = 0;
    if (this.hidden) { // no room to turn right round
      const { yaw } = this.hidden, off = Math.atan2(Math.sin(this.view.yaw - yaw), Math.cos(this.view.yaw - yaw));
      this.view.yaw = yaw + THREE.MathUtils.clamp(off, -0.9, 0.9);
      this.view.pitch = THREE.MathUtils.clamp(this.view.pitch, -0.5, 0.5);
    }
  }
  update(dt, frozen) {
    const input = this.input;
    if (!frozen) this.turn(); else input.look.x = input.look.y = 0;
    if (this.light) this.battery = Math.max(0, this.battery - P.BatteryDrain * dt * (this.hidden ? 0 : 1));
    if (this.hidden) {
      this.noise = 0;
      this.vx = this.vz = 0;
      this.stamina = Math.min(1, this.stamina + P.StaminaRegen * dt);
      return;
    }
    let fx = 0, fz = 0;
    if (!frozen) {
      fx = (input.down('KeyD', 'ArrowRight') ? 1 : 0) - (input.down('KeyA', 'ArrowLeft') ? 1 : 0);
      fz = (input.down('KeyS', 'ArrowDown') ? 1 : 0) - (input.down('KeyW', 'ArrowUp') ? 1 : 0);
    }
    const wish = Math.hypot(fx, fz), running = !frozen && input.down('ShiftLeft', 'ShiftRight') && wish > 0;
    if (running) this.crouching = false;
    if (this.spent && this.stamina >= P.StaminaToSprint) this.spent = false;
    this.stance = running && !this.spent ? 'Sprint' : this.crouching ? 'Crouch' : 'Walk';
    const top = { Sprint: P.SprintSpeed, Walk: P.WalkSpeed, Crouch: P.CrouchSpeed }[this.stance];
    const s = Math.sin(this.view.yaw), c = Math.cos(this.view.yaw), n = wish || 1;
    const tx = ((fx * c + fz * s) / n) * top * (wish ? 1 : 0), tz = ((-fx * s + fz * c) / n) * top * (wish ? 1 : 0);
    const grip = 1 - Math.exp(-dt * 11);
    this.vx += (tx - this.vx) * grip;
    this.vz += (tz - this.vz) * grip;
    const before = { x: this.position.x, z: this.position.z };
    this.position.x += this.vx * dt;
    this.position.z += this.vz * dt;
    this.solids.slide(this.position, P.Radius, this.crouched ? 3.4 : 5.2);
    const went = Math.hypot(this.position.x - before.x, this.position.z - before.z), speed = dt > 0 ? went / dt : 0;

    if (this.stance === 'Sprint' && speed > 1) {
      this.stamina = Math.max(0, this.stamina - P.StaminaDrain * dt);
      if (this.stamina <= 0) this.spent = true;
    } else this.stamina = Math.min(1, this.stamina + P.StaminaRegen * dt);
    this.surface = this.solids.surfaceAt(this.position.x, this.position.z);
    this.speed = speed;
    this.noise = noiseRadius(Config.Noise, speed, this.stance, this.surface);

    this.bob += (Math.min(speed / 21, 1) - this.bob) * Math.min(1, dt * 8);
    if (speed > 1) {
      const last = Math.floor(this.stride / Math.PI);
      this.stride += dt * (2.2 + speed * 0.42);
      if (Math.floor(this.stride / Math.PI) !== last) this.onStep();
    }
    this.ground += ((this.outside ? -0.24 : 0) - this.ground) * Math.min(1, dt * 8);
  }
  // Places the camera. `time` drives the breathing.
  frame(dt, time) {
    const { camera, position, view } = this;
    if (this.hidden) {
      const h = this.hidden;
      camera.position.lerp(new THREE.Vector3(h.x, h.y + Math.sin(time * 1.5) * 0.03, h.z), Math.min(1, dt * 7));
      camera.quaternion.setFromEuler(new THREE.Euler(view.pitch, view.yaw, 0, 'YXZ'));
      this.eyeAt = P.CrouchEyeHeight;
      return;
    }
    this.eyeAt += ((this.crouched ? P.CrouchEyeHeight : P.EyeHeight) - this.eyeAt) * Math.min(1, dt * 9);
    const tired = 1 - this.stamina, sway = Math.sin(time * (1.4 + tired * 3)) * (0.03 + tired * 0.09), strength = this.calm ? 0 : this.bob;
    const across = Math.cos(this.stride) * 0.13 * strength, lift = Math.abs(Math.sin(this.stride)) * 0.26 * strength;
    camera.position.set(position.x + Math.cos(view.yaw) * across, this.ground + this.eyeAt + lift + sway, position.z - Math.sin(view.yaw) * across);
    camera.quaternion.setFromEuler(new THREE.Euler(view.pitch, view.yaw, -Math.cos(this.stride) * 0.006 * strength, 'YXZ'));
  }
}
