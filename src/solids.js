// Collision, sight lines and walking routes over the map's solid boxes. No graphics in here.
export const flatGap = (a, b) => Math.hypot(a.x - b.x, a.z - b.z);

// One solid box. r is the row-major rotation, so its columns are the box's own axes.
function solidFrom(part) {
  const [hx, hy, hz] = part.s.map((n) => n / 2), r = part.r;
  const ex = Math.abs(r[0]) * hx + Math.abs(r[1]) * hy + Math.abs(r[2]) * hz;
  const ey = Math.abs(r[3]) * hx + Math.abs(r[4]) * hy + Math.abs(r[5]) * hz;
  const ez = Math.abs(r[6]) * hx + Math.abs(r[7]) * hy + Math.abs(r[8]) * hz;
  const [x, y, z] = part.p;
  return { part, x, y, z, hx, hy, hz, r, ex, ey, ez, low: y - ey, high: y + ey, on: true };
}

const CELL = 8;
const key = (cx, cz) => cx * 4096 + cz;

export class Solids {
  constructor(parts) {
    this.all = [];
    this.cells = new Map();
    for (const part of parts) if (part.solid) this.add(part);
    this.floors = parts.filter((p) => p.a?.Surface && p.a.Surface !== 'Floor').map(solidFrom);
  }
  add(part) {
    const solid = solidFrom(part);
    this.all.push(solid);
    for (let cx = Math.floor((solid.x - solid.ex) / CELL); cx <= Math.floor((solid.x + solid.ex) / CELL); cx++)
      for (let cz = Math.floor((solid.z - solid.ez) / CELL); cz <= Math.floor((solid.z + solid.ez) / CELL); cz++) {
        const k = key(cx, cz);
        if (!this.cells.has(k)) this.cells.set(k, []);
        this.cells.get(k).push(solid);
      }
    return solid;
  }
  of(part) { return this.all.find((s) => s.part === part); }

  // Pushes a standing circle out of everything solid between knee and head height.
  slide(position, radius, head) {
    for (let pass = 0; pass < 4; pass++) {
      let moved = false;
      const seen = new Set();
      for (let cx = Math.floor((position.x - radius) / CELL); cx <= Math.floor((position.x + radius) / CELL); cx++)
        for (let cz = Math.floor((position.z - radius) / CELL); cz <= Math.floor((position.z + radius) / CELL); cz++)
          for (const s of this.cells.get(key(cx, cz)) ?? []) {
            if (!s.on || seen.has(s) || s.high <= 0.7 || s.low >= head) continue;
            seen.add(s);
            if (Math.abs(position.x - s.x) > s.ex + radius || Math.abs(position.z - s.z) > s.ez + radius) continue;
            if (pushOut(position, s, radius)) moved = true;
          }
      if (!moved) return;
    }
  }

  // Is the straight line between two points free of solid boxes?
  clear(from, to) {
    const dx = to.x - from.x, dy = to.y - from.y, dz = to.z - from.z;
    const x0 = Math.min(from.x, to.x), x1 = Math.max(from.x, to.x), y0 = Math.min(from.y, to.y), y1 = Math.max(from.y, to.y);
    const z0 = Math.min(from.z, to.z), z1 = Math.max(from.z, to.z);
    for (const s of this.all) {
      if (!s.on || s.x - s.ex > x1 || s.x + s.ex < x0 || s.high < y0 || s.low > y1 || s.z - s.ez > z1 || s.z + s.ez < z0) continue;
      if (rayBox(from, dx, dy, dz, s) !== false) return false;
    }
    return true;
  }

  // How far you can look along a unit direction before something solid.
  distance(from, dir, max) {
    let best = max;
    for (const s of this.all) {
      if (!s.on) continue;
      const along = (s.x - from.x) * dir.x + (s.y - from.y) * dir.y + (s.z - from.z) * dir.z, size = Math.hypot(s.hx, s.hy, s.hz);
      if (along < -size || along > best + size) continue;
      const hit = rayBox(from, dir.x * best, dir.y * best, dir.z * best, s);
      if (hit !== false) best *= hit;
    }
    return best;
  }

  surfaceAt(x, z) {
    let best = 'Floor', top = -Infinity;
    for (const f of this.floors) {
      if (Math.abs(x - f.x) > f.ex || Math.abs(z - f.z) > f.ez || f.high < top || f.high > 2) continue;
      best = f.part.a.Surface;
      top = f.high;
    }
    return best;
  }
}

// The box's footprint axes: the two that lie flattest.
function footprint(s) {
  const axes = [[s.r[0], s.r[6], s.hx], [s.r[1], s.r[7], s.hy], [s.r[2], s.r[8], s.hz]];
  const flat = axes.map(([x, z, h]) => ({ x, z, h, len: Math.hypot(x, z) })).sort((a, b) => b.len - a.len);
  return flat.slice(0, 2).map((a) => ({ x: a.x / (a.len || 1), z: a.z / (a.len || 1), h: a.h * a.len + (a === flat[1] ? 0 : flat[2].h * flat[2].len) }));
}

function pushOut(position, s, radius) {
  s.foot ??= footprint(s);
  const [u, v] = s.foot, dx = position.x - s.x, dz = position.z - s.z;
  const a = dx * u.x + dz * u.z, b = dx * v.x + dz * v.z;
  const ca = Math.max(-u.h, Math.min(u.h, a)), cb = Math.max(-v.h, Math.min(v.h, b));
  let na = a - ca, nb = b - cb, gap = Math.hypot(na, nb), push;
  if (gap >= radius) return false;
  if (gap > 1e-6) {
    push = radius - gap;
    na /= gap; nb /= gap;
  } else { // centre is inside: leave by the nearest side
    const outA = u.h - Math.abs(a), outB = v.h - Math.abs(b);
    if (outA < outB) { na = Math.sign(a) || 1; nb = 0; push = outA + radius; } else { na = 0; nb = Math.sign(b) || 1; push = outB + radius; }
  }
  position.x += (na * u.x + nb * v.x) * (push + 1e-4);
  position.z += (na * u.z + nb * v.z) * (push + 1e-4);
  return true;
}

// Where the line enters the box, or false.
function rayBox(from, dx, dy, dz, s) {
  const ox = from.x - s.x, oy = from.y - s.y, oz = from.z - s.z, r = s.r, half = [s.hx, s.hy, s.hz];
  let near = 0, far = 1;
  for (let i = 0; i < 3; i++) {
    const o = ox * r[i] + oy * r[i + 3] + oz * r[i + 6], d = dx * r[i] + dy * r[i + 3] + dz * r[i + 6];
    if (Math.abs(d) < 1e-9) {
      if (Math.abs(o) > half[i]) return false;
      continue;
    }
    let a = (-half[i] - o) / d, b = (half[i] - o) / d;
    if (a > b) [a, b] = [b, a];
    near = Math.max(near, a);
    far = Math.min(far, b);
    if (near > far) return false;
  }
  return near; // 0 to 1 along the line
}

// A one-stud walking grid. A cell is blocked when something solid is within `radius`.
export class Grid {
  constructor(parts, groups, radius) {
    Object.assign(this, { x0: -76, x1: 76, z0: -88, z1: 196 });
    this.w = this.x1 - this.x0 + 1;
    this.h = this.z1 - this.z0 + 1;
    this.blocked = new Uint8Array(this.w * this.h);
    this.locks = new Map(); // cell -> lock name
    for (const part of parts) {
      if (!part.solid) continue;
      const s = solidFrom(part), group = groups[part.g];
      if (part.n === 'Panel' && part.f !== 'Props') {
        if (group?.attrs?.Lock) this.stamp(s, 0.6, (i) => this.locks.set(i, group.attrs.Lock));
      } else if (group?.name === 'GateGrowth') this.stamp(s, 0.6, (i) => this.locks.set(i, 'Front'));
      else if (s.high > 0.6 && s.low < 8) this.stamp(s, radius, (i) => { this.blocked[i] = 1; });
    }
    this.open = new Set();
    this.cost = new Float32Array(this.blocked.length);
    this.from = new Int32Array(this.blocked.length);
    this.mark = new Uint32Array(this.blocked.length);
    this.run = 0;
  }
  id(x, z) { return (z - this.z0) * this.w + (x - this.x0); }
  stamp(s, radius, set) {
    const [r, dy] = [s.r, Math.max(s.low, Math.min(s.high, 3)) - s.y];
    const reach = Math.hypot(s.hx, s.hy, s.hz) + radius;
    for (let x = Math.max(this.x0, Math.floor(s.x - reach)); x <= Math.min(this.x1, Math.ceil(s.x + reach)); x++)
      for (let z = Math.max(this.z0, Math.floor(s.z - reach)); z <= Math.min(this.z1, Math.ceil(s.z + reach)); z++) {
        const dx = x - s.x, dz = z - s.z;
        const a = Math.max(Math.abs(dx * r[0] + dy * r[3] + dz * r[6]) - s.hx, 0);
        const b = Math.max(Math.abs(dx * r[1] + dy * r[4] + dz * r[7]) - s.hy, 0);
        const c = Math.max(Math.abs(dx * r[2] + dy * r[5] + dz * r[8]) - s.hz, 0);
        if (a * a + b * b + c * c < radius * radius) set(this.id(x, z));
      }
  }
  free(x, z) {
    if (x < this.x0 || x > this.x1 || z < this.z0 || z > this.z1) return false;
    const i = this.id(x, z);
    if (this.blocked[i]) return false;
    const lock = this.locks.get(i);
    return !lock || this.open.has(lock);
  }
  // Which connected area a cell belongs to, so nobody is sent into a sealed-off gap.
  area(i) {
    const id = [...this.open].sort().join();
    if (id !== this.areasFor) {
      this.areasFor = id;
      this.areas = new Int32Array(this.blocked.length);
      let next = 0;
      for (let z = this.z0; z <= this.z1; z++) for (let x = this.x0; x <= this.x1; x++) {
        if (this.areas[this.id(x, z)] || !this.free(x, z)) continue;
        next++;
        const queue = [[x, z]];
        this.areas[this.id(x, z)] = next;
        while (queue.length) {
          const [cx, cz] = queue.pop();
          for (const [dx, dz] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
            if (!this.free(cx + dx, cz + dz) || this.areas[this.id(cx + dx, cz + dz)]) continue;
            this.areas[this.id(cx + dx, cz + dz)] = next;
            queue.push([cx + dx, cz + dz]);
          }
        }
      }
    }
    return this.areas[i];
  }
  nearestFree(x, z, reach, area = 0) {
    let best = null, gap = Infinity;
    for (let cx = Math.floor(x - reach); cx <= Math.ceil(x + reach); cx++)
      for (let cz = Math.floor(z - reach); cz <= Math.ceil(z + reach); cz++) {
        const d = Math.hypot(cx - x, cz - z);
        if (d < gap && d <= reach && this.free(cx, cz) && (!area || this.area(this.id(cx, cz)) === area)) { best = [cx, cz]; gap = d; }
      }
    return best;
  }
  // Steps from a start cell to everywhere reachable.
  flood(x, z) {
    const steps = new Int32Array(this.blocked.length).fill(-1), queue = [[x, z]];
    steps[this.id(x, z)] = 0;
    for (let head = 0; head < queue.length; head++) {
      const [cx, cz] = queue[head], here = steps[this.id(cx, cz)];
      for (const [dx, dz] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
        if (!this.free(cx + dx, cz + dz)) continue;
        const i = this.id(cx + dx, cz + dz);
        if (steps[i] < 0) { steps[i] = here + 1; queue.push([cx + dx, cz + dz]); }
      }
    }
    return steps;
  }
  straight(x0, z0, x1, z1) {
    const n = Math.ceil(Math.hypot(x1 - x0, z1 - z0) * 2.5);
    for (let i = 0; i <= n; i++) {
      const t = n ? i / n : 0;
      if (!this.free(Math.round(x0 + (x1 - x0) * t), Math.round(z0 + (z1 - z0) * t))) return false;
    }
    return true;
  }
  // A* with straightened corners. Returns points to walk through, or null.
  path(from, to) {
    const start = this.nearestFree(from.x, from.z, 4);
    if (!start) return null;
    const area = this.area(this.id(...start)), goal = this.nearestFree(to.x, to.z, 4, area) ?? this.nearestFree(to.x, to.z, 9, area);
    if (!goal) return null;
    this.run += 1;
    const { cost, mark, from: came, w, run } = this;
    const [gx, gz] = goal, end = this.id(gx, gz), first = this.id(...start);
    const guess = (x, z) => { const a = Math.abs(x - gx), b = Math.abs(z - gz); return Math.max(a, b) + 0.41421 * Math.min(a, b); };
    const heap = new Heap();
    cost[first] = 0; mark[first] = run; came[first] = -1;
    heap.push(first, guess(...start));
    while (heap.size) {
      const i = heap.pop();
      if (i === end) break;
      const x = (i % w) + this.x0, z = Math.floor(i / w) + this.z0;
      for (let dx = -1; dx <= 1; dx++) for (let dz = -1; dz <= 1; dz++) {
        if ((!dx && !dz) || !this.free(x + dx, z + dz)) continue;
        if (dx && dz && (!this.free(x + dx, z) || !this.free(x, z + dz))) continue;
        const n = this.id(x + dx, z + dz), c = cost[i] + (dx && dz ? 1.41421 : 1);
        if (mark[n] === run && cost[n] <= c) continue;
        cost[n] = c; mark[n] = run; came[n] = i;
        heap.push(n, c + guess(x + dx, z + dz));
      }
    }
    if (mark[end] !== run) return null;
    const cells = [];
    for (let i = end; i !== -1; i = came[i]) cells.push([(i % w) + this.x0, Math.floor(i / w) + this.z0]);
    cells.reverse();
    const points = [];
    for (let at = 0; at < cells.length - 1;) {
      let next = Math.min(cells.length - 1, at + 40);
      while (next > at + 1 && !this.straight(...cells[at], ...cells[next])) next--;
      points.push({ x: cells[next][0], y: 0, z: cells[next][1] });
      at = next;
    }
    return points.length ? points : [{ x: gx, y: 0, z: gz }];
  }
}

class Heap {
  constructor() { this.items = []; this.ranks = []; }
  get size() { return this.items.length; }
  push(item, rank) {
    const { items, ranks } = this;
    let i = items.length;
    items.push(item); ranks.push(rank);
    while (i > 0) {
      const p = (i - 1) >> 1;
      if (ranks[p] <= rank) break;
      items[i] = items[p]; ranks[i] = ranks[p]; i = p;
    }
    items[i] = item; ranks[i] = rank;
  }
  pop() {
    const { items, ranks } = this, top = items[0], item = items.pop(), rank = ranks.pop(), n = items.length;
    if (n) {
      let i = 0;
      for (;;) {
        let c = i * 2 + 1;
        if (c >= n) break;
        if (c + 1 < n && ranks[c + 1] < ranks[c]) c++;
        if (ranks[c] >= rank) break;
        items[i] = items[c]; ranks[i] = ranks[c]; i = c;
      }
      items[i] = item; ranks[i] = rank;
    }
    return top;
  }
}
