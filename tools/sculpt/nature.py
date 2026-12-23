"""Forest and overgrowth meshes. Each is roughly unit sized; the game scales copies."""
import numpy as np
from common import *

def pine(seed, boughs=74, density=1.0):
    """A half-dead conifer, 60 studs tall. Fewer boughs for the ones deep in the fog."""
    r = np.random.default_rng(seed); m = Mesh(); H = 60
    rows, cols = 26, 11
    s = np.linspace(0, 1, rows); bend = np.cumsum(r.normal(0, 0.10, (rows, 2)), 0) * smooth(0, 0.4, s)[:, None]
    rad = 1.55 * (1 - s) ** 0.85 + 0.06 + 1.1 * np.exp(-s * 26)
    v, c = [], []
    ph = r.uniform(0, 6.28, 3)
    for i in range(rows):
        for j in range(cols):
            a = j / cols * 2 * np.pi
            k = 1 + 0.16 * np.sin(3 * a + ph[0]) * np.exp(-s[i] * 9) + 0.10 * ((j * 5 + i * 3) % 4 - 1.5) / 1.5
            v.append((bend[i, 0] + np.cos(a) * rad[i] * k, s[i] * H - 0.8, bend[i, 1] + np.sin(a) * rad[i] * k))
            sh = r.uniform(0.75, 1.1); moss = smooth(0.16, 0.0, s[i]) * (0.4 + 0.6 * (np.sin(a + ph[1]) > -0.2))
            c.append(np.array([0.155, 0.125, 0.100]) * sh * (1 - moss) + np.array([0.13, 0.18, 0.075]) * moss)
    trunk = Mesh(v, [t[::-1] for t in grid_faces(rows, cols, True)], None, c); m.add(trunk)
    fv = trunk.v[trunk.f]; n = np.cross(fv[:, 1] - fv[:, 0], fv[:, 2] - fv[:, 0])
    if (n[:, 0] * fv.mean(1)[:, 0]).sum() < 0:
        m.f = m.f[:, ::-1]
    for i in range(boughs):
        t = 0.16 + 0.82 * (i / boughs) ** 0.85; a = i * 2.399 + r.uniform(-0.3, 0.3)
        dead = t < 0.42 and r.random() < 0.75
        L = (13.5 * (1 - t) ** 0.75 + 1.4) * r.uniform(0.7, 1.12) * (0.55 if dead else 1)
        b0 = np.array([np.interp(t, s, bend[:, 0]), t * H - 0.8, np.interp(t, s, bend[:, 1])])
        out, n = np.array([np.cos(a), 0, np.sin(a)]), 7
        u = np.linspace(0, 1, n)
        pts = b0 + out * (u * L)[:, None] + np.array([0, 1, 0]) * (-(u ** 1.6) * L * r.uniform(0.28, 0.5) + 0.08 * L * u)[:, None]
        pts[1:] += r.normal(0, 0.10, (n - 1, 3))
        m.add(tube(pts, 0.17 * (1 - t * 0.6) * (1 - 0.85 * u) + 0.015, 3, [0.12, 0.10, 0.085]))
        if dead:
            continue
        side = np.cross(out, [0, 1, 0])
        k = int((9 + L * 1.5) * (2.1 if density >= 1 else density))
        for q in range(k):                                     # drooping sprays of needles, as thin blades
            uu = 0.14 + 0.86 * (q + r.random()) / k
            o = np.array([np.interp(uu, u, pts[:, d]) for d in range(3)])
            sg = 1 if q % 2 else -1
            l = L * r.uniform(0.17, 0.30) * (1.15 - 0.55 * uu)
            tip = o + (out * r.uniform(0.35, 0.75) + side * sg * r.uniform(0.5, 1.0) + np.array([0, -r.uniform(0.25, 0.75), 0])) * l
            w = (out * 0.6 + side * sg * -0.4 + np.array([0, r.uniform(-0.4, 0.4), 0])) * l * (0.070 if density >= 1 else 0.24)
            mid = o * 0.5 + tip * 0.5 + np.array([0, 0.09 * l, 0])
            g = r.uniform(0.75, 1.2); col = np.array([0.075, 0.115, 0.070]) * g
            m.add(Mesh([o, mid - w, mid + w, tip], [(0, 1, 2), (1, 3, 2)], None, [col * 0.7, col, col, col * 1.35]))
    return m

def moss_pad(seed):
    """A wall or floor cushion: lumpy, ragged outline, crumbs at the edge. Lies in XY, grows toward -z."""
    r = np.random.default_rng(seed); n = 27
    g = np.linspace(-1, 1, n); X, Y = np.meshgrid(g, g)
    A, R = np.arctan2(Y, X), np.hypot(X, Y)
    edge = 0.70 + 0.10 * np.sin(3 * A + r.uniform(0, 6)) + 0.08 * np.sin(5 * A + r.uniform(0, 6)) + 0.16 * (noise2((n, n), (9, 9), 3, seed + 3) - 0.5) * 2
    lump = noise2((n, n), (7, 7), 4, seed); fine = noise2((n, n), (22, 22), 2, seed + 1)
    h = np.sqrt(np.clip(1 - (R / edge) ** 2, 0, 1)) * (0.10 + 0.34 * lump) + 0.10 * fine * (R < edge)
    keep = R < edge + 0.03
    P = np.stack([X + r.normal(0, 0.008, X.shape), Y + r.normal(0, 0.008, X.shape), -h], -1).reshape(-1, 3)
    f = []
    for i in range(n - 1):
        for j in range(n - 1):
            q = (i * n + j, i * n + j + 1, (i + 1) * n + j, (i + 1) * n + j + 1)
            if keep[i, j] and keep[i, j + 1] and keep[i + 1, j] and keep[i + 1, j + 1]:
                f += [(q[0], q[2], q[1]), (q[1], q[2], q[3])]
    tone = (0.55 + 0.75 * lump + 0.35 * (fine - 0.5))[..., None] * np.array([0.155, 0.205, 0.075]) + (noise2((n, n), (4, 4), 2, seed + 9) > 0.62)[..., None] * np.array([0.05, 0.035, 0.0])
    tone *= (0.45 + 0.55 * smooth(0, 0.2, h))[..., None]
    m = Mesh(P, f, None, tone.reshape(-1, 3))
    for _ in range(130):                                       # fronds, so the silhouette is never smooth
        a, d = r.uniform(0, 6.28), np.sqrt(r.random()) * 0.80
        x, y = np.cos(a) * d, np.sin(a) * d; i, j = int((y + 1) / 2 * (n - 1)), int((x + 1) / 2 * (n - 1))
        if not keep[i, j]:
            continue
        o = np.array([x, y, -h[i, j] + 0.02]); dr = np.array([x * 0.5, y * 0.5 - 0.25, -0.5]) + r.normal(0, 0.4, 3); dr /= np.linalg.norm(dr)
        l = r.uniform(0.06, 0.15); w = np.cross(dr, r.normal(0, 1, 3)); w = w / np.linalg.norm(w) * l * 0.16
        c = np.array([0.165, 0.225, 0.080]) * r.uniform(0.6, 1.35)
        m.add(Mesh([o - w, o + w, o + dr * l], [(0, 1, 2)], None, [c * 0.5, c * 0.5, c]))
    return trim(m)

def ivy(seed):
    """Hanging curtain of dead creeper, top at y = 1, tips toward y = -1, wall at z = 0."""
    r = np.random.default_rng(seed); m = Mesh()
    for i in range(17):
        x0, L, n = r.uniform(-0.9, 0.9), r.uniform(0.5, 1.95), 12
        s = np.linspace(0, 1, n)
        pts = np.stack([x0 + 0.10 * np.sin(s * 5 + r.uniform(0, 6)) + r.normal(0, 0.16) * s, 1 - s * L, -0.05 - 0.10 * np.sin(s * 3.0 + r.uniform(0, 2)) ** 2], 1)
        m.add(tube(pts, 0.011 * (1 - 0.6 * s), 3, [0.10, 0.09, 0.055]))
        for q in range(int(24 * L)):
            u = r.random(); o = np.array([np.interp(u, s, pts[:, d]) for d in range(3)])
            d = np.array([r.normal(0, 0.8), -r.uniform(0.3, 1.0), -r.uniform(0.1, 0.8)]); d /= np.linalg.norm(d)
            l = r.uniform(0.05, 0.12); w = np.cross(d, [0.2, 0.3, 1]); w = w / np.linalg.norm(w) * l * 0.42
            c = (np.array([0.11, 0.155, 0.060]) if r.random() < 0.75 else np.array([0.18, 0.135, 0.065])) * r.uniform(0.6, 1.25)
            m.add(Mesh([o, o + d * l * 0.45 - w, o + d * l * 0.45 + w, o + d * l], [(0, 1, 2), (1, 3, 2)], None, [c * 0.7, c, c, c * 1.2]))
    return m

def fern(seed):
    r = np.random.default_rng(seed); m = Mesh()
    for i in range(13):
        a, L, n = i / 13 * 6.28 + r.uniform(-0.2, 0.2), r.uniform(0.7, 1.0), 13
        s = np.linspace(0, 1, n); out = np.array([np.cos(a), 0, np.sin(a)]); side = np.array([-np.sin(a), 0, np.cos(a)]); up = r.uniform(0.7, 1.15)
        spine = out * (s * L)[:, None] + np.array([0, 1, 0]) * (up * (s - s ** 2.1 * 0.95))[:, None]
        c = np.array([0.095, 0.145, 0.055]) * r.uniform(0.7, 1.25) if r.random() < 0.8 else np.array([0.17, 0.125, 0.06])
        for k in range(1, n):
            w = 0.24 * np.sin(np.pi * (s[k] * 0.86 + 0.10)) * L
            for sg in (-1, 1):
                o = spine[k]; tip = o + side * sg * w + out * w * 0.42 - np.array([0, 0.30 * w, 0]); b = spine[k] - spine[k - 1]
                m.add(Mesh([o - b * 0.42, o + b * 0.34, tip], [(0, 1, 2)], None, [c * 0.65, c * 0.65, c * 1.2]))
    return m

def sheet(seed):
    """Rumpled bed linen, 1 x 1 in XZ, sides falling below y = 0."""
    r = np.random.default_rng(seed); n = 38; g = np.linspace(-1, 1, n); X, Z = np.meshgrid(g, g)
    big, mid, fine = noise2((n, n), (4, 4), 3, seed), noise2((n, n), (9, 5), 3, seed + 1), noise2((n, n), (18, 10), 2, seed + 2)
    ridge = 1 - np.abs(mid - 0.5) * 4
    y = 0.20 * big + 0.15 * np.clip(ridge, 0, 1) + 0.06 * fine
    hang = np.clip((np.abs(X) - 0.80) / 0.20, 0, 1)
    y = y - hang ** 1.3 * (0.75 + 0.45 * big)
    x = np.where(hang > 0, np.sign(X) * (0.80 + 0.06 * hang + 0.07 * np.sin(Z * 11 + big * 7) * hang), X)
    stain = smooth(0.56, 0.72, noise2((n, n), (5, 4), 4, seed + 5)); blood = smooth(0.66, 0.76, noise2((n, n), (3, 3), 4, seed + 8))
    c = np.array([0.50, 0.51, 0.45]) * (0.72 + 0.45 * np.clip(ridge, 0, 1) * 0.5 + 0.25 * fine)[..., None]
    c = c * (1 - 0.55 * stain[..., None]) + np.array([0.22, 0.17, 0.10]) * 0.55 * stain[..., None]
    c = c * (1 - 0.7 * blood[..., None]) + np.array([0.16, 0.045, 0.035]) * 0.7 * blood[..., None]
    return Mesh(np.stack([x, y, Z], -1).reshape(-1, 3), [t[::-1] for t in grid_faces(n, n)], None, c.reshape(-1, 3))

def trim(m):
    used = np.unique(m.f); remap = np.full(len(m.v), -1); remap[used] = np.arange(len(used))
    return Mesh(m.v[used], remap[m.f], None if m.uv is None else m.uv[used], None if m.c is None else m.c[used])
