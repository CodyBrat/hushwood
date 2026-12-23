"""Tiling RGBA overlays laid over Roblox's own plaster, tile and concrete materials."""
import numpy as np
from scipy import ndimage
from common import *

def cracks(n, count, seed, length=(120, 260)):
    """Distance in pixels to a tiling set of forking hairline cracks, and how open each one is."""
    r = np.random.default_rng(seed); hit = np.zeros((n, n)); todo = []
    for _ in range(count):
        todo.append((*r.uniform(0, n, 2), r.uniform(0, 2 * np.pi), r.uniform(*length), 1.0))
    while todo:
        x, y, heading, left, width = todo.pop(); drift = heading
        full = left
        while left > 0:
            if r.random() < 0.10: heading = drift + r.normal(0, 0.75)          # sharp, brittle turns
            step = 0.5; x += np.cos(heading) * step; y += np.sin(heading) * step; left -= step
            i, j = int(y) % n, int(x) % n; hit[i, j] = max(hit[i, j], width * (0.35 + 0.65 * left / full))
            if width > 0.45 and left > 25 and r.random() < 0.009:
                todo.append((x, y, drift + r.choice([-1, 1]) * r.uniform(0.5, 1.2), left * r.uniform(0.3, 0.7), width * 0.6))
    wide = np.tile(hit, (3, 3)); d, (iy, ix) = ndimage.distance_transform_edt(wide == 0, return_indices=True)
    s = slice(n, 2 * n); return d[s, s], wide[iy, ix][s, s]

def crack_alpha(n, count, seed):
    d, w = cracks(n, count, seed)
    return np.exp(-(d / (0.35 + 0.95 * w)) ** 2) * (0.35 + 0.65 * w)

def peeling(n=512):
    """Upper walls: flaked paint showing stained plaster, damp runs, mould."""
    big, mid, fine = noise2((n, n), (4, 4), 5, 101, True), noise2((n, n), (10, 10), 5, 102, True), noise2((n, n), (48, 48), 2, 103, True)
    run = noise2((n, n), (3, 34), 4, 104, True)
    f = 0.55 * big + 0.36 * mid + 0.09 * fine
    bare = smooth(0.575, 0.583, f)
    rim = np.exp(-((f - 0.575) / 0.008) ** 2)                 # curled edge of the paint
    shadow = ndimage.shift(bare, (3, 2), mode="wrap") * (1 - bare)
    rgb = np.zeros((n, n, 3)); a = np.zeros((n, n))
    def over(c, al):
        nonlocal rgb, a
        al = np.clip(al, 0, 1); out = al + a * (1 - al)
        rgb = (np.asarray(c) * al[..., None] + rgb * (a * (1 - al))[..., None]) / np.maximum(out, 1e-4)[..., None]; a = out
    over((0.12, 0.15, 0.12), 0.42 * smooth(0.46, 0.70, run))
    over((0.045, 0.06, 0.05), 0.62 * smooth(0.60, 0.76, 0.6 * run + 0.4 * mid))
    plaster = np.array([0.33, 0.315, 0.26]) * (0.62 + 0.6 * fine + 0.25 * (mid - 0.5))[..., None]
    over(plaster, bare * 0.96)
    over((0.03, 0.035, 0.03), shadow * 0.55); over((0.60, 0.65, 0.57), rim * (1 - bare) * 0.30 * smooth(0.45, 0.62, fine))
    over((0.03, 0.035, 0.03), crack_alpha(n, 5, 105) * 0.85)
    mould = smooth(0.60, 0.72, noise2((n, n), (6, 6), 5, 106, True)) * (fine > 0.42)
    over((0.05, 0.075, 0.035), mould * 0.70)
    return np.dstack([rgb, a])

def grime(n=512):
    """Floors and wainscot: dirt, puddle rings, scuffs, old stains."""
    big, mid, fine = noise2((n, n), (3, 3), 5, 201, True), noise2((n, n), (9, 9), 5, 202, True), noise2((n, n), (56, 56), 2, 203, True)
    rgb = np.zeros((n, n, 3)); a = np.zeros((n, n))
    def over(c, al):
        nonlocal rgb, a
        al = np.clip(al, 0, 1); out = al + a * (1 - al)
        rgb = (np.asarray(c) * al[..., None] + rgb * (a * (1 - al))[..., None]) / np.maximum(out, 1e-4)[..., None]; a = out
    over((0.05, 0.055, 0.045), 0.60 * smooth(0.38, 0.72, 0.6 * big + 0.4 * mid))
    over((0.16, 0.13, 0.085), 0.42 * smooth(0.55, 0.70, mid)); over((0.03, 0.03, 0.025), 0.75 * smooth(0.66, 0.74, fine * 0.4 + mid * 0.6))
    ring = np.exp(-((big - 0.52) / 0.007) ** 2); over((0.04, 0.045, 0.035), 0.55 * ring)
    over((0.015, 0.018, 0.015), crack_alpha(n, 4, 205) * 0.9)
    over((0.12, 0.022, 0.018), 0.55 * smooth(0.70, 0.76, noise2((n, n), (4, 4), 5, 206, True)))
    over((0.07, 0.10, 0.04), 0.65 * smooth(0.62, 0.72, noise2((n, n), (5, 5), 5, 207, True)) * (fine > 0.4))
    return np.dstack([rgb, a])
