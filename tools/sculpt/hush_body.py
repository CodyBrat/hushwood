"""Everything below and around Odile's face: hair, torn shroud, long hands. World studs, feet at y = 0."""
import numpy as np
from skimage import measure
from common import *

HEAD_SCALE = 0.86
HEAD_AT = np.array([0, 7.05, -0.12])          # where the head sculpt's origin sits
SHOULDER, ELBOW, WRIST = np.array([0.92, 5.72, 0.0]), np.array([1.10, 3.95, -0.05]), np.array([1.06, 2.35, -0.32])

def hair():
    """Built in head units (front = -z), then scaled with the head."""
    r = np.random.default_rng(44)
    skull_c, skull_r = np.array([0, 0.34, 0.12]), np.array([0.70, 0.78, 0.87])
    m = Mesh()
    # scalp shell, so no skin shows between the strands
    rows, cols = 16, 34
    v, c = [], []
    for i in range(rows):
        th = 0.02 + i / (rows - 1) * 1.95
        for j in range(cols):
            ph = j / cols * 2 * np.pi
            d = np.array([np.sin(th) * np.sin(ph), np.cos(th), -np.sin(th) * np.cos(ph)])
            front = max(0, -d[2])
            reach = 1.0 if front < 0.45 else np.clip((1.95 - 1.15 * smooth(0.45, 0.85, front)) / 1.95, 0.4, 1)
            th2 = th * reach
            d = np.array([np.sin(th2) * np.sin(ph), np.cos(th2), -np.sin(th2) * np.cos(ph)])
            v.append(skull_c + d * (skull_r + 0.015)); c.append([0.022, 0.021, 0.022])
    cap = Mesh(v, grid_faces(rows, cols, True), None, c)
    fv = cap.v[cap.f]; nrm = np.cross(fv[:, 1] - fv[:, 0], fv[:, 2] - fv[:, 0])
    if (nrm * (fv.mean(1) - skull_c)).sum() < 0:
        cap.f = cap.f[:, ::-1]
    m.add(cap)

    def strand(root_dir, length, fall_x, segs, width, over_face):
        p = skull_c + root_dir * (skull_r + 0.02 + r.uniform(0, 0.03))
        pts, step = [p.copy()], length / segs
        wob = r.uniform(0, 6.28, 3); drift = r.normal(0, 0.03, 2)
        for s in range(segs):
            q = (p - skull_c) / skull_r
            out = q / skull_r; out /= np.linalg.norm(out)
            g = np.array([fall_x * smooth(0.35, 0.75, p[1]) * 0.9 - 0.55 * np.sign(p[0]) * max(0, abs(p[0]) - 0.80) * (p[1] > -0.95), -1.0, 0.0 if over_face else 0.10 * (s < 8)])
            g[0] += drift[0] + 0.05 * np.sin(s * 0.7 + wob[0]); g[2] += drift[1] + 0.04 * np.sin(s * 0.6 + wob[1])
            if np.linalg.norm(q) < 1.09:                       # still lying on the head: slide along it
                g -= out * min(0, g @ out) + out * (g @ out if g @ out > 0 else 0) * 0.4
            g /= np.linalg.norm(g)
            p = p + g * step
            q = (p - skull_c) / skull_r; k = np.linalg.norm(q)
            if k < 1.03:
                p = skull_c + q / k * skull_r * 1.03
            if over_face and p[1] < 0.35:                       # hang clear of nose and lips
                p[2] = min(p[2], -0.80 - 0.16 * np.exp(-(p[0] / 0.2) ** 2) * (p[1] < 0.1) + 0.45 * abs(p[0]) ** 2)
            if p[1] < -1.0:                                     # rest on shoulders and chest
                y = p[1] + 1.0
                sx, sz = 0.50 + 0.62 * min(1, -y / 0.55), 0.36 + 0.22 * min(1, -y / 0.7)
                e = np.hypot(p[0] / sx, (p[2] - 0.12) / sz)
                if e < 1.05:
                    p[0] *= 1.05 / max(e, 0.2) if abs(p[0]) > 0.02 else 1
                    p[2] = 0.12 + (p[2] - 0.12) * 1.05 / max(e, 0.2)
            pts.append(p.copy())
        pts = np.array(pts)
        tan = np.gradient(pts, axis=0); outv = pts - skull_c; outv[:, 1] *= 0.15
        side = np.cross(tan, outv); side /= np.linalg.norm(side, axis=1, keepdims=True) + 1e-9
        t = np.linspace(0, 1, len(pts))
        w = width * (0.55 + 0.6 * np.sin(np.pi * np.clip(t * 0.8 + 0.15, 0, 1))) * (1 - smooth(0.75, 1.0, t) * 0.92)
        shade = r.uniform(0.018, 0.052)
        col = np.stack([shade * (1.0 + 0.5 * np.sin(t * 9 + wob[2]))] * 3, 1) * [1.0, 0.98, 1.02]
        m.add(ribbon(pts, w, side, col))

    for i in range(300):                                       # the main fall: sides and back
        ph = r.uniform(0.62, 2 * np.pi - 0.62)                 # 0 = face
        th = r.uniform(0.10, 1.35)
        d = np.array([np.sin(th) * np.sin(ph), np.cos(th), -np.sin(th) * np.cos(ph)])
        strand(d, r.uniform(2.7, 4.3), np.sign(d[0]) * r.uniform(0.0, 0.2), 20, r.uniform(0.045, 0.10), False)
    for i in range(70):                                        # curtains either side of the face
        s = r.choice([-1, 1]); d = np.array([s * r.uniform(0.05, 0.55), 1.0, -r.uniform(0.35, 0.8)]); d /= np.linalg.norm(d)
        strand(d, r.uniform(2.6, 4.0), s * r.uniform(0.75, 1.25), 22, r.uniform(0.035, 0.075), False)
    for i in range(26):                                        # wet threads stuck across the face
        s = r.choice([-1, 1]); d = np.array([s * r.uniform(0.0, 0.32), 1.0, -r.uniform(0.7, 1.1)]); d /= np.linalg.norm(d)
        strand(d, r.uniform(1.0, 2.3), s * r.uniform(0.02, 0.45), 18, r.uniform(0.008, 0.020), True)
    m.v = m.v * HEAD_SCALE + HEAD_AT
    return m

def shroud():
    r = np.random.default_rng(5)
    rows, cols = 58, 132
    t = np.linspace(0, 1, rows); a = np.arange(cols) / cols * 2 * np.pi
    y = 6.32 - t ** 1.0 * 6.2
    key = [6.4, 6.15, 5.85, 5.4, 4.6, 3.6, 2.0, 0.0]
    rx = np.interp(-y, [-k for k in key], [0.27, 0.42, 0.98, 1.10, 0.88, 0.92, 1.22, 1.62])
    rz = np.interp(-y, [-k for k in key], [0.25, 0.34, 0.50, 0.62, 0.60, 0.70, 1.00, 1.42])
    A, T = np.meshgrid(a, t)
    fold = np.zeros_like(A)
    for k, amp in ((5, .30), (9, .34), (14, .26), (23, .16)):
        fold += amp * np.sin(k * A + r.uniform(0, 6.28) + 1.6 * np.sin(T * r.uniform(2, 4) + r.uniform(0, 6)))
    fold = np.sign(fold) * np.abs(fold) ** 0.8
    amount = 0.015 + 0.17 * smooth(0.10, 0.95, T)
    crumple = noise2((rows, cols), (14, 20), 4, 8) - 0.5
    k = 1 + amount * fold + 0.10 * crumple * smooth(0.05, 0.3, T)
    X = rx[:, None] * k * np.sin(A); Z = -rz[:, None] * k * np.cos(A) + 0.10 * smooth(0.0, 0.12, T) + 0.28 * T ** 2
    Y = np.repeat(y[:, None], cols, 1) + 0.10 * crumple
    # the lower half is torn into strips that hang and curl at different lengths
    strip, edges, c0 = np.zeros(cols, int), [], 0
    while c0 < cols:
        w = r.integers(3, 9); strip[c0:c0 + w] = len(edges); edges.append(c0); c0 += w
    ends = r.uniform(0.70, 1.02, len(edges)); splits = r.uniform(0.42, 0.72, len(edges)); curl = r.normal(0, 0.45, len(edges))
    for s in range(len(edges)):
        cols_ = np.where(strip == s)[0]
        g = smooth(splits[s], 1.0, t)[:, None]
        X[:, cols_] += curl[s] * g * np.cos(a[cols_]) * 0.6; Z[:, cols_] += curl[s] * g * np.sin(a[cols_]) * 0.6
        mid = X[:, cols_].mean(1, keepdims=True), Z[:, cols_].mean(1, keepdims=True)
        pinch = 0.55 * g
        X[:, cols_] += (mid[0] - X[:, cols_]) * pinch; Z[:, cols_] += (mid[1] - Z[:, cols_]) * pinch
    v = np.stack([X, Y, Z], -1).reshape(-1, 3)
    f = []
    for i in range(rows - 1):
        for j in range(cols):
            j2 = (j + 1) % cols
            if t[i] > ends[strip[j]] - 0.05 * ((j * 7) % 3) or (strip[j] != strip[j2] and t[i] > splits[strip[j]]):
                continue
            p, q = i * cols + j, i * cols + j2
            f += [(p, q + cols, q), (p, p + cols, q + cols)]
    ridge = smooth(-0.6, 1.2, fold)
    dust = noise2((rows, cols), (9, 14), 4, 9)
    base = 0.030 + 0.040 * ridge + 0.030 * smooth(0.5, 0.8, dust)
    col = base[..., None] * np.array([1.0, 1.02, 1.0]) + (smooth(0.72, 1.0, T) * dust)[..., None] * np.array([0.045, 0.060, 0.035])
    m = Mesh(v, f, None, col.reshape(-1, 3))
    # torn threads and roots trailing from it
    for i in range(46):
        ang = r.uniform(0, 6.28); y0 = r.uniform(2.2, 5.2); n = 12
        s = np.linspace(0, 1, n); L = r.uniform(1.2, 2.8)
        R0 = np.interp(-y0, [-k for k in key], [0.27, 0.42, 0.98, 1.10, 0.88, 0.92, 1.22, 1.62]) * 1.03
        rad = R0 + 0.42 * np.sin(s * np.pi * 0.9) * r.uniform(0.2, 1.0)
        pts = np.stack([np.sin(ang + 0.3 * s) * rad, y0 - L * s, -np.cos(ang + 0.3 * s) * rad * 0.85 + 0.15], 1)
        pts[:, 1] = np.maximum(pts[:, 1], 0.05)
        side = np.stack([np.cos(ang + 0.3 * s), 0 * s, np.sin(ang + 0.3 * s)], 1)
        m.add(ribbon(pts, r.uniform(0.02, 0.09) * (1 - 0.8 * s), side, np.tile([0.026, 0.027, 0.027], (n, 1))))
    for i in range(9):                                         # roots climbing toward the throat
        n = 16; s = np.linspace(0, 1, n); a0 = r.uniform(-1.3, 0.9)
        yy = 4.6 + s * r.uniform(1.4, 1.95)
        R = np.interp(-yy, [-k for k in key], [0.27, 0.42, 0.98, 1.10, 0.88, 0.92, 1.22, 1.62]); Rz = np.interp(-yy, [-k for k in key], [0.25, 0.34, 0.50, 0.62, 0.60, 0.70, 1.0, 1.42])
        an = a0 + 0.35 * np.sin(s * 5 + i) * (1 - s) ; k = 1.06
        pts = np.stack([np.sin(an) * R * k, yy, -np.cos(an) * Rz * k + 0.08], 1)
        m.add(tube(pts, 0.036 * (1 - 0.7 * s) + 0.006, 5, [0.10, 0.095, 0.060]))
    return m

def arm():
    """Right arm from shoulder to fingertips: sleeve remnant, then skin over bone."""
    fingers = []
    palm_c = WRIST + [0.0, -0.36, -0.05]
    for i, (z, L) in enumerate(((-0.20, 0.98), (-0.07, 1.12), (0.06, 1.06), (0.18, 0.86))):
        base = palm_c + [0.01, -0.22, z]
        a = base + [0.045, -L * 0.40, -0.05 + z * 0.35]; b = a + [-0.035, -L * 0.33, -0.10 + z * 0.1]; c = b + [-0.11, -L * 0.27, -0.12]
        fingers.append((base, a, b, c))
    tb = palm_c + [-0.02, 0.05, -0.20]; t1 = tb + [-0.05, -0.28, -0.18]; t2 = t1 + [-0.06, -0.30, -0.07]
    lo, hi = np.array([0.62, 0.05, -1.15]), np.array([1.42, 4.35, 0.42]); h = 0.0215
    ax = [np.arange(lo[i], hi[i], h) for i in range(3)]
    p = np.meshgrid(*ax, indexing="ij")
    d = capsule(p, ELBOW + [0, 0.35, 0], ELBOW, 0.135, 0.125)
    d = smin(d, capsule(p, ELBOW + [0, -0.05, 0.02], ELBOW * 0.45 + WRIST * 0.55, 0.115, 0.088), 0.06)
    d = smin(d, capsule(p, ELBOW * 0.45 + WRIST * 0.55, WRIST, 0.080, 0.066), 0.05)
    d = smin(d, capsule(p, ELBOW + [0.05, -0.1, 0.06], WRIST + [0.045, 0.02, 0.04], 0.030), 0.045)   # ulna
    d = smin(d, capsule(p, WRIST + [0.03, 0.02, 0.05], WRIST + [0.035, 0.0, 0.055], 0.055), 0.04)
    d = smin(d, ellipsoid(p, palm_c, (0.075, 0.29, 0.215)), 0.06)
    for base, a, b, c in fingers:
        d = smin(d, capsule(p, WRIST + [0.03, -0.1, 0], base + [0.045, 0, 0], 0.018), 0.03)            # tendons
        d = smin(d, capsule(p, base, a, 0.043, 0.036), 0.035); d = smin(d, capsule(p, a, b, 0.035, 0.030), 0.012); d = smin(d, capsule(p, b, c, 0.030, 0.012), 0.012)
        for q, s in ((base, 0.056), (a, 0.050), (b, 0.041)):
            d = smin(d, np.sqrt(sum((p[i] - q[i]) ** 2 for i in range(3))) - s, 0.022)
    d = smin(d, capsule(p, tb, t1, 0.048, 0.038), 0.04); d = smin(d, capsule(p, t1, t2, 0.036, 0.012), 0.015)
    d = d + 0.004 * np.sin(p[1] * 46 + 5 * np.sin(p[0] * 9)) * smooth(2.4, 1.2, p[1])
    v, f, _, _ = measure.marching_cubes(d, 0, spacing=(h,) * 3); v = v + lo
    m = Mesh(v, f); fv = m.v[m.f]; nrm = np.cross(fv[:, 1] - fv[:, 0], fv[:, 2] - fv[:, 0])
    if (nrm[:, 1] * (fv.mean(1)[:, 1] - 2.2)).sum() < 0:
        m.f = m.f[:, ::-1]
    r = np.random.default_rng(3)
    n = np.sin(v[:, 1] * 7 + v[:, 0] * 11) * np.sin(v[:, 2] * 13 + v[:, 1] * 3)
    soot = smooth(1.75, 0.75, v[:, 1] + 0.10 * n); sleeve = smooth(3.3, 3.9, v[:, 1] + 0.1 * n)
    skin = np.array([0.50, 0.53, 0.49]) * (0.85 + 0.12 * n + r.normal(0, 0.03, len(v)))[:, None]
    dark = np.array([0.05, 0.05, 0.05]); k = np.clip(np.maximum(soot, sleeve), 0, 1)[:, None] * 0.94
    m.c = skin * (1 - k) + dark * k
    return m

def sleeve():
    """Torn cloth round the upper arm, ending in rags past the elbow."""
    r = np.random.default_rng(12); rows, cols = 26, 30
    t = np.linspace(0, 1, rows); a = np.arange(cols) / cols * 2 * np.pi
    axis = np.array([SHOULDER + [-0.12, 0.12, 0], SHOULDER, ELBOW, ELBOW + [0.02, -1.25, -0.16]])
    c = np.stack([np.interp(t, [0, 0.1, 0.62, 1], axis[:, i]) for i in range(3)], 1)
    rad = np.interp(t, [0, 0.12, 0.6, 1], [0.24, 0.32, 0.24, 0.37])
    A, T = np.meshgrid(a, t); k = 1 + (0.05 + 0.15 * T) * np.sin(5 * A + 3 * T) + 0.08 * np.sin(9 * A - 4 * T)
    v = np.stack([c[:, 0:1] + rad[:, None] * k * np.sin(A), np.repeat(c[:, 1:2], cols, 1), c[:, 2:3] - rad[:, None] * k * np.cos(A)], -1).reshape(-1, 3)
    end = r.uniform(0.66, 1.0, cols)
    f = [q for i in range(rows - 1) for j in range(cols) if t[i] < end[j] for q in ((i * cols + j, (i + 1) * cols + (j + 1) % cols, i * cols + (j + 1) % cols), (i * cols + j, (i + 1) * cols + j, (i + 1) * cols + (j + 1) % cols))]
    col = (0.032 + 0.035 * (0.5 + 0.5 * np.sin(5 * A + 3 * T)))[..., None] * np.ones(3)
    return Mesh(v, f, None, col.reshape(-1, 3))
