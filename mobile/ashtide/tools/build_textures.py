"""Bakes the original ASHTIDE textures: noise set, ash sky panorama, FX sprites and the app icon.
usage: python3 build_textures.py <out dir>   (needs numpy, pillow)"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
OUT = sys.argv[1]; R = np.random.default_rng(11); os.makedirs(OUT, exist_ok=True)

def vnoise(n, cells):
    g = R.random((cells, cells)); x = np.arange(n) / n * cells; i = x.astype(int); f = x - i; f = f * f * (3 - 2 * f); j = (i + 1) % cells
    a = g[np.ix_(i, i)]; b = g[np.ix_(i, j)]; c = g[np.ix_(j, i)]; d = g[np.ix_(j, j)]; fx, fy = f[None, :], f[:, None]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy
def fbm(n, c, o=6, g=.5): s = sum(vnoise(n, c * 2 ** i) * g ** i for i in range(o)); return (s - s.min()) / (s.max() - s.min())
def u8(a): return Image.fromarray((np.clip(a, 0, 1) * 255).astype('u1'))

def noise():
    n = 512; pts = R.random((90, 2)) * n; warp = (fbm(n, 6) - .5) * 26; y, x = np.mgrid[0:n, 0:n].astype(float); x += warp; y += warp.T; d1 = np.full((n, n), 1e9); d2 = d1.copy()
    for px, py in pts:
        dx = np.abs(x - px) % n; dx = np.minimum(dx, n - dx); dy = np.abs(y - py) % n; dy = np.minimum(dy, n - dy); d = np.hypot(dx, dy); d2 = np.where(d < d1, d1, np.minimum(d2, d)); d1 = np.minimum(d1, d)
    Image.merge('RGB', [u8((d2 - d1) / 34), u8(fbm(n, 4)), u8(fbm(n, 32, 4))]).save(f'{OUT}/noise.png')

def sky():
    W, H = 2048, 1024; v, u = np.mgrid[0:H, 0:W]; el = (0.5 - (v + .5) / H) * np.pi; az = (u + .5) / W * 2 * np.pi
    d = np.stack([np.cos(el) * np.sin(az), np.sin(el), np.cos(el) * np.cos(az)], -1)
    vol = [R.random((c,) * 3) for c in (8, 16, 32, 64, 128)]
    def n3(p, k):
        g = vol[k]; c = g.shape[0]; q = p * c / 8; i = np.floor(q).astype(int); f = q - i; f = f * f * (3 - 2 * f); o = 0
        for a in (0, 1):
            for b in (0, 1):
                for e in (0, 1): o = o + g[(i[..., 0] + a) % c, (i[..., 1] + b) % c, (i[..., 2] + e) % c] * (f[..., 0] if a else 1 - f[..., 0]) * (f[..., 1] if b else 1 - f[..., 1]) * (f[..., 2] if e else 1 - f[..., 2])
        return o
    up = np.maximum(d[..., 1], 0); pl = d / (up[..., None] * .8 + .22); w = n3(pl * .9 + 3, 0)[..., None] * 1.6
    cl = sum(n3(pl * 1.15 + w, k) * .55 ** k for k in range(5)) / sum(.55 ** k for k in range(5)); cov = np.clip((cl - .40) / .26, 0, 1); cov = cov * cov * (3 - 2 * cov)
    base = np.array([.012, .020, .034])[None, None] * (1 - up[..., None]) + np.array([.004, .007, .016]) * up[..., None]
    moon = np.array([-.45, .50, .74]); moon /= np.linalg.norm(moon); m = np.clip((d * moon).sum(-1), -1, 1); ang = np.arccos(m)
    halo = np.exp(-ang * 5.5) * .55 + np.exp(-ang * 1.7) * .10; disc = np.clip((.030 - ang) / .003, 0, 1)
    stars = (R.random((H, W)) > .9993) * R.random((H, W)) ** 2 * .7
    c = base + stars[..., None] * (1 - cov[..., None]) + np.array([.55, .72, 1.]) * (halo * (.35 + .65 * (1 - cov)))[..., None] * .42 + disc[..., None] * np.array([1, .97, .9]) * (1 - cov[..., None] * .75)
    shade = np.clip((cl - .46) * 2.2 + .35, 0, 1); lit = .012 + .05 * shade[..., None] * np.array([.6, .75, 1.]) + halo[..., None] * np.array([.55, .70, 1.]) * (.34 * (1 - shade[..., None]) + .05)
    c = c * (1 - cov[..., None] * .92) + lit * cov[..., None]
    # the burning city: ember glow low over the land side (-Z)
    city = np.clip(-d[..., 2] * .75 + .35 + .2 * np.sin(az * 5), 0, 1) ** 1.6; glow = np.exp(-np.abs(d[..., 1] - .02) * 6.5) * city * (.55 + .6 * cl)
    c += glow[..., None] * np.array([.62, .17, .035]) + (glow ** 2)[..., None] * np.array([.35, .14, .03]) + np.exp(-np.abs(d[..., 1]) * 12)[..., None] * np.array([.035, .040, .048])
    c = np.where(d[..., 1:2] < 0, c * np.exp(d[..., 1:2] * 5), c); c = c / (1 + c * .35)
    s = np.where(c < .0031308, c * 12.92, 1.055 * np.clip(c, 0, 9) ** (1 / 2.4) - .055) + (R.random((H, W, 1)) - .5) / 130
    u8(s).save(f'{OUT}/sky.jpg', quality=93)

def sprites():
    n = 256; y, x = (np.mgrid[0:n, 0:n] + .5) / n * 2 - 1; r = np.hypot(x, y); a = np.arctan2(y, x)
    def rgba(al, name, col=1.0): al = np.clip(al, 0, 1); c = np.ones((n, n)) * col; Image.merge('RGBA', [u8(c)] * 3 + [u8(al)]).save(f'{OUT}/{name}.png')
    f = fbm(n, 4); rgba((np.clip(1 - r, 0, 1) ** 1.3) * (.35 + 1.1 * f) * 1.1, 'puff'); rgba(np.clip(1 - r, 0, 1) ** 2.2, 'glow')
    st = np.clip(1 - r, 0, 1) ** 2.2 + np.clip(1 - r, 0, 1) ** 1.1 * (np.abs(np.cos(a * 3.5 + 1.1)) ** 14 * .9 + np.abs(np.cos(a * 2 + .4)) ** 26); rgba(st * (.6 + .8 * f), 'muzzle')
    rgba(np.exp(-np.abs(y) * 26) * np.clip(1 - np.abs(x), 0, 1) ** .6, 'streak'); rgba(np.clip(1.15 - r * 1.25, 0, 1) ** .9 * .8, 'blob')
    sp = np.clip((f * 1.25 + .28 - r) * 3.2, 0, 1); Image.merge('RGBA', [u8(np.full((n, n), .025))] * 3 + [u8(sp * .9)]).save(f'{OUT}/scorch.png')
    ring = np.exp(-((r - .80) / .035) ** 2) + np.exp(-((r - .68) / .015) ** 2) * .6 + np.clip(r / .8, 0, 1) ** 4 * (r < .8) * .25; rgba(ring, 'ring')

def icon():
    n = 1024; y, x = (np.mgrid[0:n, 0:n] + .5) / n; f = fbm(n, 3); c = np.zeros((n, n, 3)); c += np.array([.035, .055, .085]) * (1 - y[..., None] * .4); g = np.exp(-np.abs(y - .70) * 5.5) * (.5 + f); c += g[..., None] * np.array([1.0, .34, .06]) * .8
    lx, ly = .5, .315; ang = np.arctan2(y - ly, x - lx); rr = np.hypot(x - lx, y - ly)
    for a0 in (-.16, np.pi + .12): d = np.abs((ang - a0 + np.pi) % (2 * np.pi) - np.pi); c += (np.exp(-(d / .13) ** 2) * np.exp(-rr * 1.1) * .95)[..., None] * np.array([1, .78, .42])
    c += (np.exp(-rr * 15) * 1.6)[..., None] * np.array([1, .85, .55]); im = u8(c / (1 + c * .25)).convert('RGB').resize((n * 2, n * 2)); d = ImageDraw.Draw(im); N = 2 * n; P = lambda q: [(a * N, b * N) for a, b in q]; k = (10, 13, 18)
    d.polygon(P([(.445, .37), (.555, .37), (.60, .80), (.40, .80)]), fill=k); d.rectangle((.425 * N, .355 * N, .575 * N, .378 * N), fill=k); d.rectangle((.462 * N, .275 * N, .538 * N, .36 * N), fill=(255, 226, 160)); d.polygon(P([(.44, .278), (.56, .278), (.5, .205)]), fill=k)
    for i in (.46, .60): t = (i - .37) / .43 * .045; d.polygon(P([(.445 - t, i), (.555 + t, i), (.555 + t + .008, i + .06), (.445 - t - .008, i + .06)]), fill=(150, 38, 14))
    w = [(q / 60, .79 + .012 * np.sin(q * .55) + .02 * abs(q / 60 - .5)) for q in range(61)]; d.polygon(P(w + [(1, 1), (0, 1)]), fill=(7, 9, 13)); im = im.resize((n, n), Image.LANCZOS)
    im.resize((512, 512), Image.LANCZOS).save(f'{OUT}/icon.png'); im.resize((432, 432), Image.LANCZOS).save(f'{OUT}/icon_fg.png')

noise(); sky(); sprites(); icon()
