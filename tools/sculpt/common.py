"""Shared sculpting helpers. Axes match Roblox: x right, y up, front is -z. Units are studs."""
import numpy as np
from scipy import ndimage

rng = np.random.default_rng(1961)

def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b * (1 - h) + a * h - k * h * (1 - h)

def smax(a, b, k):
    return -smin(-a, -b, k)

def ellipsoid(p, c, r):
    q = [(p[i] - c[i]) / r[i] for i in range(3)]
    k0 = np.sqrt(q[0] ** 2 + q[1] ** 2 + q[2] ** 2)
    k1 = np.sqrt(sum((q[i] / r[i]) ** 2 for i in range(3))) + 1e-6
    return k0 * (k0 - 1) / k1

def capsule(p, a, b, ra, rb=None):
    rb = ra if rb is None else rb
    a, b = np.array(a, float), np.array(b, float)
    ab = b - a
    t = np.clip(sum((p[i] - a[i]) * ab[i] for i in range(3)) / (ab @ ab), 0, 1)
    d = np.sqrt(sum((p[i] - a[i] - ab[i] * t) ** 2 for i in range(3)))
    return d - (ra + (rb - ra) * t)

def noise2(shape, cells, octaves=4, seed=0, tile=False):
    """Smooth 0..1 noise."""
    r = np.random.default_rng(seed)
    out, amp, total = np.zeros(shape), 1.0, 0.0
    for o in range(octaves):
        n = [max(2, int(round(c * 2 ** o))) for c in cells]
        g = r.random(n)
        if tile:
            g = np.pad(g, 3, mode="wrap")
            ys = np.linspace(3, 3 + n[0], shape[0], endpoint=False)
            xs = np.linspace(3, 3 + n[1], shape[1], endpoint=False)
        else:
            ys, xs = np.linspace(0, n[0] - 1, shape[0]), np.linspace(0, n[1] - 1, shape[1])
        out += amp * ndimage.map_coordinates(g, np.meshgrid(ys, xs, indexing="ij"), order=3, mode="nearest")
        total += amp
        amp *= 0.5
    return np.clip(out / total, 0, 1)

def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)

def grid_faces(rows, cols, wrap=False):
    faces = []
    for i in range(rows - 1):
        for j in range(cols if wrap else cols - 1):
            a, b = i * cols + j, i * cols + (j + 1) % cols
            faces += [(a, b, b + cols), (a, b + cols, a + cols)]
    return faces

class Mesh:
    """v: positions, f: triangles, uv: 0..1 per vertex or None, c: rgb per vertex or None."""
    def __init__(self, v=None, f=None, uv=None, c=None):
        self.v = np.zeros((0, 3)) if v is None else np.asarray(v, float)
        self.f = np.zeros((0, 3), int) if f is None else np.asarray(f, int).reshape(-1, 3)
        self.uv = uv if uv is None else np.asarray(uv, float)
        self.c = c if c is None else np.asarray(c, float)

    def add(self, o):
        base = len(self.v)
        def join(a, b):
            if a is None and base == 0:
                return b
            return None if a is None or b is None else np.vstack([a, b])
        self.uv, self.c = join(self.uv, o.uv), join(self.c, o.c)
        self.v, self.f = np.vstack([self.v, o.v]), np.vstack([self.f, o.f + base])
        return self

    def mirrored(self):
        return Mesh(self.v * [-1, 1, 1], self.f[:, ::-1], self.uv, self.c)

def tube(points, radii, sides=5, color=None, uv=None):
    points = np.asarray(points, float)
    n = len(points)
    radii = np.broadcast_to(radii, n)
    tangent = np.gradient(points, axis=0)
    tangent /= np.linalg.norm(tangent, axis=1, keepdims=True) + 1e-9
    ref = np.array([0.31, 0.2, 0.93])
    u = np.cross(tangent, ref); u /= np.linalg.norm(u, axis=1, keepdims=True) + 1e-9
    w = np.cross(tangent, u)
    a = np.arange(sides) / sides * 2 * np.pi
    v = (points[:, None] + radii[:, None, None] * (np.cos(a)[None, :, None] * u[:, None] + np.sin(a)[None, :, None] * w[:, None])).reshape(-1, 3)
    m = Mesh(v, grid_faces(n, sides, True))
    # outward winding
    fv = m.v[m.f]; nrm = np.cross(fv[:, 1] - fv[:, 0], fv[:, 2] - fv[:, 0])
    mid = fv.mean(1); nearest = points[np.argmin(((mid[:, None] - points[None]) ** 2).sum(-1), 1)]
    if (nrm * (mid - nearest)).sum() < 0:
        m.f = m.f[:, ::-1]
    if color is not None:
        m.c = np.tile(color, (len(v), 1))
    if uv is not None:
        m.uv = np.tile(uv, (len(v), 1))
    return m

def ribbon(points, widths, side, color):
    """Flat strand; draw it double-sided. `side` is the width direction per point."""
    points, widths = np.asarray(points, float), np.asarray(widths, float)
    left, right = points - side * widths[:, None] / 2, points + side * widths[:, None] / 2
    v = np.stack([left, right], 1).reshape(-1, 3)
    return Mesh(v, grid_faces(len(points), 2), None, np.repeat(np.asarray(color, float).reshape(-1, 3) if np.ndim(color) == 2 else np.tile(color, (len(points), 1)), 2, 0))
