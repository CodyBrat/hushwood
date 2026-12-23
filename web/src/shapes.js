// Turns map parts into merged geometry, so thousands of pieces draw in a few hundred calls.
import * as THREE from 'three';

export function matrixOf(part, target = new THREE.Matrix4()) {
  const [a, b, c, d, e, f, g, h, i] = part.r, [x, y, z] = part.p;
  return target.set(a, b, c, x, d, e, f, y, g, h, i, z, 0, 0, 0, 1);
}

export class Batch {
  constructor() { this.position = []; this.normal = []; this.uv = []; this.color = []; this.index = []; }
  get empty() { return !this.index.length; }
  geometry() {
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(this.position, 3));
    g.setAttribute('normal', new THREE.Float32BufferAttribute(this.normal, 3));
    g.setAttribute('uv', new THREE.Float32BufferAttribute(this.uv, 2));
    if (this.color.length) g.setAttribute('color', new THREE.Float32BufferAttribute(this.color, 3));
    g.setIndex(this.index);
    return g;
  }
  vertex(p, n, u, v, tint) {
    this.position.push(p.x, p.y, p.z);
    this.normal.push(n.x, n.y, n.z);
    this.uv.push(u, v);
    if (tint) this.color.push(tint.x, tint.y, tint.z);
    return this.position.length / 3 - 1;
  }

  // options: tile (studs per texture repeat), tint, grain (run the texture along the long side), bevel, base (matrix)
  add(part, { tile = 8, tint, grain = false, bevel = 0, base = null }) {
    const world = matrixOf(part), place = base ? base.clone().multiply(world) : world;
    const turn = new THREE.Matrix3().setFromMatrix4(place);
    // textures line up in world space, so neighbouring walls join without a seam
    const axes = [0, 1, 2].map((i) => new THREE.Vector3().setFromMatrixColumn(world, i));
    const centre = new THREE.Vector3(...part.p), shift = axes.map((a) => a.dot(centre));
    const point = new THREE.Vector3(), normal = new THREE.Vector3();
    const put = (local, facing, u, v) => this.vertex(point.copy(local).applyMatrix4(place), normal.copy(facing).applyMatrix3(turn).normalize(), u / tile, v / tile, tint);
    if (part.k === 'cylinder') this.cylinder(part, put, shift);
    else if (part.k === 'sphere') this.sphere(part, put);
    else this.box(part, put, shift, grain, bevel);
  }

  box(part, put, shift, grain, bevel) {
    const half = part.s.map((n) => n / 2), cut = Math.min(bevel, ...half.map((h) => h * 0.45));
    const corner = {}; // face vertices by axis, side and the two corner signs
    const local = new THREE.Vector3(), facing = new THREE.Vector3();
    for (let axis = 0; axis < 3; axis++) {
      let [ua, va] = axis === 0 ? [2, 1] : axis === 1 ? [0, 2] : [0, 1];
      if (grain && half[va] > half[ua]) [ua, va] = [va, ua];
      const others = [0, 1, 2].filter((i) => i !== axis);
      for (const side of [-1, 1]) {
        facing.set(0, 0, 0).setComponent(axis, side);
        for (const a of [-1, 1]) for (const b of [-1, 1]) {
          local.setComponent(axis, side * half[axis]);
          local.setComponent(others[0], a * (half[others[0]] - cut));
          local.setComponent(others[1], b * (half[others[1]] - cut));
          corner[`${axis}${side}${a}${b}`] = put(local, facing, local.getComponent(ua) + shift[ua], local.getComponent(va) + shift[va]);
        }
        const q = (a, b) => corner[`${axis}${side}${a}${b}`];
        // winding: cross(others0, others1) points along +axis for axis 0 and 2, along -axis for 1
        const flip = (axis === 1 ? -1 : 1) * side < 0;
        this.quad(q(-1, -1), q(1, -1), q(1, 1), q(-1, 1), flip);
      }
    }
    if (!cut) return;
    const at = (axis, signs) => { const o = [0, 1, 2].filter((i) => i !== axis); return corner[`${axis}${signs[axis]}${signs[o[0]]}${signs[o[1]]}`]; };
    for (let edge = 0; edge < 3; edge++) { // rounded edges running along `edge`
      const [m, n] = [0, 1, 2].filter((i) => i !== edge);
      for (const sm of [-1, 1]) for (const sn of [-1, 1]) {
        const lo = [0, 0, 0], hi = [0, 0, 0];
        lo[edge] = -1; hi[edge] = 1; lo[m] = hi[m] = sm; lo[n] = hi[n] = sn;
        this.quad(at(m, lo), at(m, hi), at(n, hi), at(n, lo), (edge === 1 ? -1 : 1) * sm * sn > 0);
      }
    }
    for (const x of [-1, 1]) for (const y of [-1, 1]) for (const z of [-1, 1]) {
      const s = [x, y, z], [a, b, c] = [at(0, s), at(1, s), at(2, s)];
      if (x * y * z > 0) this.index.push(a, b, c); else this.index.push(a, c, b);
    }
  }
  quad(a, b, c, d, flip) {
    if (flip) this.index.push(a, c, b, a, d, c); else this.index.push(a, b, c, a, c, d);
  }

  // Roblox cylinders lie along X.
  cylinder(part, put, shift) {
    const h = part.s[0] / 2, r = part.s[1] / 2, n = r > 1.2 ? 28 : r > 0.2 ? 18 : 10;
    const local = new THREE.Vector3(), facing = new THREE.Vector3(), ring = [];
    for (let i = 0; i <= n; i++) {
      const a = (i / n) * Math.PI * 2, y = Math.cos(a), z = Math.sin(a);
      facing.set(0, y, z);
      ring.push([put(local.set(-h, y * r, z * r), facing, -h + shift[0], a * r), put(local.set(h, y * r, z * r), facing, h + shift[0], a * r)]);
    }
    for (let i = 0; i < n; i++) this.quad(ring[i][0], ring[i][1], ring[i + 1][1], ring[i + 1][0], true);
    for (const side of [-1, 1]) {
      facing.set(side, 0, 0);
      const middle = put(local.set(side * h, 0, 0), facing, shift[2], shift[1]), rim = [];
      for (let i = 0; i <= n; i++) {
        const a = (i / n) * Math.PI * 2, y = Math.cos(a) * r, z = Math.sin(a) * r;
        rim.push(put(local.set(side * h, y, z), facing, z + shift[2], y + shift[1]));
      }
      for (let i = 0; i < n; i++) if (side > 0) this.index.push(middle, rim[i], rim[i + 1]); else this.index.push(middle, rim[i + 1], rim[i]);
    }
  }

  sphere(part, put) {
    const [x, y, z] = part.s.map((n) => n / 2), across = 14, down = 9, rows = [];
    const local = new THREE.Vector3(), facing = new THREE.Vector3();
    for (let j = 0; j <= down; j++) {
      const row = [], b = (j / down) * Math.PI;
      for (let i = 0; i <= across; i++) {
        const a = (i / across) * Math.PI * 2, s = Math.sin(b);
        const n = [Math.cos(a) * s, Math.cos(b), Math.sin(a) * s];
        facing.set(n[0] / x, n[1] / y, n[2] / z).normalize();
        row.push(put(local.set(n[0] * x, n[1] * y, n[2] * z), facing, a * Math.max(x, z), b * y));
      }
      rows.push(row);
    }
    for (let j = 0; j < down; j++) for (let i = 0; i < across; i++) this.quad(rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j + 1][i], false);
  }

  // A thin painted layer over one face of a part: peeling paint, grime.
  overlay(part, layer) {
    const [axis, side] = { Right: [0, 1], Left: [0, -1], Top: [1, 1], Bottom: [1, -1], Back: [2, 1], Front: [2, -1] }[layer.face];
    const world = matrixOf(part), turn = new THREE.Matrix3().setFromMatrix4(world), half = part.s.map((n) => n / 2);
    const [ua, va] = axis === 0 ? [2, 1] : axis === 1 ? [0, 2] : [0, 1], others = [0, 1, 2].filter((i) => i !== axis);
    const local = new THREE.Vector3(), normal = new THREE.Vector3().setComponent(axis, side).applyMatrix3(turn), ids = [];
    for (const [a, b] of [[-1, -1], [1, -1], [1, 1], [-1, 1]]) {
      local.setComponent(axis, side * (half[axis] + 0.012));
      local.setComponent(others[0], a * half[others[0]]);
      local.setComponent(others[1], b * half[others[1]]);
      const u = (local.getComponent(ua) + half[ua] + layer.u) / layer.tile, v = (local.getComponent(va) + half[va] + layer.v) / layer.tile;
      ids.push(this.vertex(local.clone().applyMatrix4(world), normal, u, v));
    }
    this.quad(...ids, (axis === 1 ? -1 : 1) * side < 0);
  }
}
