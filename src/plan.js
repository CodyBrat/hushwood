// The paper floor plan (M). Drawn from the same data the building was made from, so it is always right.
const NAMES = { LongHall: '', NorthHall: '', WestHall: '', EastHall: '', Ward: 'Ward B', Office: "Director's|office", CellA: 'Cell', CellB: 'Cell', Isolation: 'Isolation|wing', Generator: 'Generator|room' };
const INK = '#2b2417', RED = '#9c2318', FLOOR = '#d2c8a6', HALL = '#c2b792';
const LIMIT = { x: 74, north: -86, south: 64 };

export const roomAt = (rooms, x, z) => rooms.find((r) => x >= r.x0 && x <= r.x1 && z >= r.z0 && z <= r.z1)?.name ?? null;

const box = (r, fill) => `<rect x="${r.x0}" y="${r.z0}" width="${r.x1 - r.x0}" height="${r.z1 - r.z0}" fill="${fill}"/>`;
const bar = (o, colour, thick, trim = 0) => {
  const half = o.width / 2 - trim, [x1, y1, x2, y2] = o.axis === 'z' ? [o.at - half, o.line, o.at + half, o.line] : [o.line, o.at - half, o.line, o.at + half];
  return `<path d="M${x1} ${y1}L${x2} ${y2}" stroke="${colour}" stroke-width="${thick}"/>`;
};
// A circle gone over twice by hand.
const ring = ([x, z], r) => `<path d="M${x - r} ${z + 1}C${x - r} ${z - r * 0.9} ${x + r * 0.9} ${z - r * 1.1} ${x + r} ${z}S${x - r * 0.8} ${z + r * 1.2} ${x - r * 0.95} ${z - 1}S${x + r * 0.7} ${z - r * 1.25} ${x + r * 1.07} ${z - 1.5}" fill="none" stroke="${RED}" stroke-width="0.9" stroke-linecap="round" opacity="0.85"/>`;

// player: { x, z, yaw }. been: names of rooms walked through. locked: lock names still shut. goal: { at, r } or null.
export function drawPlan({ rooms, openings }, { player, been, locked, goal }) {
  const middle = (r) => [(r.x0 + r.x1) / 2, (r.z0 + r.z1) / 2], out = [];
  out.push('<path d="M-4 52V68M4 52V68" stroke-dasharray="2 1.6" stroke="#2b241799" stroke-width="0.7"/>');
  out.push('<text x="8" y="62" class="aside">to the gate</text>');
  for (const r of rooms) out.push(box(r, /Hall$/.test(r.name) ? HALL : FLOOR));
  for (const r of rooms) out.push(`<rect x="${r.x0}" y="${r.z0}" width="${r.x1 - r.x0}" height="${r.z1 - r.z0}" fill="none" stroke="${INK}" stroke-width="1.5"/>`);
  for (const o of openings) {
    out.push(bar(o, HALL, 1.9));
    if (o.lock && locked.has(o.lock)) out.push(bar(o, RED, 1.9, 0.3));
    else if (o.kind !== 'arch') out.push(bar(o, '#2b241766', 0.45));
  }
  for (const r of rooms) {
    const label = NAMES[r.name] ?? r.name;
    if (!label) continue;
    const [x, z] = middle(r), lines = label.split('|');
    out.push(`<text x="${x}" y="${z + 1.4 - (lines.length - 1) * 2.4}">${lines.map((l, i) => `<tspan x="${x}" dy="${i ? 4.8 : 0}">${l}</tspan>`).join('')}</text>`);
    if (been.has(r.name)) out.push(`<path d="M${r.x1 - 5.8} ${r.z1 - 3.1}l1.5 1.7l2.7-4.2" fill="none" stroke="#3d5a3a" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round"/>`);
  }
  out.push('<g transform="translate(11.4 -60)"><circle r="2.7" fill="#d2c8a6" stroke="#2b2417" stroke-width="0.5"/><path d="M0.5-1.9l-1.6 2.3h1.3l-0.6 1.7l1.7-2.5h-1.3z" fill="#2b2417"/></g>'); // the fuse box
  if (goal) out.push(ring(goal.at, goal.r ?? 13));
  const x = Math.min(LIMIT.x, Math.max(-LIMIT.x, player.x)), z = Math.min(LIMIT.south, Math.max(LIMIT.north, player.z));
  out.push(`<g class="you" transform="translate(${x.toFixed(1)} ${z.toFixed(1)}) rotate(${(-player.yaw * 180 / Math.PI).toFixed(0)})"><path d="M0-4.2L3 3.2L0 1.7L-3 3.2Z" fill="${RED}" stroke="#f0e6c4" stroke-width="0.5"/></g>`);
  return out.join('');
}
