"""Speaks the quarrel in English with Kokoro-82M (Apache 2.0) and places both voices on the open quay.

usage: python3 build_voice.py <dir with model.onnx, tokenizer.json, am_*.bin> <out dir>
Needs: pip install kokoro-onnx soundfile numpy, ffmpeg. The voices are synthetic; no real person is imitated.
"""
import json, subprocess, sys
import numpy as np
import onnxruntime as ort
from kokoro_onnx.tokenizer import Tokenizer
SRC, OUT = sys.argv[1:3]; SR = 24000; R = np.random.default_rng(2)
VOCAB = json.load(open(f'{SRC}/tokenizer.json'))['model']['vocab']; net = ort.InferenceSession(f'{SRC}/model.onnx', providers=['CPUExecutionProvider']); tok = Tokenizer()
OBADA, YOUNIS = ('am_fenrir', 1.0), ('am_onyx', .97)
LINES = {   # key: voice, [(text, speed, gain, pause after)]
    'voice_q1': (OBADA, [('My brother was behind that gate, Younis.', .92, .9, .28), ('You heard him call.', .90, .95, .35), ('And you shut it!', .95, 1.1, 0)]),
    'voice_q2': (YOUNIS, [('There were a hundred of them behind him.', .90, .85, .25), ("If I'd opened it, nobody would be left to blame me.", .92, .9, 0)]),
    'voice_q3': (OBADA, [("We swore we'd walk out together.", .98, 1.05, .12), ('All of us!', .95, 1.25, 0)]),
    'voice_q4': (YOUNIS, [("There's something I never told you, Obada.", .84, .7, .45), ("You won't forgive me if I do.", .82, .62, 0)]),
    'voice_q5': (OBADA, [('Then take your fuel, and whoever thinks like you.', .97, 1.0, .25), ('The light is mine.', .90, 1.05, .25), ("I'll find who's still alive.", .92, .95, 0)]),
    'voice_q6': (YOUNIS, [('And the quay is mine.', .88, .95, .35), ("Cross it, and I won't see a friend.", .86, .9, 0)]),
}


def speak(text, voice, speed):
    ph = tok.phonemize(text, 'en-us'); ids = [VOCAB[c] for c in ph if c in VOCAB]; st = np.fromfile(f'{SRC}/{voice}.bin', 'f4').reshape(-1, 1, 256)[len(ids)]
    names = [i.name for i in net.get_inputs()]; y = net.run(None, dict(zip(names, ([[0, *ids, 0]], st, np.array([speed], 'f4')))))[0].ravel()
    i = np.nonzero(np.abs(y) > .012)[0]; return y[max(0, i[0] - 500):i[-1] + 1800]


def place(x):
    """Close microphone, warm chest, a little saturation, and the slap of open water and steel behind it."""
    n = len(x) + int(.9 * SR); f = np.fft.rfftfreq(n, 1 / SR); X = np.fft.rfft(x, n); X *= 1 / (1 + (70 / np.maximum(f, 1)) ** 4) * (1 + .5 * np.exp(-((f - 170) / 90) ** 2) + .25 * np.exp(-((f - 3200) / 1300) ** 2)); y = np.fft.irfft(X, n)
    y = np.tanh(y / np.abs(y).max() * 1.7); m = int(1.1 * SR); ir = R.standard_normal(m) * np.exp(-np.arange(m) / SR * 5.5); I = np.fft.rfft(ir, n + m); I[np.fft.rfftfreq(n + m, 1 / SR) > 3200] *= .15; w = np.fft.irfft(np.fft.rfft(y, n + m) * I, n + m)[:n]
    y = y + .075 * w / np.abs(w).max() * 1.6
    for d, g in ((.093, .10), (.171, .06)): k = int(d * SR); y[k:] += g * y[:-k]
    return y


for key, ((voice, pitch), parts) in LINES.items():
    out = []
    for text, speed, gain, pause in parts: out += [speak(text, voice, speed / pitch) * gain, np.zeros(int(pause * SR * pitch))]
    x = np.concatenate(out); x = np.interp(np.arange(0, len(x) - 1, pitch), np.arange(len(x)), x); y = place(x); y = y / np.abs(y).max() * .92
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 's16le', '-ar', str(SR), '-ac', '1', '-i', '-', '-c:a', 'libvorbis', '-ar', '44100', '-q:a', '5', f'{OUT}/{key}.ogg'], input=(y * 32767).astype('<i2').tobytes(), check=True)
    print(f'{key} {len(x) / SR:.2f}s')
