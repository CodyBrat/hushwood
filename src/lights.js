// Lighting. The building has over fifty lamps; a browser can afford a handful, so the ones that matter
// most from where you stand borrow a small, fixed set of real lights and fade in and out as you move.
import * as THREE from 'three';

const POINTS = 5, SPOTS = 3, DREAD_RANGE = 46;
const POINT_POWER = 150, MOON_POWER = 1500, HEADLIGHT_POWER = 2600;

const wobble = (t, seed) => Math.sin(t * 1.7 + seed) * 0.5 + Math.sin(t * 3.1 + seed * 2.3) * 0.3 + Math.sin(t * 7.3 + seed * 4.1) * 0.2;

export class Lights {
  constructor(world) {
    this.world = world;
    const { scene } = world;
    this.ambient = new THREE.HemisphereLight(0x8fb5ac, 0x3a4238, 0.75);
    scene.add(this.ambient);

    this.moon = new THREE.DirectionalLight(0xa6c9c4, 1.15);
    this.moon.castShadow = true;
    this.moon.shadow.mapSize.set(2048, 2048);
    Object.assign(this.moon.shadow.camera, { left: -62, right: 62, top: 62, bottom: -62, near: 1, far: 260 });
    this.moon.shadow.bias = -0.0006;
    this.moon.shadow.normalBias = 0.12;
    this.moon.shadow.autoUpdate = false;
    this.moonAt = new THREE.Vector3(1e9, 0, 0);
    scene.add(this.moon, this.moon.target);

    this.points = Array.from({ length: POINTS }, () => {
      const light = new THREE.PointLight(0xffffff, 0, 26, 2);
      scene.add(light);
      return { light, source: null, fade: 0 };
    });
    this.spots = Array.from({ length: SPOTS }, () => {
      const light = new THREE.SpotLight(0xffffff, 0, 60, 0.45, 0.6, 2);
      light.castShadow = true;
      light.shadow.mapSize.set(768, 768);
      light.shadow.bias = -0.0015;
      light.shadow.normalBias = 0.05;
      light.shadow.autoUpdate = false;
      scene.add(light, light.target);
      return { light, source: null, fade: 0 };
    });

    this.torch = new THREE.SpotLight(0xffeccb, 0, 95, 0.5, 1, 1.35);
    this.torch.castShadow = true;
    this.torch.shadow.mapSize.set(1024, 1024);
    this.torch.shadow.camera.near = 0.4;
    this.torch.shadow.bias = -0.0008;
    this.torch.shadow.normalBias = 0.03;
    this.torch.map = beamPattern();
    this.spill = new THREE.SpotLight(0xffe9c4, 0, 44, 0.95, 1, 1.8);
    scene.add(this.torch, this.torch.target, this.spill, this.spill.target);
    this.aim = new THREE.Quaternion();
    this.torchLevel = 0;
  }

  // power: is the generator running; her: position of the monster, or null
  update(dt, time, view, { power, her, lit, battery, candles }) {
    const { world } = this, eye = view.position;
    for (const f of world.fixtures) {
      let level = f.main && !power ? 0 : 1;
      if (level && f.faulty && wobble(time * 5, f.seed) > 0.55) level = 0.2;
      if (level && her) {
        const gap = f.light.position.distanceTo(her);
        if (gap < DREAD_RANGE) level *= THREE.MathUtils.clamp(1 - (1 - gap / DREAD_RANGE) * (0.6 + 0.9 * wobble(time * 2.2, f.seed + 40)), 0.03, 1); // sagging, not strobing
      }
      f.light.level = level;
      f.material.emissiveIntensity = level * (f.main ? 3.2 : 1.7);
    }
    for (const c of world.candles) {
      const burning = c.index <= candles;
      c.mesh.visible = burning;
      const flicker = 0.88 + 0.16 * wobble(time * 4.3, c.seed);
      c.light.level = burning ? flicker : 0;
      c.mesh.scale.y = 0.62 * (0.9 + 0.12 * wobble(time * 5, c.seed));
    }

    const near = (l) => l.power * l.level * (1 - Math.min(1, Math.max(0, l.position.distanceTo(eye) - 8) / (l.range * 1.9)));
    assign(this.points, world.points.filter((l) => l.level > 0.01), near, dt, (slot) => {
      const { light, source } = slot;
      light.position.copy(source.position);
      if (source.kind === 'Fixture') light.position.y -= 0.6;
      light.color.copy(source.color);
      light.distance = source.range * 1.35;
    }, (slot) => { slot.light.intensity = slot.source.power * slot.source.level * POINT_POWER * slot.fade; });

    const seen = (s) => {
      const gap = s.position.distanceTo(eye), middle = s.target.distanceTo(eye);
      return Math.max(0, 1 - Math.min(gap, middle) / (s.moon ? 46 : 90));
    };
    assign(this.spots, world.spots, seen, dt, ({ light, source }) => {
      light.position.copy(source.position);
      light.target.position.copy(source.target);
      light.target.updateMatrixWorld();
      light.color.copy(source.color);
      light.angle = THREE.MathUtils.degToRad(source.angle / 2);
      light.distance = source.range * 1.8;
      light.shadow.needsUpdate = true;
    }, (slot) => { slot.light.intensity = slot.source.power * (slot.source.moon ? MOON_POWER : HEADLIGHT_POWER) * slot.fade * 0.5; });

    // The moon's shadows follow you in big, rare steps.
    if (this.moonAt.distanceTo(eye) > 16) {
      this.moonAt.copy(eye);
      this.moon.target.position.set(Math.round(eye.x), 0, Math.round(eye.z) - 6);
      this.moon.position.copy(this.moon.target.position).addScaledVector(world.sky.moon.value, 150);
      this.moon.target.updateMatrixWorld();
      this.moon.shadow.needsUpdate = true;
    }

    // The flashlight trails your head a little.
    this.aim.slerp(view.quaternion, 1 - Math.exp(-dt * 13));
    const dying = battery < 0.15 && wobble(time * 9, 3) > 0.25 ? 0.25 : 1;
    this.torchLevel += ((lit ? dying : 0) - this.torchLevel) * Math.min(1, dt * 30);
    const from = new THREE.Vector3(0.42, -0.42, -0.1).applyQuaternion(view.quaternion).add(eye), ahead = new THREE.Vector3(0, 0, -1).applyQuaternion(this.aim);
    for (const light of [this.torch, this.spill]) {
      light.position.copy(from);
      light.target.position.copy(from).addScaledVector(ahead, 20).addScaledVector(new THREE.Vector3(-0.42, 0.42, 0).applyQuaternion(this.aim), 0.9);
      light.target.updateMatrixWorld();
    }
    this.torch.intensity = 1250 * this.torchLevel;
    this.spill.intensity = 130 * this.torchLevel;
    this.torch.shadow.autoUpdate = this.torchLevel > 0.01;
    world.dust.eye.value.copy(eye);
    world.dust.aim.value.copy(ahead);
    world.dust.lit.value = this.torchLevel;
  }
}

// Gives each slot the best source; a slot fades out before it changes hands.
function assign(slots, sources, score, dt, take, shine) {
  const best = sources.map((s) => [score(s), s]).filter(([n]) => n > 0.01).sort((a, b) => b[0] - a[0]).slice(0, slots.length).map(([, s]) => s);
  const waiting = best.filter((s) => !slots.some((slot) => slot.source === s));
  for (const slot of slots) {
    const keep = slot.source && best.includes(slot.source);
    slot.fade = THREE.MathUtils.clamp(slot.fade + (keep ? dt : -dt) * 3.5, 0, 1);
    if (!keep && slot.fade <= 0) {
      slot.source = waiting.shift() ?? null;
      if (slot.source) take(slot);
    }
    if (slot.source) shine(slot); else slot.light.intensity = 0;
  }
}

// The uneven bright middle and rings a cheap flashlight throws.
function beamPattern() {
  const size = 512, canvas = document.createElement('canvas');
  canvas.width = canvas.height = size;
  const g = canvas.getContext('2d'), image = g.createImageData(size, size);
  for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) {
    const dx = (x / size - 0.5) * 2, dy = (y / size - 0.5) * 2, a = Math.atan2(dy, dx), r = Math.hypot(dx, dy) * (1 + 0.02 * Math.sin(a * 3 + 1));
    let v = 0.42 + 0.58 * Math.exp(-r * r * 7);
    v += 0.09 * Math.exp(-(((r - 0.62) / 0.05) ** 2)) - 0.07 * Math.exp(-(((r - 0.45) / 0.07) ** 2)) + 0.02 * Math.sin(a * 9 + r * 14);
    v *= 1 - Math.min(1, Math.max(0, (r - 0.6) / 0.4)) ** 1.6;
    const i = (y * size + x) * 4;
    image.data[i] = 255 * v; image.data[i + 1] = 255 * v * (0.985 - 0.03 * r); image.data[i + 2] = 255 * v * (0.96 - 0.12 * r); image.data[i + 3] = 255;
  }
  g.putImageData(image, 0, 0);
  const t = new THREE.CanvasTexture(canvas);
  t.colorSpace = THREE.SRGBColorSpace;
  return t;
}
