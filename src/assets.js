// Loads the map, textures and sculpted models, and turns them into three.js materials and geometry.
import * as THREE from 'three';

const BASE = import.meta.env.BASE_URL;
const json = async (path) => {
  const response = await fetch(BASE + path);
  if (!response.ok) throw new Error(`${path}: ${response.status}`);
  return response.json();
};

// Roblox material name -> texture set
const SET_FOR = {
  Brick: 'Brick', Cardboard: 'Cardboard', CeramicTiles: 'CeramicTiles', Concrete: 'Concrete', CorrodedMetal: 'CorrodedMetal',
  DiamondPlate: 'DiamondPlate', Fabric: 'Fabric', Grass: 'Moss', LeafyGrass: 'Moss', Ground: 'Ground', Leather: 'Leather',
  Marble: 'Marble', Metal: 'Metal', Plaster: 'Plaster', Slate: 'Concrete', Wood: 'Wood', WoodPlanks: 'WoodPlanks',
};
// metalness, how strongly the relief shows, and how far the map's own colour replaces the photo's
const LOOK = {
  CorrodedMetal: { metal: 0.35, relief: 1.2, tint: 0.75 }, Metal: { metal: 0.45, relief: 0.9, tint: 0.8 }, DiamondPlate: { metal: 0.6, relief: 1, tint: 0.7 },
  Brick: { relief: 1.3, tint: 0.55 }, Plaster: { relief: 1.1, tint: 0.95 }, Concrete: { relief: 1, tint: 0.85 }, Wood: { relief: 0.9, tint: 0.7 },
  WoodPlanks: { relief: 0.9, tint: 0.8 }, CeramicTiles: { relief: 0.8, tint: 1, rough: 1 }, Marble: { relief: 0.5, tint: 0.8 }, ForestFloor: { relief: 1.4, tint: 0.55 },
  Cardboard: { relief: 0.22, tint: 0.9 }, Ground: { relief: 1.4, tint: 0.5 }, Moss: { relief: 1.5, tint: 0.85 },
};

export async function loadAssets(onProgress) {
  const manager = new THREE.LoadingManager();
  let settled = 0, known = 1;
  const tick = () => onProgress(Math.min(1, ++settled / known));
  const [map, items, rooms, sets, models] = await Promise.all(
    ['data/map.json', 'data/items.json', 'data/rooms.json', 'textures/index.json', 'models/index.json'].map(json));
  const textures = new THREE.TextureLoader(manager), jobs = [];
  const texture = (name, srgb, extension = 'jpg') => {
    known++;
    const job = textures.loadAsync(`${BASE}textures/${name}.${extension}`).then((t) => {
      t.wrapS = t.wrapT = THREE.RepeatWrapping;
      t.anisotropy = 8;
      if (srgb) t.colorSpace = THREE.SRGBColorSpace;
      tick();
      return t;
    });
    jobs.push(job);
    return job;
  };
  const sources = {};
  for (const name of Object.keys(sets)) sources[name] = Promise.all([texture(`${name}_color`, true), texture(`${name}_normal`), texture(`${name}_rough`)]);
  const images = {};
  for (const name of ['Peeling', 'Grime', 'HushFace']) images[name] = texture(name, true, 'png');
  const meshes = {};
  for (const [name, info] of Object.entries(models)) {
    known++;
    meshes[name] = fetch(`${BASE}models/${name}.bin`).then((r) => r.arrayBuffer()).then((buffer) => { tick(); return sculpt(buffer, info); });
    jobs.push(meshes[name]);
  }
  await Promise.all(jobs);
  const resolved = async (table) => Object.fromEntries(await Promise.all(Object.entries(table).map(async ([k, v]) => [k, await v])));
  const kit = { map, items, rooms, sets, models, textures: await resolved(sources), images: await resolved(images), meshes: await resolved(meshes), materials: {} };
  images.HushFace.then((t) => { t.flipY = false; });
  kit.images.HushFace.flipY = false;
  kit.images.HushFace.needsUpdate = true;
  return kit;
}

// Unit-sized geometry centred on the origin; callers scale it.
function sculpt(buffer, info) {
  const n = info.vertices, geometry = new THREE.BufferGeometry(), looks = info.textured ? 2 : 3;
  geometry.setAttribute('position', new THREE.BufferAttribute(new Float32Array(buffer, 0, n * 3), 3));
  geometry.setAttribute(info.textured ? 'uv' : 'color', new THREE.BufferAttribute(new Float32Array(buffer, n * 12, n * looks), looks));
  geometry.setIndex(new THREE.BufferAttribute(new Uint32Array(buffer, n * (3 + looks) * 4, info.indices), 1));
  // Normals are worked out at true proportions, then squeezed back to match the unit box.
  const [x, y, z] = info.size;
  geometry.scale(x, y, z);
  geometry.computeVertexNormals();
  geometry.scale(1 / x, 1 / y, 1 / z);
  geometry.userData = info;
  return geometry;
}

export const setFor = (part) => {
  if (part.f === 'Forest' && part.n === 'Ground') return 'ForestFloor';
  if (part.f === 'Forest' && part.m === 'Slate') return 'Bark';
  return SET_FOR[part.m] ?? 'Smooth';
};

// Vertex colour that turns the photo texture into the colour the map asked for.
export function tintFor(kit, set, color, out) {
  const linear = new THREE.Color().setRGB(...color, THREE.SRGBColorSpace);
  if (set === 'Smooth') return out.set(linear.r, linear.g, linear.b);
  const mean = kit.sets[set].mean, tint = LOOK[set]?.tint ?? 0.85;
  const light = (linear.r + linear.g + linear.b) / Math.max(0.02, mean[0] + mean[1] + mean[2]);
  const each = [linear.r, linear.g, linear.b].map((c, i) => Math.min(6, (c / Math.max(0.03, mean[i])) * tint + light * (1 - tint)));
  return out.set(...each);
}

export function surfaceMaterial(kit, set, options = {}) {
  const id = set + JSON.stringify(options);
  if (kit.materials[id]) return kit.materials[id];
  const look = LOOK[set] ?? {};
  const material = new THREE.MeshStandardMaterial({ vertexColors: true, metalness: look.metal ?? 0, roughness: look.rough ?? 1, ...options });
  if (set !== 'Smooth') {
    const [map, normalMap, roughnessMap] = kit.textures[set];
    Object.assign(material, { map, normalMap, roughnessMap });
    material.normalScale.setScalar(look.relief ?? 1);
  } else material.roughness = options.roughness ?? 0.7;
  return (kit.materials[id] = material);
}

// Sculpted models have painted vertices but no unwrapping, so fine grain is projected from three sides.
export function grainMaterial(kit, set, { scale = 0.3, strength = 0.8, relief = 0.8, local = false, sway = 0, ...options } = {}) {
  const material = new THREE.MeshStandardMaterial({ roughness: 0.92, ...options });
  const [color, normal] = kit.textures[set], mean = new THREE.Vector3(...kit.sets[set].mean);
  material.onBeforeCompile = (shader) => {
    Object.assign(shader.uniforms, { grainMap: { value: color }, grainNormal: { value: normal }, grainMean: { value: mean }, grainTime: kit.time ??= { value: 0 } });
    shader.vertexShader = shader.vertexShader
      .replace('#include <common>', '#include <common>\nvarying vec3 vGrainAt; varying vec3 vGrainFacing; uniform float grainTime;')
      .replace('#include <project_vertex>', `
        vec4 grainAt = vec4(transformed, 1.0); vec3 grainFacing = objectNormal;
        ${local ? '' : `
        #ifdef USE_INSTANCING
          grainAt = instanceMatrix * grainAt;
          mat3 grainTurn = mat3(instanceMatrix);
          grainFacing = grainTurn * (grainFacing / vec3(dot(grainTurn[0], grainTurn[0]), dot(grainTurn[1], grainTurn[1]), dot(grainTurn[2], grainTurn[2])));
        #endif
        grainAt = modelMatrix * grainAt;`}
        vGrainAt = grainAt.xyz; vGrainFacing = grainFacing;
        ${sway ? `transformed.x += sin(grainTime * 0.9 + grainAt.x * 0.21 + grainAt.z * 0.17) * ${sway.toFixed(4)} * max(0.0, position.y + 0.5);` : ''}
        #include <project_vertex>`);
    shader.fragmentShader = shader.fragmentShader
      .replace('#include <common>', `#include <common>
        varying vec3 vGrainAt; varying vec3 vGrainFacing; uniform sampler2D grainMap; uniform sampler2D grainNormal; uniform vec3 grainMean;
        ${local ? 'uniform mat3 normalMatrix;' : ''}
        vec3 grainSides() { vec3 w = pow(abs(normalize(vGrainFacing)) + 1e-4, vec3(4.0)); return w / (w.x + w.y + w.z); }`)
      .replace('#include <color_fragment>', `#include <color_fragment>
        { vec3 w = grainSides(), p = vGrainAt * ${scale.toFixed(4)};
          vec3 g = texture2D(grainMap, p.zy).rgb * w.x + texture2D(grainMap, p.xz).rgb * w.y + texture2D(grainMap, p.xy).rgb * w.z;
          float l = dot(g, vec3(0.3333)) / dot(grainMean, vec3(0.3333));
          diffuseColor.rgb *= mix(1.0, l, ${strength.toFixed(3)}); }`)
      .replace('#include <normal_fragment_maps>', `#include <normal_fragment_maps>
        { vec3 w = grainSides(), p = vGrainAt * ${scale.toFixed(4)};
          vec2 a = texture2D(grainNormal, p.zy).xy * 2.0 - 1.0, b = texture2D(grainNormal, p.xz).xy * 2.0 - 1.0, c = texture2D(grainNormal, p.xy).xy * 2.0 - 1.0;
          vec3 bend = vec3(0.0, a.y, a.x) * w.x + vec3(b.x, 0.0, b.y) * w.y + vec3(c.x, c.y, 0.0) * w.z;
          normal = normalize(normal + ${local ? 'normalMatrix * bend' : '(viewMatrix * vec4(bend, 0.0)).xyz'} * ${relief.toFixed(3)}); }`);
  };
  material.customProgramCacheKey = () => `grain ${scale} ${strength} ${relief} ${local} ${sway}`;
  return material;
}
