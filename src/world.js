// Builds everything you can see that does not think: building, props, moss, forest, sky, doors and fixtures.
import * as THREE from 'three';
import { grainMaterial, setFor, surfaceMaterial, tintFor } from './assets.js';
import { Batch, matrixOf } from './shapes.js';

const CELL = 40;
const BEVELED = new Set(['Props', 'Doors', 'HidingSpots', 'Objectives', 'Locker', 'Bed', 'Door', 'Trolley', 'Cabinet', 'Desk', 'Pew', 'Shelf', 'Car', 'FuseBox', 'Generator']);
const DYNAMIC = new Set(['Door', 'Candle', 'Fixture', 'FuseBox', 'GateGrowth']);
const GLOW = new THREE.Color(1, 1.1, 0.82);

const skinLook = {
  MossA: ['Moss', { scale: 0.42, strength: 0.75, relief: 1.1 }], MossB: ['Moss', { scale: 0.42, strength: 0.75, relief: 1.1 }], MossC: ['Moss', { scale: 0.42, strength: 0.75, relief: 1.1 }],
  Ivy: ['Moss', { scale: 0.7, strength: 0.5, relief: 0.5 }], Fern: ['Moss', { scale: 0.8, strength: 0.4, relief: 0.4, sway: 0.08 }],
  PineA: ['Bark', { scale: 0.35, strength: 0.7, relief: 0.9, sway: 0.006 }], PineB: ['Bark', { scale: 0.35, strength: 0.7, relief: 0.9, sway: 0.006 }], PineFar: ['Bark', { scale: 0.35, strength: 0.6, relief: 0.6 }],
  Sheet: ['Fabric', { scale: 0.45, strength: 0.6, relief: 0.6 }],
};

export function buildWorld(kit) {
  const { parts, groups } = kit.map, scene = new THREE.Scene();
  const world = { scene, doors: [], fixtures: [], candles: [], fuses: [], growth: [], shafts: [], spots: [], points: [] };
  const blots = [], batches = new Map(), skins = new Map(), overlays = new Map(), tint = new THREE.Vector3();
  const members = groups.map(() => []);
  for (const part of parts) if (part.g !== undefined) members[part.g].push(part);

  const describe = (part) => {
    const set = setFor(part);
    const beveled = part.g !== undefined ? 0.05 : BEVELED.has(part.f) ? 0.04 : 0;
    return { set, tile: kit.sets[set]?.tile ?? 8, tint: tintFor(kit, set, part.c, tint).clone(), grain: part.m === 'Wood' || part.m === 'WoodPlanks', bevel: beveled };
  };
  const materialFor = (part, set) => {
    if (part.n === 'Water' || part.n === 'TubWater') return surfaceMaterial(kit, 'Smooth', { roughness: 0.06, metalness: 0, transparent: true, opacity: 0.62, depthWrite: false });
    if (part.n === 'Damp') return surfaceMaterial(kit, 'Concrete', { transparent: true, opacity: 0.5, depthWrite: false, roughness: 0.55 });
    if (part.m === 'Glass') return surfaceMaterial(kit, 'Smooth', part.t ? { roughness: 0.08, transparent: true, opacity: Math.min(0.55, 1 - part.t), depthWrite: false } : { roughness: 0.18 });
    if (part.m === 'Neon') return surfaceMaterial(kit, 'Smooth', { emissive: new THREE.Color().setRGB(...part.c, THREE.SRGBColorSpace), emissiveIntensity: part.n === 'Headlight' ? 5 : 1.6 });
    if (part.t) return surfaceMaterial(kit, set, { transparent: true, opacity: 1 - part.t });
    return surfaceMaterial(kit, set);
  };
  const collect = (part, table, base) => {
    const d = describe(part), material = materialFor(part, d.set), shadow = !part.noshadow && !material.transparent;
    const id = `${material.uuid}|${shadow}` + (base ? '' : `|${Math.floor(part.p[0] / CELL)}|${Math.floor(part.p[2] / CELL)}`);
    if (!table.has(id)) table.set(id, { batch: new Batch(), material, shadow });
    table.get(id).batch.add(part, { ...d, base });
  };
  const emit = (table, into) => {
    for (const { batch, material, shadow } of table.values()) {
      const mesh = new THREE.Mesh(batch.geometry(), material);
      mesh.castShadow = shadow;
      mesh.receiveShadow = true;
      if (material.transparent) mesh.renderOrder = 2;
      mesh.matrixAutoUpdate = false;
      into.add(mesh);
    }
  };

  for (const part of parts) {
    if (part.light) registerLight(world, part, groups[part.g]);
    if (part.at?.ShaftTop) world.shafts.push(part);
    if (part.over) for (const layer of part.over) {
      const id = `${layer.image}|${Math.floor(part.p[0] / 60)}|${Math.floor(part.p[2] / 60)}`;
      if (!overlays.has(id)) overlays.set(id, { image: layer.image, batch: new Batch() });
      overlays.get(id).batch.overlay(part, layer);
    }
    const group = groups[part.g];
    if (BLOTS[part.n] && part.k === 'cylinder' && ['Surfaces', 'Moss'].includes(part.f)) { blots.push(part); continue; }
    if (part.t === 1 || part.a?.StandInFor || (group && DYNAMIC.has(group.tags?.[0]))) continue;
    if (part.a?.Model) {
      const id = `${part.a.Model}|${Math.floor(part.p[0] / 48)}|${Math.floor(part.p[2] / 48)}`;
      if (!skins.has(id)) skins.set(id, { name: part.a.Model, list: [] });
      skins.get(id).list.push(part);
      continue;
    }
    collect(part, batches);
  }
  emit(batches, scene);
  addOverlays(kit, scene, overlays);
  addSkins(kit, scene, skins);
  addTufts(kit, scene, parts.filter((p) => /Moss/.test(p.a?.Model ?? '')));
  addBlots(scene, blots);
  addSign(scene, parts.find((p) => p.sign));

  groups.forEach((group, index) => {
    const tag = group.tags?.[0], own = members[index];
    if (!DYNAMIC.has(tag)) return;
    const holder = new THREE.Group();
    scene.add(holder);
    if (tag === 'Door') return world.doors.push(makeDoor(group, own, holder, collect, emit));
    if (tag === 'Fixture') return makeFixture(world, group, own, holder, collect, emit);
    if (tag === 'Candle') return makeCandle(kit, world, group, own, holder, collect, emit);
    const table = new Map();
    for (const part of own) {
      if (tag === 'FuseBox' && part.a?.Index) {
        const single = new Map(), fuse = new THREE.Group();
        collect({ ...part, t: undefined }, single, new THREE.Matrix4());
        emit(single, fuse);
        fuse.visible = false;
        holder.add(fuse);
        world.fuses.push(fuse);
      } else if (part.t !== 1) collect(part, table, new THREE.Matrix4());
    }
    emit(table, holder);
    if (tag === 'GateGrowth') world.growth.push(holder);
  });

  addSky(world);
  addGrass(kit, scene, parts);
  addShafts(world);
  addDust(world);
  scene.updateMatrixWorld(true);
  world.far = [];
  scene.traverse((o) => { if (o.userData.far) world.far.push(o); });
  // Small growth fades into the dark long before this distance, so there is no need to draw it.
  world.cull = (eye) => { for (const o of world.far) o.visible = Math.hypot(o.boundingSphere.center.x - eye.x, o.boundingSphere.center.z - eye.z) - o.boundingSphere.radius < o.userData.far; };
  return world;
}

function registerLight(world, part, group) {
  const color = new THREE.Color().setRGB(...part.light.color, THREE.SRGBColorSpace), position = new THREE.Vector3(...part.p);
  if (part.light.angle) {
    const aim = new THREE.Vector3(-part.r[2], -part.r[5], -part.r[8]);
    world.spots.push({ position, target: position.clone().addScaledVector(aim, 20), color, angle: part.light.angle, range: part.light.range, power: part.light.power, moon: part.n === 'Moonlight' });
  } else world.points.push({ position, color, range: part.light.range, power: part.light.power, level: 1, kind: group?.tags?.[0] ?? 'Glow', part });
}

function makeDoor(group, own, holder, collect, emit) {
  const panel = own.find((p) => p.n === 'Panel'), closed = matrixOf(panel), hinge = (group.attrs.HingeSide * panel.s[0]) / 2;
  holder.matrixAutoUpdate = false;
  const inverse = closed.clone().invert(), table = new Map();
  for (const part of own) if (part.t !== 1) collect(part, table, inverse);
  emit(table, holder);
  const door = {
    name: group.name, lock: group.attrs.Lock ?? '', panel, position: new THREE.Vector3(...panel.p), startsOpen: group.attrs.Open === true,
    hinge, swing: group.attrs.Swing, open: false, angle: 0, from: 0, time: 1, duration: 0.55, busy: 0, prompt: own.find((p) => p.prompt)?.prompt,
    pose() {
      const slide = new THREE.Matrix4().makeTranslation(hinge, 0, 0), turn = new THREE.Matrix4().makeRotationY(this.angle), back = new THREE.Matrix4().makeTranslation(-hinge, 0, 0);
      holder.matrix.copy(closed).multiply(slide).multiply(turn).multiply(back);
      holder.updateMatrixWorld(true);
    },
  };
  door.pose();
  return door;
}

function makeFixture(world, group, own, holder, collect, emit) {
  const table = new Map(), tube = own.find((p) => p.n === 'Tube');
  for (const part of own) if (part !== tube && part.t !== 1) collect(part, table, new THREE.Matrix4());
  emit(table, holder);
  const batch = new Batch();
  batch.add(tube, { tile: 4 });
  const material = new THREE.MeshStandardMaterial({ color: 0x3a423a, roughness: 0.4, emissive: GLOW, emissiveIntensity: 0 });
  const main = group.attrs.Circuit === 'Main';
  if (!main) material.emissive.setRGB(...tube.c, THREE.SRGBColorSpace);
  holder.add(new THREE.Mesh(batch.geometry(), material));
  world.fixtures.push({ main, material, light: world.points.find((l) => l.part === tube), seed: Math.random() * 100, faulty: Math.random() < 0.35 });
}

function makeCandle(kit, world, group, own, holder, collect, emit) {
  const table = new Map(), flame = own.find((p) => p.n === 'Flame');
  for (const part of own) if (part !== flame && part.t !== 1) collect(part, table, new THREE.Matrix4());
  emit(table, holder);
  const shape = new THREE.SphereGeometry(0.5, 12, 14), p = shape.attributes.position;
  for (let i = 0; i < p.count; i++) { // teardrop
    const y = p.getY(i) + 0.5, pinch = Math.pow(1 - y, 0.7) * Math.pow(y + 0.02, 0.35) * 1.55;
    p.setX(i, p.getX(i) * pinch); p.setZ(i, p.getZ(i) * pinch);
  }
  const material = new THREE.MeshBasicMaterial({ color: new THREE.Color(9, 3.6, 0.9), toneMapped: true });
  const mesh = new THREE.Mesh(shape, material);
  mesh.position.set(...flame.p);
  mesh.scale.set(0.24, 0.62, 0.24);
  holder.add(mesh);
  world.candles.push({ index: group.attrs.Index, mesh, light: world.points.find((l) => l.part === flame), seed: Math.random() * 50 });
}

function addOverlays(kit, scene, overlays) {
  const materials = {};
  for (const { image, batch } of overlays.values()) {
    const map = kit.images[image];
    materials[image] ??= new THREE.MeshStandardMaterial({
      map, bumpMap: image === 'Peeling' ? map : null, bumpScale: 3, transparent: true, depthWrite: false, roughness: image === 'Peeling' ? 0.72 : 0.9,
      polygonOffset: true, polygonOffsetFactor: -1, polygonOffsetUnits: -2, normalMap: null,
    });
    const mesh = new THREE.Mesh(batch.geometry(), materials[image]);
    mesh.receiveShadow = true;
    mesh.renderOrder = 1;
    scene.add(mesh);
  }
}

function addSkins(kit, scene, skins) {
  const materials = {}, matrix = new THREE.Matrix4(), scale = new THREE.Vector3(), color = new THREE.Color();
  for (const { name, list } of skins.values()) {
    if (name.startsWith('Hush')) { // she is standing in the upstairs window
      for (const part of list) {
        const mesh = new THREE.Mesh(kit.meshes[name], hushMaterial(kit, name));
        mesh.applyMatrix4(matrixOf(part).scale(scale.set(...part.s)));
        scene.add(mesh);
      }
      continue;
    }
    const [set, look] = skinLook[name];
    materials[name] ??= grainMaterial(kit, set, { ...look, vertexColors: true, side: THREE.DoubleSide });
    const mesh = new THREE.InstancedMesh(kit.meshes[name], materials[name], list.length);
    list.forEach((part, i) => {
      mesh.setMatrixAt(i, matrixOf(part, matrix).scale(scale.set(...part.s)));
      if (part.a.Dye) { // surgical cloth: faded and filthy after sixty years
        color.setRGB(...part.a.Dye, THREE.SRGBColorSpace);
        const grey = (color.r + color.g + color.b) / 3;
        color.lerp(new THREE.Color(grey, grey, grey * 0.85), 0.62).multiplyScalar(0.42 + ((i * 7) % 5) * 0.05);
      } else if (/Moss|Ivy/.test(name)) color.setRGB(0.4, 0.5, 0.42).multiplyScalar(0.8 + ((i * 13) % 9) * 0.05);
      else color.set(0xffffff);
      mesh.setColorAt(i, color);
    });
    mesh.castShadow = !/Moss|Ivy|Fern/.test(name);
    if (!/Pine|Sheet/.test(name)) mesh.userData.far = 75;
    mesh.receiveShadow = true;
    mesh.computeBoundingSphere();
    scene.add(mesh);
  }
}

// Short, uneven strands growing out of every moss pad, so it reads as moss and not as foam.
function addTufts(kit, scene, pads) {
  let seed = 5;
  const random = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  const position = [], normal = [], tone = [];
  for (let i = 0; i < 11; i++) {
    const a = random() * 6.28, r = random() * 0.13, x = Math.cos(a) * r, z = Math.sin(a) * r, h = 0.1 + random() * 0.2, w = 0.011 + random() * 0.012, t = random() * 6.28, lean = 0.05 + random() * 0.12;
    const cx = Math.cos(t), cz = Math.sin(t);
    position.push(x - cz * w, -0.03, z + cx * w, x + cz * w, -0.03, z - cx * w, x + cx * lean, h, z + cz * lean);
    for (let k = 0; k < 3; k++) { normal.push(cx * 0.5, 0.85, cz * 0.5); const s = k < 2 ? 0.3 : 1.1; tone.push(0.075 * s, 0.105 * s, 0.03 * s); }
  }
  const strands = new THREE.BufferGeometry();
  strands.setAttribute('position', new THREE.Float32BufferAttribute(position, 3));
  strands.setAttribute('normal', new THREE.Float32BufferAttribute(normal, 3));
  strands.setAttribute('color', new THREE.Float32BufferAttribute(tone, 3));
  const material = new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.95, side: THREE.DoubleSide });
  material.onBeforeCompile = evenlyLit;
  const cells = new Map(), up = new THREE.Vector3(0, 1, 0), a = new THREE.Vector3(), b = new THREE.Vector3(), c = new THREE.Vector3(), n = new THREE.Vector3(), at = new THREE.Vector3(), turn = new THREE.Quaternion(), spin = new THREE.Quaternion(), place = new THREE.Matrix4(), size = new THREE.Vector3();
  for (const part of pads) {
    const g = kit.meshes[part.a.Model], index = g.index.array, points = g.attributes.position, world = matrixOf(part).scale(size.set(...part.s));
    const [x, y, z] = part.s, area = x * y + y * z + x * z, count = Math.round(THREE.MathUtils.clamp(area * 4, 5, 130));
    const id = `${Math.floor(part.p[0] / 36)}|${Math.floor(part.p[2] / 36)}`;
    if (!cells.has(id)) cells.set(id, []);
    for (let i = 0; i < count; i++) {
      const f = Math.floor(random() * (index.length / 3)) * 3;
      a.fromBufferAttribute(points, index[f]).applyMatrix4(world); b.fromBufferAttribute(points, index[f + 1]).applyMatrix4(world); c.fromBufferAttribute(points, index[f + 2]).applyMatrix4(world);
      let u = random(), v = random();
      if (u + v > 1) { u = 1 - u; v = 1 - v; }
      n.copy(b).sub(a).cross(c.clone().sub(a)).normalize();
      if (n.y < -0.3 && part.p[1] < 1) n.negate(); // floor moss grows up
      at.copy(a).multiplyScalar(1 - u - v).addScaledVector(b, u).addScaledVector(c, v);
      if (at.y < 0.01 && part.p[1] < 1) continue;
      turn.setFromUnitVectors(up, n.lerp(up, 0.2).normalize()).multiply(spin.setFromAxisAngle(up, random() * 6.28));
      const s = 0.8 + random() * 0.9;
      cells.get(id).push(place.compose(at, turn, size.set(s, s, s)).clone());
    }
  }
  for (const list of cells.values()) {
    if (!list.length) continue;
    const mesh = new THREE.InstancedMesh(strands, material, list.length);
    list.forEach((m, i) => mesh.setMatrixAt(i, m));
    mesh.receiveShadow = true;
    mesh.computeBoundingSphere();
    mesh.userData.far = 26;
    scene.add(mesh);
  }
}

// Thin blades are lit from above on both sides; otherwise their backs go black.
function evenlyLit(shader) {
  shader.fragmentShader = shader.fragmentShader.replace('#include <normal_fragment_begin>', '#include <normal_fragment_begin>\nnormal = normalize(vNormal);');
}

const hushSkin = {};
export function hushMaterial(kit, name) {
  const kind = name === 'HushHead' ? 'head' : name === 'HushHair' ? 'hair' : /Arm/.test(name) ? 'arm' : 'cloth';
  return (hushSkin[kind] ??= {
    head: () => new THREE.MeshStandardMaterial({ map: kit.images.HushFace, bumpMap: kit.images.HushFace, bumpScale: 1.5, roughness: 0.5 }),
    hair: () => new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.42, side: THREE.DoubleSide, color: 0x6a6a6a }),
    arm: () => new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.55 }),
    cloth: () => grainMaterial(kit, 'Fabric', { scale: 6, strength: 0.7, relief: 0.7, local: true, vertexColors: true, side: THREE.DoubleSide, color: 0x565656 }),
  }[kind]());
}

// Puddles, damp, moss stains and glass dust: soft irregular patches on the floor.
const BLOTS = {
  Water: { color: 0x0b100f, roughness: 0.03, opacity: 0.8, metalness: 0.1 }, Damp: { color: 0x0a0c0a, roughness: 0.5, opacity: 0.6 },
  Moss: { color: 0x10180a, roughness: 1, opacity: 0.85 }, Glass: { color: 0x3a4644, roughness: 0.35, opacity: 0.4 },
};
function addBlots(scene, parts) {
  const size = 256, canvas = document.createElement('canvas');
  canvas.width = canvas.height = size;
  const g = canvas.getContext('2d'), image = g.createImageData(size, size);
  const wave = (a) => 0.72 + 0.11 * Math.sin(a * 2 + 1) + 0.07 * Math.sin(a * 5 + 2.2) + 0.04 * Math.sin(a * 11 + 0.4) + 0.025 * Math.sin(a * 23);
  for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) {
    const dx = (x / size - 0.5) * 2, dy = (y / size - 0.5) * 2, edge = (wave(Math.atan2(dy, dx)) - Math.hypot(dx, dy)) / 0.16;
    const v = THREE.MathUtils.smoothstep(edge + Math.sin(x * 0.31) * Math.sin(y * 0.27) * 0.12, 0, 1) * 255, i = (y * size + x) * 4;
    image.data[i] = image.data[i + 1] = image.data[i + 2] = v; image.data[i + 3] = 255;
  }
  g.putImageData(image, 0, 0);
  const alphaMap = new THREE.CanvasTexture(canvas), batches = {};
  parts.forEach((part, i) => {
    const batch = (batches[part.n] ??= new Batch()), r = part.s[1] * 0.68, a = i * 2.4, y = part.p[1] + Math.abs(part.r[3]) * part.s[0] / 2 + 0.006 + (i % 7) * 0.0012, up = new THREE.Vector3(0, 1, 0);
    const ids = [[-1, -1], [-1, 1], [1, 1], [1, -1]].map(([u, v]) => batch.vertex(new THREE.Vector3(part.p[0] + (u * Math.cos(a) - v * Math.sin(a)) * r, y, part.p[2] + (u * Math.sin(a) + v * Math.cos(a)) * r), up, u / 2 + 0.5, v / 2 + 0.5));
    batch.quad(...ids, false);
  });
  for (const [name, batch] of Object.entries(batches)) {
    const mesh = new THREE.Mesh(batch.geometry(), new THREE.MeshStandardMaterial({ ...BLOTS[name], alphaMap, transparent: true, depthWrite: false, side: THREE.DoubleSide, polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -4, envMapIntensity: name === 'Water' ? 1.6 : 1 }));
    mesh.receiveShadow = true;
    mesh.renderOrder = name === 'Water' ? 3 : 2;
    scene.add(mesh);
  }
}

function addSign(scene, part) {
  if (!part) return;
  const canvas = document.createElement('canvas'), w = 1536, h = Math.round((w * part.s[1]) / part.s[0]);
  canvas.width = w; canvas.height = h;
  const g = canvas.getContext('2d');
  g.font = `600 ${Math.round(h * 0.5)}px "Iowan Old Style", Palatino, Georgia, serif`;
  g.textAlign = 'center'; g.textBaseline = 'middle';
  g.fillStyle = `rgb(${part.sign.color.map((c) => Math.round(c * 255)).join()})`;
  g.fillText(part.sign.text, w / 2, h / 2, w * 0.92);
  g.globalCompositeOperation = 'destination-out'; // worn away
  for (let i = 0; i < 900; i++) {
    g.globalAlpha = Math.random() * 0.8;
    g.beginPath(); g.arc(Math.random() * w, Math.random() * h, Math.random() ** 3 * 13 + 1, 0, 7); g.fill();
  }
  const map = new THREE.CanvasTexture(canvas);
  map.colorSpace = THREE.SRGBColorSpace;
  const plane = new THREE.Mesh(new THREE.PlaneGeometry(part.s[0], part.s[1]), new THREE.MeshStandardMaterial({ map, transparent: true, roughness: 0.8, depthWrite: false }));
  plane.position.set(part.p[0], part.p[1], part.p[2] + part.s[2] / 2 + 0.03);
  scene.add(plane);
}

const NOISE = `
  float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
  float noise(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }
  float clouds(vec2 p) { float a = 0.5, s = 0.0; for (int i = 0; i < 5; i++) { s += a * noise(p); p = p * 2.03 + 11.7; a *= 0.5; } return s; }`;

function addSky(world) {
  const uniforms = { time: { value: 0 }, moon: { value: new THREE.Vector3(0.42, 0.5, 0.75).normalize() } };
  const material = new THREE.ShaderMaterial({
    side: THREE.BackSide, depthWrite: false, fog: false, uniforms,
    vertexShader: 'varying vec3 d; void main() { d = position; gl_Position = projectionMatrix * vec4(mat3(viewMatrix) * position, 1.0); gl_Position.z = gl_Position.w * 0.9999; }',
    fragmentShader: `varying vec3 d; uniform float time; uniform vec3 moon; ${NOISE}
      void main() {
        vec3 v = normalize(d); float up = max(v.y, 0.0);
        vec3 c = mix(vec3(0.020, 0.034, 0.033), vec3(0.004, 0.008, 0.011), smoothstep(0.0, 0.7, up));
        float m = max(dot(v, moon), 0.0);
        float cloud = clouds(v.xz / (up + 0.18) * 1.1 + time * 0.006);
        float cover = smoothstep(0.32, 0.72, cloud);
        c += vec3(0.75, 0.9, 0.86) * (smoothstep(0.9991, 0.9994, m) * 1.6 * (1.0 - cover * 0.85) + pow(m, 260.0) * 0.16 + pow(m, 22.0) * 0.035 * (0.4 + cover));
        c = mix(c, vec3(0.026, 0.040, 0.039) * (0.5 + m * m * 1.4), cover * 0.75 * smoothstep(0.02, 0.3, up));
        c += step(0.9988, hash(floor(v.xz / (up + 0.3) * 520.0))) * (1.0 - cover) * smoothstep(0.1, 0.5, up) * 0.3;
        gl_FragColor = vec4(c, 1.0);
      }`,
  });
  const dome = new THREE.Mesh(new THREE.SphereGeometry(400, 32, 20), material);
  dome.frustumCulled = false;
  dome.renderOrder = -10;
  world.scene.add(dome);
  world.sky = uniforms;
  world.scene.fog = new THREE.FogExp2(new THREE.Color(0.016, 0.027, 0.026), 0.0125);
}

// Knee-high grass and litter around the path, only outside.
function addGrass(kit, scene, parts) {
  const blades = 9, position = [], normal = [], color = [], index = [];
  let seed = 11;
  const random = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  for (let i = 0; i < blades; i++) {
    const a = random() * 6.28, r = random() * 0.42, x = Math.cos(a) * r, z = Math.sin(a) * r, lean = 0.2 + random() * 0.5, h = 0.55 + random() * 0.75, turn = random() * 6.28, w = 0.035 + random() * 0.025;
    const cx = Math.cos(turn), cz = Math.sin(turn), start = position.length / 3;
    for (let k = 0; k <= 3; k++) {
      const t = k / 3, bend = lean * t * t * h, wide = w * (1 - t * 0.92);
      for (const side of [-1, 1]) {
        position.push(x + cx * bend + -cz * wide * side, h * t, z + cz * bend + cx * wide * side);
        normal.push(cx * 0.4, 0.9, cz * 0.4);
        const shade = 0.25 + t * 0.75;
        color.push(0.052 * shade, 0.075 * shade, 0.026 * shade);
      }
      if (k < 3) { const b = start + k * 2; index.push(b, b + 1, b + 2, b + 1, b + 3, b + 2); }
    }
  }
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute('position', new THREE.Float32BufferAttribute(position, 3));
  geometry.setAttribute('normal', new THREE.Float32BufferAttribute(normal, 3));
  geometry.setAttribute('color', new THREE.Float32BufferAttribute(color, 3));
  geometry.setIndex(index);
  const time = (kit.time ??= { value: 0 }), material = new THREE.MeshStandardMaterial({ vertexColors: true, side: THREE.DoubleSide, roughness: 0.85 });
  material.onBeforeCompile = (shader) => {
    evenlyLit(shader);
    shader.uniforms.grassTime = time;
    shader.vertexShader = shader.vertexShader.replace('#include <common>', '#include <common>\nuniform float grassTime;')
      .replace('#include <begin_vertex>', `#include <begin_vertex>
        { vec3 o = instanceMatrix[3].xyz; float g = sin(grassTime * 1.3 + o.x * 0.35 + o.z * 0.27) + 0.5 * sin(grassTime * 2.9 + o.x); transformed.xz += vec2(0.05, 0.03) * g * position.y * position.y; }`);
  };
  const paths = parts.filter((p) => p.f === 'Forest' && p.n === 'Path').map((p) => [p.p[0], p.p[2], p.s[1] / 2 - 1.2]);
  const cells = new Map(), matrix = new THREE.Matrix4(), turn = new THREE.Quaternion(), up = new THREE.Vector3(0, 1, 0), at = new THREE.Vector3(), scale = new THREE.Vector3();
  for (let i = 0; i < 15000; i++) {
    const x = (random() - 0.5) * 130, z = 63 + random() * 145;
    if (paths.some(([px, pz, r]) => (px - x) ** 2 + (pz - z) ** 2 < r * r * (0.6 + random() * 0.5))) continue;
    if (Math.sin(x * 0.19) + Math.sin(z * 0.23 + x * 0.05) + random() * 1.6 < 0.35) continue; // clumps and bare patches
    const id = `${Math.floor(x / 34)}|${Math.floor(z / 34)}`, s = 0.75 + random() * 0.9;
    matrix.compose(at.set(x, -0.38, z), turn.setFromAxisAngle(up, random() * 6.28), scale.set(s * 1.2, s, s * 1.2));
    if (!cells.has(id)) cells.set(id, []);
    cells.get(id).push(matrix.clone());
  }
  for (const list of cells.values()) {
    const mesh = new THREE.InstancedMesh(geometry, material, list.length);
    list.forEach((m, i) => mesh.setMatrixAt(i, m));
    mesh.receiveShadow = true;
    mesh.computeBoundingSphere();
    mesh.userData.far = 48;
    scene.add(mesh);
  }
}

// Moonlight hanging in the air under each window.
function addShafts(world) {
  const uniforms = { time: { value: 0 } };
  world.air = uniforms;
  const position = [], along = [], side = [], uv = [], index = [];
  for (const part of world.shafts) {
    const a = part.at.ShaftTop.p, b = part.at.ShaftBottom.p, d = [b[0] - a[0], b[1] - a[1], b[2] - a[2]], start = position.length / 3;
    for (const [p, w, v] of [[a, 2.5, 0], [b, 3.75, 1]]) for (const s of [-1, 1]) {
      position.push(...p); along.push(...d); side.push(s * w); uv.push(s * 0.5 + 0.5, v);
    }
    index.push(start, start + 1, start + 2, start + 1, start + 3, start + 2);
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(position, 3));
  g.setAttribute('along', new THREE.Float32BufferAttribute(along, 3));
  g.setAttribute('side', new THREE.Float32BufferAttribute(side, 1));
  g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
  g.setIndex(index);
  const mesh = new THREE.Mesh(g, new THREE.ShaderMaterial({
    uniforms, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, side: THREE.DoubleSide,
    vertexShader: `attribute vec3 along; attribute float side; varying vec2 vUv; varying float vGap; varying vec3 vAt;
      void main() { vUv = uv; vec3 view = cameraPosition - position; vec3 s = normalize(cross(along, view)); vec3 p = position + s * side; vAt = p; vGap = length(cameraPosition - p); gl_Position = projectionMatrix * viewMatrix * vec4(p, 1.0); }`,
    fragmentShader: `varying vec2 vUv; varying float vGap; varying vec3 vAt; uniform float time; ${NOISE}
      void main() { float edge = pow(sin(vUv.x * 3.14159), 2.0); float fade = smoothstep(0.0, 0.12, vUv.y) * (1.0 - smoothstep(0.45, 1.0, vUv.y));
        float mist = 0.55 + 0.7 * clouds(vAt.xy * 0.35 + vAt.z * 0.3 + vec2(time * 0.05, -time * 0.03));
        gl_FragColor = vec4(vec3(0.42, 0.62, 0.57) * edge * fade * mist * 0.075 * smoothstep(1.0, 7.0, vGap) * exp(-vGap * 0.012), 1.0); }`,
  }));
  mesh.frustumCulled = false;
  mesh.renderOrder = 4;
  world.scene.add(mesh);
}

// Motes that only show inside the flashlight beam.
function addDust(world) {
  const n = 900, box = 26, position = new Float32Array(n * 3);
  for (let i = 0; i < n * 3; i++) position[i] = Math.random() * box;
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.BufferAttribute(position, 3));
  const uniforms = { time: { value: 0 }, eye: { value: new THREE.Vector3() }, aim: { value: new THREE.Vector3(0, 0, -1) }, lit: { value: 1 }, size: { value: 1 } };
  const dust = new THREE.Points(g, new THREE.ShaderMaterial({
    uniforms, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending,
    vertexShader: `uniform float time; uniform vec3 eye; uniform vec3 aim; uniform float lit; uniform float size; varying float glow;
      void main() {
        vec3 drift = vec3(sin(time * 0.21 + position.y), -time * 0.09 + sin(time * 0.17 + position.x * 2.0) * 0.3, cos(time * 0.19 + position.x));
        vec3 p = eye + mod(position + drift - eye, ${box}.0) - ${box / 2}.0;
        vec3 v = p - eye; float d = length(v);
        glow = lit * smoothstep(0.90, 0.985, dot(v / d, aim)) * smoothstep(0.8, 2.5, d) * (1.0 - smoothstep(6.0, 13.0, d));
        gl_Position = projectionMatrix * viewMatrix * vec4(p, 1.0); gl_PointSize = size * (1.6 + 2.6 * fract(position.x * 7.3)) / max(gl_Position.w, 0.5); }`,
    fragmentShader: 'varying float glow; void main() { float r = length(gl_PointCoord - 0.5) * 2.0; gl_FragColor = vec4(vec3(1.0, 0.94, 0.8) * glow * 0.5 * smoothstep(1.0, 0.0, r), 1.0); }',
  }));
  dust.frustumCulled = false;
  dust.renderOrder = 5;
  world.scene.add(dust);
  world.dust = uniforms;
}
