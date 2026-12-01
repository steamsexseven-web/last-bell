"""Procedural PBR texture generator for AFTERBELL.
Every texture is generated here from tileable noise (no third-party images), so all
outputs are original and license-free. Produces albedo (*_a.png), normal (*_n.png)
and roughness (*_r.png) maps, 512x512, seamlessly tiling."""
import numpy as np
from PIL import Image
import os, sys
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'textures')
N = 512
rng = np.random.default_rng(1337)

def tnoise(scale, octaves=4, seed=0):
    """Tileable fractal noise via random spectrum (FFT) -> wraps perfectly."""
    r = np.random.default_rng(seed)
    out = np.zeros((N, N))
    amp = 1.0
    for o in range(octaves):
        f = scale * (2 ** o)
        g = r.standard_normal((N, N))
        F = np.fft.fft2(g)
        ky = np.fft.fftfreq(N)[:, None] * N
        kx = np.fft.fftfreq(N)[None, :] * N
        k = np.sqrt(kx * kx + ky * ky)
        filt = np.exp(-(k / f) ** 2)
        layer = np.real(np.fft.ifft2(F * filt))
        layer = (layer - layer.mean()) / (layer.std() + 1e-9)
        out += layer * amp
        amp *= 0.5
    out = (out - out.min()) / (out.max() - out.min())
    return out

def normal_from_height(h, strength=4.0):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    nz = np.ones_like(h)
    l = np.sqrt(dx * dx + dy * dy + nz * nz)
    n = np.stack([-dx / l, dy / l, nz / l], -1)
    return ((n * 0.5 + 0.5) * 255).astype(np.uint8)

def save(name, albedo, height, rough, nstr=4.0):
    a = np.clip(albedo * 255, 0, 255).astype(np.uint8)
    Image.fromarray(a, 'RGB').save(os.path.join(OUT, name + '_a.png'), optimize=True)
    Image.fromarray(normal_from_height(height, nstr), 'RGB').save(os.path.join(OUT, name + '_n.png'), optimize=True)
    Image.fromarray(np.clip(rough * 255, 0, 255).astype(np.uint8), 'L').save(os.path.join(OUT, name + '_r.png'), optimize=True)
    print('wrote', name)

def col(c):
    return np.array(c, dtype=float)[None, None, :] / 255.0

yy, xx = np.mgrid[0:N, 0:N]

def tiles(n_tiles, grout_px, base_cols, var=0.06, seed=1):
    r = np.random.default_rng(seed)
    t = N // n_tiles
    gx, gy = xx // t, yy // t
    ids = (gy * n_tiles + gx)
    tone = r.uniform(-var, var, n_tiles * n_tiles)[ids]
    which = ((gx + gy) % len(base_cols))
    alb = np.zeros((N, N, 3))
    for i, c in enumerate(base_cols):
        m = which == i
        alb[m] = np.array(c) / 255.0
    alb += tone[..., None]
    grout = ((xx % t) < grout_px) | ((yy % t) < grout_px)
    return alb, grout, t

def terrazzo():
    alb, grout, t = tiles(4, 3, [(188, 184, 172), (168, 162, 150)], 0.035, 2)
    speck = tnoise(180, 2, 3)
    chips = (np.random.default_rng(4).random((N, N)) > 0.985)
    alb = alb * (0.92 + 0.12 * speck[..., None])
    alb[chips] *= 0.55
    dirt = tnoise(6, 4, 5)
    alb *= (0.85 + 0.15 * dirt[..., None])
    alb[grout] = (72 / 255, 68 / 255, 62 / 255)
    h = 0.6 + 0.1 * speck
    h[grout] = 0.2
    rough = 0.35 + 0.25 * dirt
    rough[grout] = 0.9
    save('floor_terrazzo', alb, h, rough, 3)

def linoleum():
    base = col((116, 92, 70))
    n1 = tnoise(10, 5, 11)
    alb = base * (0.82 + 0.3 * n1[..., None])
    marks = tnoise(40, 3, 12) > 0.78
    alb[marks] *= 0.8
    seam = (xx % 256) < 2
    alb[seam] *= 0.6
    h = 0.5 + 0.05 * n1
    h[seam] = 0.3
    save('floor_linoleum', alb, h, 0.45 + 0.3 * tnoise(8, 3, 13), 2)

def planks(name, base, n_rows, seed, light=0.0):
    r = np.random.default_rng(seed)
    ph = N // n_rows
    row = np.minimum(yy // ph, n_rows - 1)
    off = r.integers(0, N, n_rows + 1)[row]
    plen = N // 2
    pid = ((xx + off) // plen) + row * 10
    tone = r.uniform(-0.12, 0.12, 400)[pid % 400]
    grain = tnoise(4, 5, seed + 1)
    streak = np.sin((yy * 0.9 + grain * 40) * 0.6) * 0.5 + 0.5
    alb = col(base) * (0.85 + 0.15 * streak[..., None] + tone[..., None] + light)
    alb *= (0.9 + 0.12 * tnoise(20, 3, seed + 2)[..., None])
    gap = ((yy % ph) < 2) | (((xx + off) % plen) < 2)
    alb[gap] *= 0.45
    h = 0.55 + 0.05 * streak
    h[gap] = 0.25
    rough = 0.45 + 0.25 * tnoise(10, 3, seed + 3)
    save(name, alb, h, rough, 3)

def plaster():
    n = tnoise(12, 6, 21)
    alb = col((214, 208, 190)) * (0.9 + 0.12 * n[..., None])
    stain = tnoise(3, 3, 22)
    alb *= (1 - 0.12 * np.clip(stain - 0.6, 0, 1)[..., None] * 2.5)
    h = n * 0.6 + tnoise(90, 2, 23) * 0.4
    save('wall_plaster', alb, h, 0.8 + 0.15 * n, 2.5)

def ceiling():
    alb, grout, t = tiles(2, 4, [(206, 204, 196)], 0.02, 31)
    pores = tnoise(200, 1, 32)
    alb = alb * (0.88 + 0.14 * pores[..., None])
    stain = tnoise(4, 3, 33) > 0.82
    alb[stain] = alb[stain] * np.array([0.82, 0.74, 0.6])
    alb[grout] = (110 / 255, 108 / 255, 104 / 255)
    h = 0.6 + 0.2 * pores
    h[grout] = 0.1
    save('ceiling_tile', alb, h, 0.92 * np.ones((N, N)), 3)

def concrete(name='concrete', base=(128, 126, 122), seed=41):
    n = tnoise(8, 6, seed)
    pits = np.random.default_rng(seed).random((N, N)) > 0.992
    alb = col(base) * (0.75 + 0.4 * n[..., None])
    alb[pits] *= 0.5
    h = n * 0.8
    h[pits] = 0.0
    save(name, alb, h, 0.85 + 0.1 * n, 4)

def painted_metal(name, base, seed):
    n = tnoise(30, 3, seed)
    scratches = np.zeros((N, N))
    r = np.random.default_rng(seed)
    for _ in range(90):
        x0, y0, L, a = r.integers(0, N), r.integers(0, N), r.integers(10, 60), r.uniform(0, 3.14)
        for i in range(L):
            scratches[int(y0 + i * np.sin(a)) % N, int(x0 + i * np.cos(a)) % N] = 1
    rust = tnoise(5, 4, seed + 1) > 0.8
    alb = col(base) * (0.9 + 0.12 * n[..., None])
    alb[scratches > 0] = alb[scratches > 0] * 0.4 + 0.5
    alb[rust] = alb[rust] * 0.4 + np.array([0.35, 0.18, 0.08])
    rough = 0.45 + 0.2 * n
    rough[scratches > 0] = 0.3
    rough[rust] = 0.9
    save(name, alb, 0.5 + 0.1 * n - 0.2 * scratches, rough, 2)

def facade():
    n = tnoise(10, 5, 51)
    alb = col((196, 150, 128)) * (0.85 + 0.2 * n[..., None])
    streak = tnoise(2, 3, 52)[..., None] * ((yy / N)[..., None])
    alb *= 1 - 0.18 * streak
    save('facade_plaster', alb, n, 0.9 * np.ones((N, N)), 3)

def asphalt():
    n = tnoise(120, 3, 61)
    alb = col((70, 70, 72)) * (0.7 + 0.5 * n[..., None]) * (0.85 + 0.2 * tnoise(6, 3, 62)[..., None])
    save('asphalt', alb, n, 0.9 * np.ones((N, N)), 3)

def grass():
    n = tnoise(80, 3, 71)
    big = tnoise(4, 3, 72)
    alb = col((58, 74, 40)) * (0.6 + 0.6 * n[..., None]) * (0.8 + 0.3 * big[..., None])
    save('grass', alb, n, 0.95 * np.ones((N, N)), 5)

def fabric():
    weave = (np.sin(xx * 1.6) * np.sin(yy * 1.6)) * 0.5 + 0.5
    n = tnoise(10, 3, 81)
    alb = col((92, 30, 34)) * (0.8 + 0.15 * weave[..., None] + 0.15 * n[..., None])
    save('fabric_curtain', alb, weave, 0.95 * np.ones((N, N)), 1.5)

def chalkboard():
    n = tnoise(6, 5, 91)
    smudge = tnoise(3, 3, 92)
    alb = col((40, 58, 48)) * (0.85 + 0.2 * n[..., None]) + 0.12 * np.clip(smudge - 0.55, 0, 1)[..., None]
    save('chalkboard', alb, n * 0.2, 0.9 * np.ones((N, N)), 1)

if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    terrazzo(); linoleum(); plaster(); ceiling(); concrete(); concrete('concrete_dark', (88, 86, 84), 42)
    planks('wood_parquet', (128, 84, 50), 16, 101)
    planks('wood_gym', (186, 140, 88), 12, 111, 0.05)
    planks('wood_furniture', (150, 106, 66), 8, 121)
    planks('wood_dark', (88, 56, 34), 10, 131)
    painted_metal('metal_locker', (52, 78, 122), 141)
    painted_metal('metal_grey', (120, 124, 128), 151)
    painted_metal('metal_green', (66, 98, 76), 161)
    facade(); asphalt(); grass(); fabric(); chalkboard()
