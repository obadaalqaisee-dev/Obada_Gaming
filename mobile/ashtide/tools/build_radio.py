"""Speaks the survival radio in Arabic and English with Chatterbox Multilingual (MIT) and keeps the clearest take.

usage: python3 build_radio.py <model dir> <kokoro dir> <out dir> [keys...]
model dir:  onnx-community/chatterbox-multilingual-ONNX. kokoro dir: as for build_voice.py (reference voices only).
Needs: pip install onnxruntime tokenizers librosa soundfile numpy kokoro-onnx faster-whisper, ffmpeg.
The reference voices are themselves synthetic (Kokoro-82M, Apache 2.0); no real person is imitated.
Every take is written down again by Whisper; the one closest to the script wins and the distance is printed.
"""
import difflib, json, os, re, subprocess, sys, unicodedata
import numpy as np, librosa, onnxruntime as ort
from tokenizers import Tokenizer as Tok
CB, KO, OUT = sys.argv[1:4]; ONLY = sys.argv[4:]; SR = 24000; R = np.random.default_rng(7); TAKES = int(os.environ.get('TAKES', 4))
NORA, OBADA, YOUNIS = 'bf_emma', 'am_fenrir', 'am_onyx'
LINES = {   # key: voice, Arabic, English. The subtitles in loc.gd say the same words.
    'svstart': (NORA, 'إنهم خلف الجدران! ابقوا معًا.', "They're behind the walls! Stay together."),
    'svwave1': (NORA, 'موجة قادمة! استعدوا!', "Another wave! Get ready!"),
    'svwave2': (NORA, 'أسمعهم! إنهم كثيرون!', "I can hear them! There are so many!"),
    'svwave3': (NORA, 'إنهم قادمون! لا تتوقفوا عن إطلاق النار!', "They're coming! Don't stop shooting!"),
    'svclear1': (NORA, 'عاد الهدوء. اشتروا ما تحتاجون.', "It's gone quiet. Buy what you need."),
    'svclear2': (NORA, 'استريحوا قليلًا. سوف يعودون.', "Catch your breath. They'll be back."),
    'svask': (NORA, 'اجمعوا المال، وافتحوا البوابة.', "Pool your money, and open the gate."),
    'svgate': (NORA, 'البوابة تُفتح! انتبهوا لما وراءها!', "The gate is opening! Watch what's behind it!"),
    'svpower': (NORA, 'المولّد في الطيبة! ابقوا بجانبه!', "The generator is in Taybeh! Stay close to it!"),
    'svpoweron': (NORA, 'عادت الكهرباء! اطلبوا القاطرة من الراديو!', "The power is back! Call the tug on the radio!"),
    'svhulk': (NORA, 'شيء ضخم يقترب! ابتعدوا عنه!', "Something huge is coming! Stay away from it!"),
    'svspit': (NORA, 'أحدهم يقذف الجمر! تحركوا!', "One of them throws embers! Keep moving!"),
    'svammo': (NORA, 'ذخيرتكم تنفد! ابحثوا عن صندوق الذخيرة!', "You're running out of ammo! Find the ammo box!"),
    'svdown1': (NORA, 'سقط أحدكم! أسعفوه بسرعة!', "One of you is down! Help him, quickly!"),
    'svdown2': (NORA, 'إنه ينزف! لا تتركوه!', "He's bleeding! Don't leave him!"),
    'svyou': (NORA, 'اصمد! إنهم قادمون إليك!', "Hold on! They're coming to you!"),
    'svdead': (NORA, 'لا! لقد فقدناه.', "No! We lost him."),
    'svradio': (NORA, 'وصلني النداء! القاطرة في الطريق. اصمدوا!', "I hear you! The tug is on its way. Hold on!"),
    'svboat': (NORA, 'القاطرة عند الرصيف! اركضوا!', "The tug is at the quay! Run!"),
    'svdefend': (NORA, 'احموا المولّد حتى تمتلئ البطاريات!', "Protect the generator until the batteries are full!"),
    'svgenhit': (NORA, 'إنهم يهاجمون المولّد! احموه!', "They're attacking the generator! Protect it!"),
    'svgenlow': (NORA, 'المولّد يكاد يتوقف! أصلحوه بسرعة!', "The generator is failing! Repair it, quickly!"),
    'svhalf': (NORA, 'وصلنا إلى نصف الشحن! لا تتوقفوا!', "We're half way there! Don't stop now!"),
    'svlast': (NORA, 'هذا آخر هجوم! اثبتوا!', "This is the last attack! Stand your ground!"),
    'svdone': (NORA, 'اكتمل الشحن! لقد نجونا!', "The batteries are full! We made it!"),
    'svgendead': (NORA, 'لا! لقد توقف المولّد!', "No! The generator is dead!"),
    'svmstart': (NORA, 'الدواء في الجمعية. ابحثوا أولًا عن الوقود!', "The medicine is in Jamiya. First, find some fuel!"),
    'svmfuel': (NORA, 'أحضروا الوقود إلى المولّد!', "Good! Bring the fuel to the generator!"),
    'svmpower': (NORA, 'صار المولّد جاهزًا! ابقوا بجانبه!', "The generator is ready! Start it, and stay close to it!"),
    'svmhall': (NORA, 'وصلت الكهرباء! افتحوا الخزنة في الجمعية!', "The safe has power! Open it, in Jamiya!"),
    'svmcase': (NORA, 'معكم الدواء! عودوا إلى الخربة بسرعة!', "You have the medicine! Get back to Khirbeh, quickly!"),
    'svmdrop': (NORA, 'سقطت الحقيبة! التقطوها!', "The case is on the ground! Pick it up!"),
    'svmhurry': (NORA, 'القاطرة ستغادر! أسرعوا!', "The tug won't wait much longer! Hurry!"),
    'svmwin': (NORA, 'أحسنتم! الدواء في أمان!', "Well done! The medicine is safe!"),
    'svmedic1_faris': (OBADA, 'علاج! ضمادة!', "Medic! Bandage!"),
    'svmedic2_faris': (OBADA, 'أنا مصاب! أحتاج ضمادة!', "I'm hit! I need a bandage!"),
    'svmedic1_ziad': (YOUNIS, 'علاج! ضمادة!', "Medic! Bandage!"),
    'svmedic2_ziad': (YOUNIS, 'أنا مصاب! أحتاج ضمادة!', "I'm hit! I need a bandage!"),
    'svhold_faris': (OBADA, 'اثبت، سأوقف النزيف.', "Hold still. I'll stop the bleeding."),
    'svhold_ziad': (YOUNIS, 'اثبت، سأوقف النزيف.', "Hold still. I'll stop the bleeding."),
}
PROMPT = {NORA: "Listen to me! They are all around you, and I can't see where they come from. Please, stay close to each other, and keep moving!",
          OBADA: "Get over here! I'm hurt, and I can't hold them back for long. Bring me a bandage, quickly, before they reach us!",
          YOUNIS: "Over here! I'm hurt, and there are too many of them. Bring me a bandage, quickly, before they reach us!"}

o = ort.SessionOptions(); o.intra_op_num_threads = 4
S = {n: ort.InferenceSession(f'{CB}/onnx/{n}.onnx', o) for n in ('speech_encoder', 'embed_tokens', 'language_model', 'conditional_decoder')}
tok = Tok.from_file(f'{CB}/tokenizer.json')
from faster_whisper import WhisperModel
ear = WhisperModel('small', compute_type='int8', cpu_threads=4)


def reference(v):
    """A few seconds of the character, spoken by Kokoro, that the other model takes the voice from."""
    p = f'{KO}/ref_{v}.npy'
    if not os.path.exists(p):
        from kokoro_onnx.tokenizer import Tokenizer
        ids = [json.load(open(f'{KO}/tokenizer.json'))['model']['vocab'].get(c) for c in Tokenizer().phonemize(PROMPT[v], 'en-gb' if v[0] == 'b' else 'en-us')]; ids = [i for i in ids if i is not None]
        net = ort.InferenceSession(f'{KO}/model.onnx'); st = np.fromfile(f'{KO}/{v}.bin', 'f4').reshape(-1, 1, 256)[len(ids)]
        np.save(p, net.run(None, dict(zip([i.name for i in net.get_inputs()], ([[0, *ids, 0]], st, np.array([1.08], 'f4')))))[0].ravel())
    return np.load(p).astype('f4')


CACHE = {}
def speak(text, lang, v, heat, temp):
    if v not in CACHE: CACHE[v] = S['speech_encoder'].run(None, {'audio_values': reference(v)[None]})
    cond, prompt, xv, feat = CACHE[v]
    ids = np.array([tok.encode(f"[{lang}]{unicodedata.normalize('NFKD', text.lower())}").ids], 'i8'); pos = np.where(ids >= 6561, 0, np.arange(ids.shape[1])[None] - 1).astype('i8')
    past = {f'past_key_values.{l}.{k}': np.zeros((1, 16, 0, 64), 'f4') for l in range(30) for k in ('key', 'value')}
    said = [6561]; mask = None
    for i in range(220):
        e = S['embed_tokens'].run(None, {'input_ids': ids, 'position_ids': pos, 'exaggeration': np.array([heat], 'f4')})[0]
        if i == 0: e = np.concatenate((cond, e), 1); mask = np.ones(e.shape[:2], 'i8')
        lg, *new = S['language_model'].run(None, {'inputs_embeds': e, 'attention_mask': mask, **past}); lg = lg[0, -1].astype('f8')
        u = np.unique(said); lg[u] = np.where(lg[u] < 0, lg[u] * 1.5, lg[u] / 1.5)
        p = np.exp((lg - lg.max()) / temp); p[p < .05] = 0; n = int(R.choice(len(p), p=p / p.sum())); said.append(n)
        if n == 6562: break
        ids = np.array([[n]]); pos = np.array([[i + 1]]); mask = np.concatenate((mask, np.ones((1, 1), 'i8')), 1); past = dict(zip(past, new))
    t = np.array([[x for x in said if x < 6561]], 'i8')
    y = S['conditional_decoder'].run(None, {'speech_tokens': np.concatenate((prompt, t), 1), 'speaker_embeddings': xv, 'speaker_features': feat})[0].ravel()
    k = np.nonzero(np.abs(y) > .015)[0]; return y[max(0, k[0] - 500):k[-1] + 1800] if len(k) else y


def plain(s):
    s = re.sub('[\u064b-\u0652\u0640]', '', s.lower()); s = re.sub('[أإآ]', 'ا', s).replace('ى', 'ي').replace('ة', 'ه'); return re.sub(r'[^\w ]', '', s).strip()


def heard(y, lang):
    t = ' '.join(s.text for s in ear.transcribe(librosa.resample(y, orig_sr=SR, target_sr=16000), language=lang, beam_size=5)[0]); return t.strip()


def radio(x):
    n = len(x) + int(.25 * SR); f = np.fft.rfftfreq(n, 1 / SR); X = np.fft.rfft(x, n) / (1 + (380 / np.maximum(f, 1)) ** 6) / (1 + (f / 3300) ** 8); y = np.fft.irfft(X, n); y = np.tanh(y / np.abs(y).max() * 2.6)
    y = y * .85 + R.standard_normal(n) * .018; k = int(.03 * SR); y[:k] += R.standard_normal(k) * .2 * np.linspace(1, 0, k); y[-k:] += R.standard_normal(k) * .2 * np.linspace(1, 0, k); return y


def open_air(x):
    n = len(x) + int(.7 * SR); y = np.zeros(n); y[:len(x)] = np.tanh(x / np.abs(x).max() * 1.8)
    for d, g in ((.093, .16), (.171, .10), (.29, .05)): k = int(d * SR); y[k:] += g * y[:-k]
    return y


if __name__ == '__main__':
    for key, (voice, ar, en) in LINES.items():
        if ONLY and key not in ONLY: continue
        for lang, text in (('ar', ar), ('en', en)):
            best = None
            for i in range(TAKES):
                y = speak(text, lang, voice, .85 if voice == NORA else .95, .7 if i else .5); h = heard(y, lang); sec = len(y) / SR
                miss = 1 - difflib.SequenceMatcher(None, plain(h), plain(text)).ratio() + max(0, sec - .11 * len(text) - 1.0) * .3 + (.5 if sec < .035 * len(text) else 0)
                if best is None or miss < best[0]: best = (miss, h, y)
                if miss < .03: break
            y = (radio if voice == NORA else open_air)(best[2].astype('f8')); y = y / np.abs(y).max() * .92; name = f"voice_{'ar_' if lang == 'ar' else ''}{key}"
            subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 's16le', '-ar', str(SR), '-ac', '1', '-i', '-', '-c:a', 'libvorbis', '-ar', '44100', '-q:a', '4', f'{OUT}/{name}.ogg'], input=(y * 32767).astype('<i2').tobytes(), check=True)
            print(f'{name:28} miss={best[0]:.2f} {len(best[2]) / SR:.1f}s heard: {best[1]}', flush=True)
