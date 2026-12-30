"""Synthesises the ASHTIDE score, guns and horns, and copies the CC0 foley.

usage: python3 build_audio.py <game-sound-effects sounds dir> <out dir>    (needs numpy, ffmpeg)
       python3 build_audio.py synth <out dir>    only the synthesised opening, arena and spitter sounds
"""
import os, shutil, subprocess, sys
import numpy as np
SRC, OUT = sys.argv[1:3]; SR = 44100; os.makedirs(OUT, exist_ok=True); R = np.random.default_rng(7)

COPY = {**{f'step_{i}': f'impact-sounds/footstep_concrete_00{i}' for i in range(4)}, **{f'zombie_{i}': f'opengameart/zombie-{i}' for i in range(1, 6)},
        **{f'roar_{i}': f'opengameart/roar-{i}' for i in range(1, 6)}, **{f'flesh_{i}': f'opengameart/squish-{i}' for i in range(1, 5)},
        **{f'metal_{i}': f'impact-sounds/impactMetal_heavy_00{i}' for i in range(3)}, **{f'punch_{i}': f'impact-sounds/impactPunch_heavy_00{i}' for i in range(3)},
        'scream': 'opengameart/scream-1', 'reload_out': 'opengameart/reload-1', 'reload_full': 'opengameart/reload-2', 'reload_in': 'opengameart/reload-3', 'reload_rack': 'opengameart/reload-4',
        'heartbeat': 'opengameart/heartbeat-2', 'fire_loop': 'opengameart/campfire-1', 'wind_loop': 'opengameart/wind-4', 'generator_loop': 'freesound/generator-2',
        'explosion_a': 'sci-fi-sounds/lowFrequency_explosion_000', 'explosion_b': 'sci-fi-sounds/explosionCrunch_004', 'breath': 'opengameart/breath-3',
        'whoosh': 'opengameart/whoosh-4', 'dry': 'rpg-audio/metalClick', 'latch': 'rpg-audio/metalLatch', 'click': 'interface-sounds/click_001', 'confirm': 'interface-sounds/confirmation_002',
        'denied': 'interface-sounds/error_004', 'pickup': 'interface-sounds/confirmation_001', 'sting': 'opengameart/sting-2', 'thunder': 'opengameart/thunder-1', 'casing': 'freesound/casing-1'}


def t(d): return np.arange(int(d * SR)) / SR
def env(n, a, d): x = np.arange(n) / SR; return np.minimum(1, x / max(a, 1e-4)) * np.exp(-x / d)
def band(x, lo, hi):
    f = np.fft.rfft(x); q = np.fft.rfftfreq(len(x), 1 / SR); f *= 1 / (1 + (q / hi) ** 6) * (1 - 1 / (1 + (q / max(lo, 1)) ** 4)); return np.fft.irfft(f, len(x))
def noise(n): return R.standard_normal(n)
def verb(x, d=1.8, wet=.3, tail=1.5, lo=120, hi=5000):
    n = int(d * SR); ir = band(noise(n), lo, hi) * np.exp(-np.arange(n) / SR * 6.9 / d); ir /= np.sqrt((ir ** 2).sum()); m = len(x) + int(tail * SR); N = 1 << int(np.ceil(np.log2(m + n)))
    w = np.fft.irfft(np.fft.rfft(x, N) * np.fft.rfft(ir, N), N)[:m]; o = np.zeros(m); o[:len(x)] = x; return o + wet * w


def save(name, x, peak=.9, q=4, loop=False):
    x = np.atleast_2d(x); x = x / (np.abs(x).max() + 1e-9) * peak
    pcm = (x.T * 32767).astype('<i2').tobytes()
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 's16le', '-ar', str(SR), '-ac', str(x.shape[0]), '-i', '-', '-c:a', 'libvorbis', '-q:a', str(q), f'{OUT}/{name}.ogg'], input=pcm, check=True)


def gun(name, crack, body_hz, body_d, mech, wet, tail):
    n = int(.6 * SR); x = t(.6)[:n]
    c = band(noise(n), 700, crack) * env(n, .0004, .016) * 1.6 + band(noise(n), 150, 2600) * env(n, .001, .055)
    b = np.sin(2 * np.pi * (body_hz * x + body_hz * .035 * (1 - np.exp(-x / .03)))) * env(n, .001, body_d) * 1.5
    m = np.zeros(n); k = int(.055 * SR); m[k:] = band(noise(n - k), 2500, 9000) * env(n - k, .0005, .012) * mech
    y = np.tanh((c + b) * 2.2) + m
    save(name, verb(y, tail, wet, tail * .7, 90, 3800))


def chord(freqs, d, det=.004, bright=6, voices=3):
    x = t(d); L, Rr = np.zeros(len(x)), np.zeros(len(x))
    for f in freqs:
        for v in range(voices):
            ff = f * (1 + det * (v - (voices - 1) / 2)); ph = R.random() * 6.28; s = sum(np.sin(2 * np.pi * ff * h * x + ph * h) / h ** 1.6 for h in range(1, bright)); p = R.random()
            L += s * p; Rr += s * (1 - p)
    return np.stack([L, Rr])


def wrap(x, n):
    """fold the tail back on the start so the loop is seamless"""
    o = x[..., :n].copy(); r = x[..., n:]; o[..., :r.shape[-1]] += r; return o


def score():
    # D minor / phrygian colour, 75 bpm menu bed and 150 bpm combat layer
    beat = 60 / 75; bars = 16; L = int(bars * 4 * beat * SR); bed = np.zeros((2, L + 6 * SR))
    prog = [[73.42, 110, 174.61], [77.78, 116.54, 155.56], [73.42, 110, 164.81], [65.41, 98, 155.56]] * 2
    for i, c in enumerate(prog):
        d = 8 * beat + 3; s = chord(c, d); e = np.minimum(1, t(d) / 2.5) * np.minimum(1, (d - t(d)) / 3); a = int(i * 8 * beat * SR); s = s * e; bed[:, a:a + s.shape[1]] += s * .16
    for i, (n, at) in enumerate([(587.33, 2), (523.25, 6), (440, 9), (466.16, 14), (587.33, 18), (698.46, 21), (440, 25), (415.3, 30), (587.33, 34), (523.25, 38), (349.23, 41), (440, 46), (466.16, 50), (440, 54), (293.66, 58)]):
        d = 5; x = t(d); s = sum(np.sin(2 * np.pi * n * h * x) * np.exp(-x * (1.1 + h * .7)) / h ** 1.3 for h in (1, 2.01, 3.02, 4.9)); a = int(at * beat * SR); p = .3 + .4 * (i % 2); bed[0, a:a + len(s)] += s * .15 * p; bed[1, a:a + len(s)] += s * .15 * (1 - p)
    wet = np.stack([verb(bed[i], 4.5, .55, 2) for i in (0, 1)]); air = band(noise(wet.shape[1]), 200, 900) * .03; save('music_menu', wrap(wet + air, L), .7, 3)
    beat = 60 / 140; bars = 16; L = int(bars * 4 * beat * SR); m = np.zeros((2, L + 4 * SR)); x = t(.5)
    kick = np.tanh(np.sin(2 * np.pi * (46 * x + 9 * (1 - np.exp(-x / .025)))) * env(len(x), .001, .13) * 2.5)
    tom = np.sin(2 * np.pi * (88 * x + 6 * (1 - np.exp(-x / .03)))) * env(len(x), .001, .12) + band(noise(len(x)), 200, 1500) * env(len(x), .001, .03) * .5
    clank = sum(np.sin(2 * np.pi * f * x) for f in (523, 811, 1307, 2113)) * env(len(x), .0005, .05) * .3 + band(noise(len(x)), 1500, 7000) * env(len(x), .0005, .05)
    hat = band(noise(len(x)), 6000, 14000) * env(len(x), .0005, .02)
    def hit(s, b, g, p=.5):
        a = int(b * beat * SR); m[0, a:a + len(s)] += s * g * (1 - p) * 2; m[1, a:a + len(s)] += s * g * p * 2
    for bar in range(bars):
        b = bar * 4
        for k in (0, .75, 1.5, 2.5): hit(kick, b + k, .85)
        for k in (1, 3): hit(clank, b + k, .30, .45)
        for k in np.arange(0, 4, .5): hit(hat, b + k + .25, .10, .7)
        if bar % 4 == 3:
            for i, k in enumerate(np.arange(2, 4, .25)): hit(tom, b + k, .35 + .04 * i, .2 + .08 * i)
        root = [36.71, 36.71, 38.89, 32.70][bar // 2 % 4]
        for k in np.arange(0, 4, .5):
            d = beat * .45; y = t(d); s = sum(np.sin(2 * np.pi * root * h * y) / h for h in range(1, 12)); s = np.tanh(s * 1.8) * np.minimum(1, y / .004) * np.exp(-y * 5) * (1 if k % 1 == 0 else .7); hit(s, b + k, .26)
    for i, c in enumerate([[146.83, 174.61, 220], [146.83, 174.61, 233.08], [155.56, 196, 233.08], [130.81, 155.56, 196]] * 2):
        d = 8 * beat + 1; s = chord(c, d, .007, 9, 4); e = np.minimum(1, t(d) / 1.2) * np.minimum(1, (d - t(d)) / 1.0) * (.6 + .4 * np.sign(np.sin(2 * np.pi * t(d) / (beat * .5))).clip(0)); e = np.convolve(e, np.ones(300) / 300, 'same'); a = int(i * 8 * beat * SR); m[:, a:a + s.shape[1]] += s * e * .045
    wet = np.stack([verb(m[i], 1.6, .16, 1) for i in (0, 1)]); save('music_combat', wrap(np.tanh(wet * .9), L), .75, 3)


def sweep(f0, f1, d, curve=1.0):
    x = t(d); f = f0 + (f1 - f0) * (x / d) ** curve; return np.sin(2 * np.pi * np.cumsum(f) / SR)


def opening():
    """Sounds for the opening. All synthesised here."""
    # slow swell under the name: stacked fifths over a deep bed, opening up in brightness
    d = 7.5; x = t(d); up = np.minimum(1, x / 3.2) ** 1.6 * np.minimum(1, (d - x) / 1.2)
    bed = chord([36.71, 55, 73.42, 110], d, .003, 7, 4); top = chord([146.83, 220, 293.66, 440], d, .005, 10, 4)
    sw = bed * up * .5 + top * (np.clip((x - 1.4) / 2.4, 0, 1) ** 2 * np.minimum(1, (d - x) / 1.6)) * .16
    bell = sum(np.sin(2 * np.pi * f * x) * np.exp(-np.maximum(0, x - 2.6) * k) * (x > 2.6) * g for f, k, g in ((293.66, 1.1, .5), (441.2, 1.5, .35), (733, 2.2, .22), (1174, 3.1, .12)))
    save('name_swell', np.stack([verb(sw[i] + bell * .8 + band(noise(len(x)), 60, 400) * up * .10, 4.5, .5, 2.5) for i in (0, 1)]), .85, 4)
    # low room tone with a slow beat between two detuned tones, loops cleanly over 8 s
    d = 8; x = t(d); hum = sum(np.sin(2 * np.pi * f * x) * g for f, g in ((38, 1), (38.5, .9), (57, .35), (76.25, .2))); air = band(noise(len(x) + SR), 70, 420)
    a = air[:len(x)].copy(); k = np.linspace(0, 1, SR); a[:SR] = a[:SR] * k + air[len(x):] * (1 - k); save('dread_loop', hum * .5 + a * .22, .6, 3)
    # metal groaning far away
    d = 2.8; x = t(d); g = sum(np.sin(2 * np.pi * np.cumsum(f * (1 + .06 * np.sin(2 * np.pi * r * x + p) + .03 * np.sin(2 * np.pi * r * 3.1 * x))) / SR) * a for f, r, p, a in ((163, .7, 0, 1), (241, .9, 1, .7), (397, 1.3, 2, .45), (612, .6, 3, .3)))
    save('creak', verb(band(g * (1 + .6 * band(noise(len(x)), 8, 40) * 3) * np.minimum(1, x / .5) * np.minimum(1, (d - x) / 1.2), 120, 2400), 3.5, .8, 2.5, 120, 2600), .6)
    # one heavy dragged step
    x = t(.9); st = np.sin(2 * np.pi * (52 * x + 5 * (1 - np.exp(-x / .02)))) * env(len(x), .002, .07) + band(noise(len(x)), 300, 2600) * np.clip((x - .18) / .1, 0, 1) * np.exp(-np.maximum(0, x - .25) * 7) * .22
    save('drag_step', verb(st, 2.6, .7, 1.6, 80, 2200), .7)
    # breath close to the ear
    d = 2.6; x = t(d); inh = np.exp(-((x - .55) / .28) ** 2); out = np.exp(-((x - 1.65) / .42) ** 2); n = noise(len(x))
    v = band(n, 500, 2300) * inh * .5 + band(n, 220, 1500) * out + band(n, 70, 240) * out * (1 + .8 * np.sign(np.sin(2 * np.pi * 27 * x))) * .7
    save('near_breath', np.stack([v, .55 * np.roll(v, 24)]), .75)
    # power dying: a tone sliding down into nothing
    d = 1.6; x = t(d); save('lights_out', verb((np.tanh(sweep(190, 28, d, .6) * 2) * .6 + np.sin(2 * np.pi * 50 * x) * .3) * np.exp(-x * 1.7) + band(noise(len(x)), 1500, 7000) * env(len(x), .0005, .03), 2.4, .4, 1.4), .85)
    # the hit: a torn, falling shriek over a sub drop. One event, no repeats
    d = 2.2; x = t(d); vib = 1 + .035 * np.sin(2 * np.pi * 31 * x); sh = np.zeros(len(x))
    for f, g in ((620, 1), (655, .9), (931, .7), (1387, .5), (1960, .35)): sh += np.sin(2 * np.pi * np.cumsum(f * vib * (1 - .28 * (x / d) ** .7)) / SR + 3 * band(noise(len(x)), 30, 120)) * g
    sh = np.tanh(sh * 1.6) * np.minimum(1, x / .012) * np.exp(-x * 2.4); sub = np.sin(2 * np.pi * np.cumsum(70 * np.exp(-x * 1.3) + 26) / SR) * np.minimum(1, x / .004) * np.exp(-x * 1.8)
    y = sh * .5 + sub + band(noise(len(x)), 200, 5000) * env(len(x), .001, .18) * .7
    save('scare', np.stack([verb(np.roll(y, k), 3.2, .45, 2.4) for k in (0, 190)]), .95, 4)


def arena():
    x = t(.16); save('tick', np.sin(2 * np.pi * 440 * x) * env(len(x), .001, .04) + band(noise(len(x)), 900, 4000) * env(len(x), .0005, .008) * .5, .5)
    x = t(.8); save('go', verb(np.tanh(sum(np.sin(2 * np.pi * f * x) for f in (220, 293.66, 440)) * .8) * env(len(x), .004, .22), 1.6, .35, 1), .6)
    x = t(.9); up = sum(np.sin(2 * np.pi * f * x) * np.exp(-np.maximum(0, x - i * .13) * 6) * (x > i * .13) for i, f in enumerate((293.66, 392, 587.33))); save('zone_won', verb(up, 1.8, .4, 1.2), .55)
    dn = sum(np.sin(2 * np.pi * f * x) * np.exp(-np.maximum(0, x - i * .15) * 5) * (x > i * .15) for i, f in enumerate((311.1, 233.1, 155.6))); save('zone_lost', verb(np.tanh(dn * 1.5), 1.8, .4, 1.2), .55)


def spitter():
    # rising gurgle: the tell before a throw
    d = 1.0; x = t(d); b = band(noise(len(x)), 180, 1100) * (np.sin(2 * np.pi * np.cumsum(9 + 22 * x) / SR) > 0) * np.minimum(1, x / .7) * np.minimum(1, (d - x) / .08)
    save('spit_charge', verb(b + np.tanh(sweep(70, 165, d) * 2) * x * .5, 1.0, .25, .6), .8)
    x = t(.45); save('spit_throw', verb(band(noise(len(x)), 300, 3200) * env(len(x), .004, .07) + sweep(240, 80, .45, .5) * env(len(x), .002, .08), 1.0, .3, .6), .8)
    d = 1.4; x = t(d); fz = band(noise(len(x)), 2200, 9000) * np.exp(-x * 2.6) * (.6 + .4 * np.sin(2 * np.pi * 17 * x)); save('spit_burn', verb(fz * .6 + band(noise(len(x)), 90, 900) * env(len(x), .001, .09) * 1.4, 1.2, .25, .6), .7)


if __name__ == '__main__':
    opening(); arena(); spitter()
    if SRC == 'synth': sys.exit()
    for k, v in COPY.items():
        subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', f'{SRC}/{v}.mp3', '-c:a', 'libvorbis', '-q:a', '3', f'{OUT}/{k}.ogg'], check=True)
    gun('gun_pistol', 7500, 120, .06, .5, .30, 1.1); gun('gun_rifle', 9000, 92, .075, .35, .28, 1.3); gun('gun_shotgun', 5200, 62, .13, .1, .45, 1.9)
    x = t(3.4); h = sum(np.tanh(np.sin(2 * np.pi * f * x) * 2) * g for f, g in ((98, 1), (123.5, .7), (196, .35))) * np.minimum(1, x / .12) * np.minimum(1, (3.4 - x) / .4); save('ship_horn', verb(band(h, 60, 1400), 3.5, .5, 3))
    x = t(5); h = np.sin(2 * np.pi * (58 * x + 2 * np.sin(x * .8))) + .5 * np.sin(2 * np.pi * 87 * x) + .3 * np.sin(2 * np.pi * 116.6 * x); save('wave_start', verb(h * np.minimum(1, x / 1.4) * np.exp(-np.maximum(0, x - 1.6) * 1.3) + band(noise(len(x)), 80, 500) * np.exp(-x * 2) * .6, 4, .6, 3))
    x = t(.9); h = sum(np.sin(2 * np.pi * f * x) * np.exp(-np.maximum(0, x - i * .11) * 6) * (x > i * .11) for i, f in enumerate((293.7, 440, 587.3))); save('wave_clear', verb(h, 2.5, .5, 2), .6)
    x = t(.12); save('hitmark', np.sin(2 * np.pi * 1900 * x) * env(len(x), .0005, .012) + band(noise(len(x)), 2000, 6000) * env(len(x), .0005, .006), .5); save('headshot', np.sin(2 * np.pi * 2700 * x) * env(len(x), .0005, .03) + np.sin(2 * np.pi * 1350 * x) * env(len(x), .0005, .02), .5)
    x = t(12); w = band(noise(len(x)), 60, 900); sw = (.35 + .65 * np.sin(np.pi * x / 6 * 1) ** 2) ; save('sea_loop', w * sw * np.minimum(1, np.minimum(x, 12 - x) / .4 + .3), .6, 2)
    score()
