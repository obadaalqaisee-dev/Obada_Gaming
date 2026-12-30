"""Speaks the story in English with Kokoro-82M (Apache 2.0) and places the voices in the harbour.

usage: python3 build_voice.py <dir with model.onnx, tokenizer.json, am_*.bin, bf_emma.bin> <out dir> [keys...]
Needs: pip install kokoro-onnx soundfile numpy, ffmpeg. The voices are synthetic; no real person is imitated.
"""
import json, subprocess, sys
import numpy as np
import onnxruntime as ort
from kokoro_onnx.tokenizer import Tokenizer
SRC, OUT = sys.argv[1:3]; SR = 24000; R = np.random.default_rng(2)
VOCAB = json.load(open(f'{SRC}/tokenizer.json'))['model']['vocab']; net = ort.InferenceSession(f'{SRC}/model.onnx', providers=['CPUExecutionProvider']); tok = Tokenizer()
OBADA, YOUNIS, KANAN, NORA = ('am_fenrir', 1.0), ('am_onyx', .97), ('am_puck', .90), ('bf_emma', 1.0)
LINES = {   # key: voice, [(text, speed, gain, pause after)]
    'voice_q1': (OBADA, [('My brother was behind that gate, Younis.', .92, .9, .28), ('You heard him call.', .90, .95, .35), ('And you shut it!', .95, 1.1, 0)]),
    'voice_q2': (YOUNIS, [('There were a hundred of them behind him.', .90, .85, .25), ("If I'd opened it, nobody would be left to blame me.", .92, .9, 0)]),
    'voice_q3': (OBADA, [("We swore we'd walk out together.", .98, 1.05, .12), ('All of us!', .95, 1.25, 0)]),
    'voice_q4': (YOUNIS, [("There's something I never told you, Obada.", .84, .7, .45), ("You won't forgive me if I do.", .82, .62, 0)]),
    'voice_q5': (OBADA, [('Then take your fuel, and whoever thinks like you.', .97, 1.0, .25), ('The light is mine.', .90, 1.05, .25), ("I'll find who's still alive.", .92, .95, 0)]),
    'voice_q6': (YOUNIS, [('And the quay is mine.', .88, .95, .35), ("Cross it, and I won't see a friend.", .86, .9, 0)]),
    # the explosion
    'voice_e1': (NORA, [('Listen to me, both of you.', .95, 1, .2), ("They're not running from your guns.", .92, 1, .2), ("They're gathering.", .85, 1, 0)]),
    'voice_e2': (OBADA, [('It ends tonight, Younis.', .90, .95, 0)]),
    'voice_e3': (YOUNIS, [('Finish it, then.', .86, .95, 0)]),
    'voice_e4': (OBADA, [("I haven't forgiven you.", .88, .9, 0)]),
    'voice_e5': (YOUNIS, [('I know.', .84, .9, .35), ('Reload.', .92, 1, 0)]),
    # the secret
    'voice_s1': (KANAN, [('Obada!', .86, .95, .5), ('Open the door.', .84, .9, 0)]),
    'voice_s2': (OBADA, [("That's Kanan.", .92, .95, .2), ("He's alive!", .95, 1.15, 0)]),
    'voice_s3': (YOUNIS, [("That's his voice.", .86, .8, .25), ("It isn't him.", .84, .8, .2), ('Not any more.', .80, .7, 0)]),
    'voice_s4': (OBADA, [('How would you know?', .95, 1.1, 0)]),
    'voice_s5': (YOUNIS, [('Because I was there.', .84, .8, .35), ('The ash had already touched him.', .84, .75, .3), ("He wasn't screaming, open it.", .86, .8, .3), ('He was screaming, close it.', .82, .85, 0)]),
    'voice_s6': (YOUNIS, [('He made me swear not to tell you.', .84, .7, .3), ("I'd rather you hated me, than know that he chose.", .82, .68, 0)]),
    'voice_s7': (OBADA, [('Forty days.', .78, .7, .4), ('You let me hate you, for forty days.', .82, .75, 0)]),
    'voice_s8': (YOUNIS, [("It's what kept you alive.", .84, .8, 0)]),
    'voice_s9': (OBADA, [('Then we go down there.', .88, .9, .25), ('Together.', .84, .95, .3), ('And we bring him peace.', .84, .85, 0)]),
    # the second gate and the two endings
    'voice_g1': (KANAN, [('Brother.', .76, .8, .5), ("It's so loud, in here.", .84, .85, 0)]),
    'voice_g2': (YOUNIS, [("As long as he calls, they'll keep coming.", .90, .9, .3), ('The gate has to close.', .86, .9, .2), ('And someone has to hold it, from this side.', .84, .85, 0)]),
    'voice_g3': (YOUNIS, [('Close it, Obada.', .84, .9, .3), ('Like he asked me to.', .80, .75, 0)]),
    'voice_a1': (OBADA, [("I'm sorry.", .78, .7, .4), ('Both of you.', .78, .7, 0)]),
    'voice_b1': (OBADA, [('No.', .84, 1, .3), ('Nobody gets left behind.', .86, 1.05, 0)]),
    'voice_b2': (YOUNIS, [('You came back for me.', .84, .85, 0)]),
    'voice_b3': (OBADA, [('We swore.', .84, .85, 0)]),
    'voice_z1': (KANAN, [('Open the door.', .78, .9, 0)]),
    # called out in the fight
    'voice_bkdown_faris': (OBADA, [("I'm down! Get to me!", 1.05, 1.2, 0)]), 'voice_bkup_faris': (OBADA, [('Up! On your feet!', 1.05, 1.1, 0)]),
    'voice_bkdown_ziad': (YOUNIS, [("I'm hit! Over here!", 1.05, 1.2, 0)]), 'voice_bkup_ziad': (YOUNIS, [('Not tonight. Get up!', 1.02, 1.1, 0)]),
    # Nora on the radio
    'voice_sayintro1': (NORA, [("The light is still turning, so you're alive.", .95, 1, .25), ('Tug Nour Seven is on its way.', .95, 1, 0)]),
    'voice_sayintro2': (NORA, [('The ash comes in with the tide, and the dead come with it.', .95, 1, .2), ('Hold for five waves.', .95, 1, .2), ('Stay in the light.', .90, 1, 0)]),
    'voice_say1': (NORA, [('Those red barrels are full of fuel. Let them get close.', .97, 1, 0)]),
    'voice_say2': (NORA, [("Some of them are running now! Dodge, and don't get boxed in.", 1.02, 1.1, 0)]),
    'voice_say3': (NORA, [("There's a shotgun in the crate by the generator. Take it.", .98, 1, 0)]),
    'voice_say4': (NORA, [('Something huge is moving in the warehouse.', .92, 1, .3), ('Go for the head.', .92, 1, 0)]),
    'voice_say5': (NORA, [("I can see you from the water! One last tide, and you're out of there.", 1.0, 1.1, 0)]),
    'voice_sayboat': (NORA, [("We're at the quay! Run! Now!", 1.05, 1.2, 0)]),
    'voice_spittersay': (NORA, [('See the one hanging back? It throws embers.', .98, 1, .15), ('Move when its throat lights up.', .96, 1, 0)]),
    'voice_c1': (NORA, [("Two crews, one quay. You'd think there were enough dead already.", .92, 1, 0)]),
    'voice_c2': (NORA, [('The quay, the warehouse, the yard.', .93, 1, .2), ("You're dividing a graveyard. And the dead are going quiet. I don't like it.", .92, 1, 0)]),
    'voice_n1': (NORA, [("The fuel tanks went up under the whole city. They're all awake.", .97, 1.05, .2), ('Stay close to each other. If one of you falls, get him up.', .95, 1, 0)]),
    'voice_n5': (NORA, [("That's the last of them on the quay.", .92, 1, .3), ('Wait. Do you hear that?', .86, .9, 0)]),
    'voice_f1': (NORA, [('That voice is pulling them out of the tunnels. Get to it.', .95, 1, 0)]),
    'voice_f2': (NORA, [("They're coming from under the ground. Hold on!", 1.0, 1.1, 0)]),
    'voice_f3': (YOUNIS, [("There he is. When he calls, he's open. That's when we shoot.", .92, 1, 0)]),
}


def speak(text, voice, speed):
    ph = tok.phonemize(text, 'en-gb' if voice[0] == 'b' else 'en-us'); ids = [VOCAB[c] for c in ph if c in VOCAB]; st = np.fromfile(f'{SRC}/{voice}.bin', 'f4').reshape(-1, 1, 256)[len(ids)]
    names = [i.name for i in net.get_inputs()]; y = net.run(None, dict(zip(names, ([[0, *ids, 0]], st, np.array([speed], 'f4')))))[0].ravel()
    i = np.nonzero(np.abs(y) > .012)[0]; return y[max(0, i[0] - 500):i[-1] + 1800]


def place(x):
    """Close microphone, warm chest, a little saturation, and the slap of open water and steel behind it."""
    n = len(x) + int(.9 * SR); f = np.fft.rfftfreq(n, 1 / SR); X = np.fft.rfft(x, n); X *= 1 / (1 + (70 / np.maximum(f, 1)) ** 4) * (1 + .5 * np.exp(-((f - 170) / 90) ** 2) + .25 * np.exp(-((f - 3200) / 1300) ** 2)); y = np.fft.irfft(X, n)
    y = np.tanh(y / np.abs(y).max() * 1.7); m = int(1.1 * SR); ir = R.standard_normal(m) * np.exp(-np.arange(m) / SR * 5.5); I = np.fft.rfft(ir, n + m); I[np.fft.rfftfreq(n + m, 1 / SR) > 3200] *= .15; w = np.fft.irfft(np.fft.rfft(y, n + m) * I, n + m)[:n]
    y = y + .075 * w / np.abs(w).max() * 1.6
    for d, g in ((.093, .10), (.171, .06)): k = int(d * SR); y[k:] += g * y[:-k]
    return y


def radio(x):
    """Nora on a ship's radio: narrow band, a little crushed, a click at each end."""
    n = len(x) + int(.25 * SR); f = np.fft.rfftfreq(n, 1 / SR); X = np.fft.rfft(x, n) / (1 + (420 / np.maximum(f, 1)) ** 6) / (1 + (f / 2900) ** 8); y = np.fft.irfft(X, n); y = np.tanh(y / np.abs(y).max() * 3.2)
    h = R.standard_normal(n) * .022; y = y * .8 + h; k = int(.03 * SR); y[:k] += R.standard_normal(k) * .22 * np.linspace(1, 0, k); y[-k:] += R.standard_normal(k) * .22 * np.linspace(1, 0, k); return y


def haunt(x):
    """Kanan through the ash: his voice over a slower copy of itself, far down a tunnel."""
    n = int(len(x) * 1.25) + int(1.8 * SR); low = np.interp(np.arange(0, len(x) - 1, .80), np.arange(len(x)), x); y = np.zeros(n); y[:len(x)] += x; y[:len(low)] += low * .38
    b = R.standard_normal(n); F = np.fft.rfftfreq(n, 1 / SR); B = np.fft.rfft(b); B[(F < 500) | (F > 5000)] = 0; b = np.fft.irfft(B, n); e = np.convolve(np.abs(y), np.ones(900) / 900, 'same'); y += b / np.abs(b).max() * e * .6
    m = int(2.6 * SR); ir = R.standard_normal(m) * np.exp(-np.arange(m) / SR * 2.4); I = np.fft.rfft(ir, n + m); q = np.fft.rfftfreq(n + m, 1 / SR); I[q > 2600] *= .12; w = np.fft.irfft(np.fft.rfft(y, n + m) * I, n + m)[:n]; return y / np.abs(y).max() + .34 * w / np.abs(w).max()


ONLY = sys.argv[3:]
for key, ((voice, pitch), parts) in LINES.items():
    if ONLY and key not in ONLY: continue
    out = []
    for text, speed, gain, pause in parts: out += [speak(text, voice, speed / pitch) * gain, np.zeros(int(pause * SR * pitch))]
    x = np.concatenate(out); x = np.interp(np.arange(0, len(x) - 1, pitch), np.arange(len(x)), x); y = {'bf_emma': radio, 'am_puck': haunt}.get(voice, place)(x); y = y / np.abs(y).max() * .92
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 's16le', '-ar', str(SR), '-ac', '1', '-i', '-', '-c:a', 'libvorbis', '-ar', '44100', '-q:a', '5', f'{OUT}/{key}.ogg'], input=(y * 32767).astype('<i2').tobytes(), check=True)
    print(f'{key} {len(x) / SR:.2f}s')
