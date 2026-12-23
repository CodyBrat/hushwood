"""Odile's head: sculpted as a distance field, meshed, then painted by front projection."""
import numpy as np
from scipy import ndimage
from skimage import measure
from common import *

MOUTH_W, EYE_X, EYE_Y = 0.50, 0.262, 0.065
X0, X1, Y0, Y1 = -0.80, 0.80, -1.50, 1.10   # area covered by the painted texture

def mouth_center(x):
    return -0.545 + 0.33 * (np.abs(x) / MOUTH_W) ** 2.0

def mouth_half(x):
    return 0.112 * np.sqrt(np.clip(1 - (x / MOUTH_W) ** 2, 0, 1)) ** 0.8

def head_sdf(x, y, f, mouth=True, eyes=True):
    """f points out of the face."""
    p = (x, y, f); ax = np.abs(x); m = (ax, y, f)
    d = ellipsoid(p, (0, 0.34, -0.12), (0.66, 0.74, 0.82))
    d = smin(d, ellipsoid(p, (0, -0.08, 0.16), (0.545, 0.80, 0.60)), 0.16)
    d = smin(d, capsule(m, (0.44, -0.34, 0.0), (0.12, -0.90, 0.42), 0.13, 0.10), 0.16)        # jaw line
    d = smin(d, ellipsoid(p, (0, -0.90, 0.46), (0.17, 0.13, 0.16)), 0.12)                      # chin
    d = smin(d, ellipsoid(m, (0.37, -0.15, 0.44), (0.17, 0.115, 0.20)), 0.10)                  # cheekbones, lifted by the grin
    d = smin(d, capsule(m, (0.07, 0.235, 0.735), (0.43, 0.27, 0.47), 0.070, 0.06), 0.09)       # brow ridge
    d = smin(d, ellipsoid(p, (0, -0.44, 0.52), (0.38, 0.30, 0.235)), 0.12)                     # muzzle
    d = smax(d, -ellipsoid(m, (0.56, -0.44, 0.36), (0.15, 0.26, 0.26)), 0.14)                  # sunken cheeks
    d = smax(d, -ellipsoid(m, (0.60, 0.30, 0.44), (0.12, 0.2, 0.22)), 0.12)                    # temples
    if eyes:
        d = smax(d, -ellipsoid(m, (EYE_X, EYE_Y, 0.83), (0.20, 0.150, 0.27)), 0.07)            # sockets
    d = smin(d, capsule(p, (0, 0.18, 0.70), (0, -0.21, 0.885), 0.046, 0.058), 0.07)            # nose
    d = smin(d, ellipsoid(p, (0, -0.235, 0.885), (0.074, 0.062, 0.075)), 0.05)
    d = smin(d, ellipsoid(m, (0.078, -0.262, 0.80), (0.050, 0.045, 0.075)), 0.035)
    d = smax(d, -ellipsoid(m, (0.040, -0.305, 0.855), (0.026, 0.030, 0.050)), 0.02)            # nostrils
    d = smin(d, capsule(p, (0, -0.55, -0.10), (0, -1.7, -0.16), 0.225, 0.25), 0.12)            # neck
    for s in (-1, 1):                                                                          # neck tendons
        d = smin(d, capsule(p, (s * 0.24, -0.55, 0.02), (s * 0.07, -1.55, 0.13), 0.05), 0.07)
    front = smooth(0.25, 0.5, f)
    # lids: a rim of flesh round each eye
    ex, ey = (ax - EYE_X) / 0.150, (y - EYE_Y + 0.02 * (ax - EYE_X) / 0.15) / 0.096
    er = np.sqrt(ex ** 2 + ey ** 2)
    if eyes:
        lid = np.sqrt((ax - EYE_X) ** 2 + (y - EYE_Y) ** 2 + (f - 0.555) ** 2) - 0.178
        lid = np.maximum(lid, -(er - 1) * 0.10)
        d = smin(d, lid, 0.045)
    # creases: nose to mouth corner, under the eye, crow's feet, forehead
    def crease(ax0, ay0, ax1, ay1, bow, depth, width):
        nonlocal d
        vx, vy = ax1 - ax0, ay1 - ay0; L2 = vx * vx + vy * vy
        t = np.clip(((ax - ax0) * vx + (y - ay0) * vy) / L2, 0, 1)
        b = bow * np.sin(np.pi * t)
        dist = np.hypot(ax - ax0 - vx * t - b, y - ay0 - vy * t)
        d = d + depth * np.exp(-(dist / width) ** 2) * front * np.sin(np.pi * np.clip(t * 0.9 + 0.08, 0, 1))
    crease(0.12, -0.24, 0.56, -0.26, 0.0, 0.0, 0.03)
    crease(0.115, -0.225, 0.535, -0.40, 0.09, 0.034, 0.026)
    crease(0.46, -0.52, 0.30, -0.78, 0.05, 0.020, 0.03)
    crease(0.12, -0.055, 0.42, -0.06, 0.0, 0.016, 0.022)
    crease(0.16, -0.11, 0.40, -0.14, 0.0, 0.010, 0.018)
    for a, b in ((0.10, 0.14), (0.05, 0.19), (0.0, 0.2)):
        crease(0.44, 0.07 + a - 0.05, 0.56, 0.02 + b - 0.02, 0, 0.012, 0.012)
    for k, yy in enumerate((0.42, 0.52, 0.62)):
        d = d + 0.010 * np.exp(-((y - yy - 0.03 * np.cos(ax * 6 + k)) / 0.016) ** 2) * front * smooth(0.45, 0.2, ax)
    # frown knot between the brows
    d = d + 0.016 * np.exp(-((ax - 0.035) / 0.014) ** 2 - ((y - 0.27) / 0.08) ** 2) * front
    if mouth:
        my, mh = mouth_center(x), mouth_half(x)
        edge = np.maximum(np.abs(y - my) - mh, (ax - MOUTH_W) * 0.8)       # <0 inside the opening
        lip = np.exp(-((edge - 0.026) / 0.026) ** 2) * front * smooth(MOUTH_W + 0.03, MOUTH_W - 0.12, ax)
        d = d - 0.026 * lip
        cavity = np.maximum(edge, 0.30 - f)
        d = smax(d, -cavity, 0.012)
    return d

def surface_depth(x, y, **kw):
    f = np.linspace(1.15, 0.0, 240)
    X, F = np.meshgrid(np.atleast_1d(x), f, indexing="ij")
    Y = np.meshgrid(np.atleast_1d(y), f, indexing="ij")[0]
    inside = head_sdf(X, Y, F, **kw) < 0
    return f[np.argmax(inside, 1)]

def uv_of(v):
    return np.stack([(v[:, 0] - X0) / (X1 - X0), (Y1 - v[:, 1]) / (Y1 - Y0)], 1)

def build():
    n = 170
    x = np.linspace(-0.82, 0.82, n); y = np.linspace(-1.5, 1.14, int(n * 1.61)); f = np.linspace(-1.02, 1.04, int(n * 1.26))
    G = np.meshgrid(x, y, f, indexing="ij")
    field = head_sdf(*G)
    v, tri, _, _ = measure.marching_cubes(field, 0)
    v = np.stack([np.interp(v[:, 0], np.arange(len(x)), x), np.interp(v[:, 1], np.arange(len(y)), y), np.interp(v[:, 2], np.arange(len(f)), f)], 1)
    head = Mesh(v * [1, 1, -1], tri)
    head.f = orient(head)
    extras = Mesh()
    # eyeballs
    for s in (-1, 1):
        extras.add(ball((s * EYE_X, EYE_Y, 0.555), 0.166, 22, 16))
    # teeth: long, narrow, uneven
    r = np.random.default_rng(7)
    for row in (1, -1):
        xs = np.linspace(-0.455, 0.455, 17 if row > 0 else 16)
        depth = surface_depth(xs, mouth_center(xs), mouth=False)
        for x_, dep in zip(xs, depth):
            h = mouth_half(x_)
            if h < 0.02:
                continue
            w = 0.0275 * r.uniform(0.86, 1.05)
            tall = h * r.uniform(0.94, 1.14)
            cy = mouth_center(x_) + row * (h * 1.12 - tall / 2 + 0.01)
            slope = np.arctan(0.33 * 2 * x_ / MOUTH_W ** 2)
            turn = np.arctan2(x_ * 1.15, 0.72)
            extras.add(tooth((x_, cy, dep - 0.062 - 0.012 * (row < 0) + r.uniform(-0.006, 0.006)), w, tall, row, slope * 0.55 + r.uniform(-0.05, 0.05), turn))
    # thread: someone tried to close it
    for x_ in (-0.44, -0.375, -0.30, -0.215, 0.235, 0.315, 0.385, 0.445):
        x2 = x_ + r.uniform(-0.03, 0.03); t = np.linspace(0, 1, 7)
        px = x_ + (x2 - x_) * t; py = mouth_center(x_) + (0.5 - t) * 2 * (mouth_half(x_) + 0.062) + r.uniform(-0.01, 0.01)
        pf = surface_depth(px, py, mouth=False) + 0.012 + 0.018 * np.sin(np.pi * t)
        th = tube(np.stack([px, py, -pf], 1), 0.0065, 4); th.dark = True
        extras.threads = getattr(extras, "threads", []) + [(len(extras.v), len(th.v))]
        extras.add(th)
    # inside of the mouth
    xs = np.linspace(-0.49, 0.49, 24)
    dep = surface_depth(xs, mouth_center(xs), mouth=False) - 0.15
    top = np.stack([xs, mouth_center(xs) + mouth_half(xs) + 0.06, dep], 1); bot = np.stack([xs, mouth_center(xs) - mouth_half(xs) - 0.06, dep], 1)
    extras.add(Mesh(np.vstack([top, bot]) * [1, 1, -1], [t for i in range(23) for t in ((i, i + 1, 24 + i + 1), (i, 24 + i + 1, 24 + i))]))
    return head, extras

def dark_threads(uv, start, extras):
    """Thread takes its colour from the reserved black texels."""
    for first, count in extras.threads:
        uv[start + first:start + first + count] = (0.008, 0.005)
    return uv

def orient(m):
    fv = m.v[m.f]; nrm = np.cross(fv[:, 1] - fv[:, 0], fv[:, 2] - fv[:, 0])
    top = np.argmax(fv.mean(1)[:, 1])
    return m.f if nrm[top, 1] > 0 else m.f[:, ::-1]

def ball(c, r, cols, rows):
    th = np.linspace(0.02, np.pi - 0.02, rows); ph = np.arange(cols) / cols * 2 * np.pi
    v = np.array([[c[0] + r * np.sin(t) * np.cos(p), c[1] + r * np.cos(t), -(c[2] + r * np.sin(t) * np.sin(p))] for t in th for p in ph])
    m = Mesh(v, grid_faces(rows, cols, True)); m.f = orient(m)
    return m

def tooth(c, w, h, row, slope, turn):
    rows, cols = 7, 8
    v = []
    for i in range(rows):
        t = i / (rows - 1)                       # 0 at the gum, 1 at the biting edge
        width = w * (0.80 + 0.28 * np.sin(np.pi * (0.25 + 0.55 * t))) * (1 if t < 0.95 else 0.86)
        for j in range(cols):
            a = j / cols * 2 * np.pi
            sx, sz = np.sign(np.cos(a)) * abs(np.cos(a)) ** 0.6, np.sign(np.sin(a)) * abs(np.sin(a)) ** 0.6
            lx, ly, lz = sx * width, row * (h / 2 - h * t), sz * 0.026 * (1 - 0.45 * t)
            v.append((lx, ly, lz))
    v = np.array(v)
    v = np.vstack([v, [[0, row * (h / 2 - h) , 0]]])
    f = grid_faces(rows, cols, True) + [((rows - 1) * cols + j, (rows - 1) * cols + (j + 1) % cols, rows * cols) for j in range(cols)]
    ca, sa = np.cos(slope), np.sin(slope); v = v @ np.array([[ca, sa, 0], [-sa, ca, 0], [0, 0, 1]])
    cb, sb = np.cos(turn), np.sin(turn); v = v @ np.array([[cb, 0, -sb], [0, 1, 0], [sb, 0, cb]])
    v = (v + c) * [1, 1, -1]
    m = Mesh(v, f)
    fv = m.v[m.f]; nrm = np.cross(fv[:, 1] - fv[:, 0], fv[:, 2] - fv[:, 0])
    if (nrm * (fv.mean(1) - m.v.mean(0))).sum() < 0:
        m.f = m.f[:, ::-1]
    return m

def paint(w=512, h=832):
    """Chalk skin, soot round the eyes, a torn red mouth."""
    xs = X0 + (np.arange(w) + 0.5) / w * (X1 - X0); ys = Y1 - (np.arange(h) + 0.5) / h * (Y1 - Y0)
    X, Y = np.meshgrid(xs, ys); AX = np.abs(X)
    n1, n2, n3 = (noise2((h, w), (c * h // w, c), 5, s) for c, s in ((4, 1), (14, 2), (60, 3)))
    streak = noise2((h, w), (6, 90), 3, 4)
    base = np.array([0.80, 0.83, 0.79])
    col = base * (0.90 + 0.16 * (n1[..., None] - 0.5) + 0.12 * (n2[..., None] - 0.5) + 0.10 * (n3[..., None] - 0.5))
    def tint(mask, rgb, k=1.0):
        nonlocal col
        a = np.clip(mask * k, 0, 1)[..., None]
        col = col * (1 - a) + np.array(rgb) * a
    # hollow shading, cold green-blue in the recesses
    dep = np.stack([surface_depth(xs, np.full(w, yy), mouth=True) for yy in ys[::8]])
    dep = ndimage.zoom(dep, (h / dep.shape[0], 1), order=1)
    cav = np.clip(ndimage.gaussian_filter(dep, 16) - dep, -0.03, 0.05) / 0.05
    cav2 = np.clip(ndimage.gaussian_filter(dep, 5) - dep, -0.02, 0.02) / 0.02
    tint(np.clip(cav, 0, 1) * (AX < 0.6), (0.20, 0.31, 0.30), 0.72)
    tint(np.clip(cav2, 0, 1) * (AX < 0.6), (0.13, 0.17, 0.17), 0.62)
    tint(smooth(0.36, 0.66, AX + 0.06 * n2), (0.22, 0.30, 0.29), 0.72)
    tint(smooth(-0.86, -1.15, Y + 0.08 * n1), (0.20, 0.25, 0.23), 0.80)
    tint(smooth(0.62, 0.95, Y + 0.1 * n1), (0.16, 0.19, 0.19), 0.85)
    # veins
    v1 = np.abs(noise2((h, w), (9, 6), 4, 11) - 0.5); v2 = np.abs(noise2((h, w), (13, 9), 4, 12) - 0.5)
    vein = np.exp(-(v1 / 0.008) ** 2) + 0.7 * np.exp(-(v2 / 0.006) ** 2)
    tint(vein * smooth(0.15, 0.5, np.hypot(AX - 0.45, Y - 0.35) * -1 + 0.75) , (0.26, 0.36, 0.40), 0.42)
    # fine cracks in the chalk
    cr = np.abs(noise2((h, w), (22, 16), 3, 21) - 0.5)
    tint(np.exp(-(cr / 0.006) ** 2) * (n1 > 0.48), (0.34, 0.37, 0.35), 0.5)
    # soot: a ragged ring that runs down the cheeks
    ed = np.hypot((AX - EYE_X) / 0.205, (Y - EYE_Y + 0.01) / np.where(Y > EYE_Y, 0.165, 0.185))
    ring = smooth(1.45, 0.72, ed + 0.42 * (n2 - 0.5) + 0.22 * (streak - 0.5))
    tint(ring, (0.030, 0.034, 0.036), 0.97)
    run = smooth(0.60, 0.74, streak) * smooth(0.21, 0.08, np.abs(AX - EYE_X)) * smooth(-0.50, -0.05, Y) * (Y < EYE_Y)
    tint(run, (0.05, 0.06, 0.06), 0.80)
    # brows: thin, high, unnatural
    by = 0.335 + 0.055 * np.sin((AX - 0.08) / 0.36 * np.pi * 0.8)
    brow = np.exp(-((Y - by) / (0.013 + 0.006 * streak)) ** 2) * smooth(0.07, 0.12, AX) * smooth(0.47, 0.34, AX)
    tint(brow, (0.05, 0.05, 0.05), 0.75)
    # eyes: black, with one pale cold ring
    ex = np.hypot(AX - EYE_X, Y - EYE_Y + 0.0)
    eo = np.hypot((AX - EYE_X) / 0.150, (Y - EYE_Y + 0.02 * (AX - EYE_X) / 0.15) / 0.096)
    eye = eo < 1.0
    ecol = np.zeros((h, w, 3)) + np.array([0.022, 0.022, 0.024])
    iris = smooth(0.064, 0.058, ex) * smooth(0.030, 0.037, ex)
    fib = 0.6 + 0.8 * noise2((h, w), (70, 70), 2, 31)
    ecol += iris[..., None] * np.array([0.72, 0.78, 0.72]) * fib[..., None]
    ecol += (smooth(0.013, 0.008, ex))[..., None] * np.array([0.85, 0.9, 0.84])
    vv = np.exp(-(np.abs(noise2((h, w), (60, 60), 2, 32) - 0.5) / 0.02) ** 2) * smooth(0.06, 0.12, ex)
    ecol += vv[..., None] * np.array([0.16, 0.01, 0.01])
    col = np.where(eye[..., None], ecol, col)
    tint(np.exp(-((eo - 1.04) / 0.07) ** 2), (0.16, 0.03, 0.03), 0.75)   # raw lids
    # mouth
    mc, mh = mouth_center(X), mouth_half(X)
    edge = np.maximum(np.abs(Y - mc) - mh, (AX - MOUTH_W) * 0.8)
    rag = edge + 0.030 * (n2 - 0.5) + 0.02 * (n3 - 0.5)
    tint(smooth(0.105, 0.03, rag), (0.24, 0.05, 0.05), 0.60)
    tint(smooth(0.052, 0.030, rag), (0.30, 0.028, 0.030), 0.95)
    lipn = noise2((h, w), (30, 130), 3, 41)
    tint((lipn > 0.55) * smooth(0.055, 0.03, rag), (0.12, 0.012, 0.015), 0.6)
    drip = smooth(0.62, 0.72, noise2((h, w), (2, 60), 2, 42)) * smooth(-1.0, -0.62, Y) * (Y < mc) * smooth(0.36, 0.2, AX)
    tint(drip, (0.20, 0.02, 0.02), 0.75)
    ear = smooth(0.12, 0.0, np.hypot((AX - MOUTH_W - 0.03) / 1.0, (Y - (mouth_center(MOUTH_W) + 0.03)) * 1.5) + 0.05 * (n2 - 0.5))
    tint(ear, (0.22, 0.02, 0.025), 0.9)
    inside = edge < 0.004
    # teeth and gums share the opening: gum at the edge, stained enamel toward the bite
    bite = np.clip(np.abs(Y - mc) / np.maximum(mh, 1e-3), 0, 1)
    enamel = np.array([0.66, 0.60, 0.44]) * (0.70 + 0.45 * noise2((h, w), (40, 120), 3, 51))[..., None]
    enamel = enamel * (1 - 0.55 * smooth(0.45, 0.95, bite)[..., None])
    enamel = enamel * (1 - np.array([0.25, 0.85, 0.85]) * (smooth(0.55, 0.95, bite + 0.5 * (n3 - 0.5)))[..., None] * 0.85)
    enamel *= (1 - 0.35 * smooth(0.25, 0.48, AX))[..., None]
    col = np.where(inside[..., None], enamel, col)
    # under the nose stays in shadow
    tint(smooth(1.35, 0.6, np.hypot((AX - 0.080) / 0.062, (Y + 0.312) / 0.034)), (0.10, 0.12, 0.12), 0.85)
    # nostrils
    tint(smooth(1.5, 0.7, np.hypot((AX - 0.042) / 0.030, (Y + 0.300) / 0.020)), (0.03, 0.03, 0.03), 0.95)
    # reserved dark texels, for thread and the back of the mouth
    col[:10, :10] = (0.02, 0.018, 0.018); col[:10, 14:24] = (0.05, 0.006, 0.008)
    return np.clip(col, 0, 1)
