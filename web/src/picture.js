// The camera's picture: renderer, contact shadows, glow, film grade, and quality that adapts to the computer.
import * as THREE from 'three';
import { EffectComposer } from 'three/addons/postprocessing/EffectComposer.js';
import { RenderPass } from 'three/addons/postprocessing/RenderPass.js';
import { ShaderPass } from 'three/addons/postprocessing/ShaderPass.js';
import { OutputPass } from 'three/addons/postprocessing/OutputPass.js';
import { UnrealBloomPass } from 'three/addons/postprocessing/UnrealBloomPass.js';
import { GTAOPass } from 'three/addons/postprocessing/GTAOPass.js';

const LEVELS = [
  { name: 'Low', ratio: 0.8, ao: false, bloom: false, torch: 512 },
  { name: 'Medium', ratio: 1, ao: false, bloom: true, torch: 1024 },
  { name: 'High', ratio: 1.35, ao: true, bloom: true, torch: 1024 },
];

const Grade = {
  uniforms: { tDiffuse: { value: null }, time: { value: 0 }, dread: { value: 0 }, pulse: { value: 0 }, still: { value: 0 } },
  vertexShader: 'varying vec2 vUv; void main() { vUv = uv; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }',
  fragmentShader: `varying vec2 vUv; uniform sampler2D tDiffuse; uniform float time, dread, pulse, still;
    float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
    void main() {
      vec2 m = vUv - 0.5; float r = dot(m, m);
      vec2 split = m * r * (0.003 + 0.014 * dread) * (1.0 - still);
      vec3 c = vec3(texture2D(tDiffuse, vUv - split).r, texture2D(tDiffuse, vUv).g, texture2D(tDiffuse, vUv + split).b);
      float l = dot(c, vec3(0.299, 0.587, 0.114));
      c = mix(vec3(l), c, 0.86 - 0.35 * dread);
      c *= vec3(0.965, 1.0, 0.965);
      c = c * c * (3.0 - 2.0 * c) * 0.22 + c * 0.78;
      c *= 1.0 - smoothstep(0.1, 0.75 - 0.3 * dread, r) * (0.5 + 0.45 * dread) - pulse * smoothstep(0.02, 0.4, r);
      float grain = hash(gl_FragCoord.xy + fract(time * 7.13) * 431.0) - 0.5;
      c += grain * (0.045 - 0.025 * l) * (1.0 + dread * 0.5);
      gl_FragColor = vec4(max(c, 0.0), 1.0);
    }`,
};

export class Picture {
  constructor(canvas, scene, camera, quality) {
    const renderer = (this.renderer = new THREE.WebGLRenderer({ canvas, antialias: false, powerPreference: 'high-performance' }));
    renderer.toneMapping = THREE.ACESFilmicToneMapping;
    renderer.toneMappingExposure = 1.12;
    renderer.shadowMap.enabled = true;
    renderer.shadowMap.type = THREE.PCFShadowMap;
    renderer.info.autoReset = false;
    scene.environment = nightEnvironment(renderer);
    scene.environmentIntensity = 0.22;
    const target = new THREE.WebGLRenderTarget(4, 4, { type: THREE.HalfFloatType, samples: 4 });
    this.composer = new EffectComposer(renderer, target);
    this.composer.addPass(new RenderPass(scene, camera));
    this.ao = new GTAOPass(scene, camera, 4, 4);
    this.ao.updateGtaoMaterial({ radius: 1.6, distanceExponent: 1.4, thickness: 1.4, scale: 1.15, samples: 12 });
    this.ao.blendIntensity = 0.95;
    this.bloom = new UnrealBloomPass(new THREE.Vector2(4, 4), 0.34, 0.65, 1.1);
    this.grade = new ShaderPass(Grade);
    for (const pass of [this.ao, this.bloom, new OutputPass(), this.grade]) this.composer.addPass(pass);
    this.camera = camera;
    this.lights = null;
    this.automatic = true;
    this.slow = 0;
    this.level = 2;
    this.setQuality(quality);
    addEventListener('resize', () => this.resize());
  }
  setQuality(name) {
    this.automatic = name === 'Auto';
    const i = LEVELS.findIndex((l) => l.name === name);
    this.apply(i < 0 ? 2 : i);
  }
  apply(level) {
    this.level = level;
    const l = LEVELS[level];
    this.ao.enabled = l.ao;
    this.bloom.enabled = l.bloom;
    this.slow = 0;
    this.resize();
  }
  resize() {
    const w = innerWidth, h = innerHeight, ratio = Math.min(devicePixelRatio, LEVELS[this.level].ratio);
    this.renderer.setPixelRatio(ratio);
    this.renderer.setSize(w, h);
    this.composer.setPixelRatio(ratio);
    this.composer.setSize(w, h);
    this.camera.aspect = w / h;
    this.camera.updateProjectionMatrix();
  }
  // Drops a level only after several seconds of clearly slow frames.
  watch(raw) {
    if (!this.automatic || document.hidden || raw > 0.5) return;
    this.slow = Math.max(0, this.slow + (raw > 1 / 42 ? raw : -raw * 0.7));
    if (this.slow > 3.5 && this.level > 0) this.apply(this.level - 1);
  }
  render(time, dread, pulse, still) {
    Object.assign(this.grade.uniforms.time, { value: time });
    this.grade.uniforms.dread.value = dread;
    this.grade.uniforms.pulse.value = pulse;
    this.grade.uniforms.still.value = still ? 1 : 0;
    this.renderer.info.reset();
    this.composer.render();
  }
}

// A dim night sky for wet floors, tiles and metal to reflect.
function nightEnvironment(renderer) {
  const scene = new THREE.Scene();
  scene.add(new THREE.Mesh(new THREE.SphereGeometry(10, 24, 16), new THREE.ShaderMaterial({
    side: THREE.BackSide,
    vertexShader: 'varying vec3 d; void main() { d = position; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }',
    fragmentShader: 'varying vec3 d; void main() { vec3 v = normalize(d); vec3 c = mix(vec3(0.05, 0.06, 0.05), vec3(0.20, 0.28, 0.26), smoothstep(-0.2, 0.9, v.y)); c += vec3(1.6, 1.9, 1.8) * pow(max(dot(v, normalize(vec3(0.4, 0.5, 0.75))), 0.0), 40.0); gl_FragColor = vec4(c, 1.0); }',
  })));
  const maker = new THREE.PMREMGenerator(renderer), map = maker.fromScene(scene, 0.02).texture;
  maker.dispose();
  return map;
}
