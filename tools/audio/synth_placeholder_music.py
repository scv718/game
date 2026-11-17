# -*- coding: utf-8 -*-
"""임시 배경음악 합성(2026-11-16, Claude). 노트: D:/game-notes/11 사운드 목록.md

톤 C(혼합): 음악은 소편성 중세 어쿠스틱 — 류트(카플러스-스트롱 뜯는 현), 피리, 프레임 드럼, 낮은 현.
정식 음악이 오기 전까지 '상태 전환·해질녘 연출이 귀에 어떻게 이어지는지' 확인하는 용도.

사용: python tools/audio/synth_placeholder_music.py  → assets/audio/music/<id>_01.ogg (ffmpeg 필요)
"""
import os
import subprocess
import wave
import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "audio", "music")
NOTE = {"C": 0, "C#": 1, "Db": 1, "D": 2, "Eb": 3, "E": 4, "F": 5, "F#": 6, "G": 7, "G#": 8, "Ab": 8, "A": 9, "Bb": 10, "B": 11}


def midi(name, octave):
    return 12 * (octave + 1) + NOTE[name]


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


_ks_cache = {}


def pluck(m, sec, bright=0.5, seed=0):
    """카플러스-스트롱 뜯는 현(류트)."""
    key = (m, round(sec, 3), bright, seed % 3)
    if key in _ks_cache:
        return _ks_cache[key]
    f = hz(m)
    n = int(SR * sec)
    p = max(2, int(SR / f))
    rng = np.random.default_rng(seed % 3 + m)
    buf = rng.uniform(-1, 1, p)
    # 밝기: 처음 잡음을 살짝 부드럽게
    for _ in range(int((1 - bright) * 3)):
        buf = 0.5 * (buf + np.roll(buf, 1))
    out = np.empty(n)
    decay = 0.996 if f < 200 else 0.994
    for i in range(n):
        j = i % p
        v = buf[j]
        out[i] = v
        buf[j] = decay * 0.5 * (v + buf[(j + 1) % p])
    # 몸통 울림(낮은 공명) 조금
    body = np.sin(2 * np.pi * f * np.arange(n) / SR) * np.exp(-np.arange(n) / SR * 3) * 0.15
    x = out + body
    _ks_cache[key] = x
    return x


def flute(m, sec, vib=5.0):
    t = np.arange(int(SR * sec)) / SR
    f = hz(m) * (1 + 0.006 * np.sin(2 * np.pi * vib * t) * np.clip(t / 0.25, 0, 1))
    ph = np.cumsum(f / SR)
    x = np.sin(2 * np.pi * ph) + 0.18 * np.sin(4 * np.pi * ph) + 0.06 * np.sin(6 * np.pi * ph)
    breath = np.random.default_rng(m).uniform(-1, 1, len(t))
    breath = np.convolve(breath, np.ones(30) / 30, mode="same") * 0.08
    a = np.minimum(1, t / 0.06) * np.minimum(1, (sec - t) / 0.08)
    return (x + breath) * np.clip(a, 0, 1)


def bowed(m, sec, bright=6):
    """낮은 현(톱니 + 저역 통과 + 느린 어택)."""
    t = np.arange(int(SR * sec)) / SR
    f = hz(m) * (1 + 0.003 * np.sin(2 * np.pi * 4.5 * t))
    ph = np.cumsum(f / SR)
    x = sum(np.sin(2 * np.pi * k * ph) / k for k in range(1, bright + 1))
    a = np.minimum(1, t / 0.12) * np.minimum(1, (sec - t) / 0.1)
    return x * np.clip(a, 0, 1)


def horn(m, sec):
    t = np.arange(int(SR * sec)) / SR
    ph = np.cumsum(np.full(len(t), hz(m)) / SR)
    x = sum(np.sin(2 * np.pi * k * ph) * (0.8 ** k) for k in range(1, 9))
    a = np.minimum(1, t / 0.08) * np.minimum(1, (sec - t) / 0.15) * (0.85 + 0.15 * np.minimum(1, t / 0.4))
    return x * np.clip(a, 0, 1)


def drum(kind, sec=0.5, seed=0):
    t = np.arange(int(SR * sec)) / SR
    rng = np.random.default_rng(seed)
    if kind == "frame":      # 프레임 드럼(부드러운 둥)
        return np.sin(2 * np.pi * 110 * np.exp(-t * 6) * t) * np.exp(-t * 9) + rng.uniform(-1, 1, len(t)) * np.exp(-t * 40) * 0.15
    if kind == "taiko":      # 큰 북(전투)
        return np.sin(2 * np.pi * 62 * np.exp(-t * 3) * t) * np.exp(-t * 5) * 1.3 + rng.uniform(-1, 1, len(t)) * np.exp(-t * 25) * 0.35
    if kind == "snare":      # 작은 북 굴림
        n = rng.uniform(-1, 1, len(t))
        return n * np.exp(-t * 22) * 0.5 + np.sin(2 * np.pi * 190 * t) * np.exp(-t * 30) * 0.3
    if kind == "tamb":
        n = rng.uniform(-1, 1, len(t))
        n = n - np.convolve(n, np.ones(6) / 6, mode="same")
        return n * np.exp(-t * 30) * 0.5
    raise ValueError(kind)


def add(buf, x, at_sec, gain):
    o = int(at_sec * SR)
    if o >= len(buf):
        return
    n = min(len(x), len(buf) - o)
    buf[o : o + n] += x[:n] * gain


def reverb(x, wet=0.25):
    """간단한 피드백 지연 4개(홀 느낌)."""
    y = np.zeros(len(x) + SR * 2)
    y[: len(x)] = x
    out = y.copy()
    for d_ms, g in [(37, 0.5), (53, 0.45), (79, 0.4), (113, 0.35)]:
        d = int(SR * d_ms / 1000)
        z = np.zeros_like(y)
        z[: len(x)] = x
        for k in range(1, 9):
            o = d * k * 3
            if o >= len(y):
                break
            z[o:] += y[: len(y) - o] * (g ** k)
        out += z * wet / 4
    return out


def lowpass(x, cutoff):
    a = np.exp(-2 * np.pi * cutoff / SR)
    from scipy.signal import lfilter  # noqa
    return lfilter([1 - a], [1, -a], x)


def finish(name, buf, loop_len, peak=0.7):
    """loop_len 이후로 넘친 꼬리(잔향·여운)를 처음에 겹쳐 이음매 없는 반복을 만든다."""
    n = int(loop_len * SR)
    out = buf[:n].copy()
    tail = buf[n:]
    out[: len(tail)] += tail[:n]
    out = out / (np.max(np.abs(out)) or 1) * peak
    os.makedirs(OUT, exist_ok=True)
    wav = os.path.join(OUT, name + "_tmp.wav")
    with wave.open(wav, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(out, -1, 1) * 32767).astype("<i2").tobytes())
    ogg = os.path.join(OUT, name + "_01.ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "5", ogg], check=True)
    os.remove(wav)
    print("wrote", os.path.normpath(ogg), "%.1fs" % loop_len)


# 화음: (근음 이름, 옥타브, 종류)
def chord_tones(root, octave, kind):
    r = midi(root, octave)
    third = 3 if kind == "m" else 4
    return [r, r + third, r + 7, r + 12, r + 12 + third, r + 19]


rng = np.random.default_rng(11)


def melody_line(chords, beats_per_bar, beat_sec, scale_root, scale, octave, density, rng):
    """화음 구성음 중심으로 걷는 선율. (음, 시작초, 길이초) 목록."""
    notes = []
    scale_m = [midi(scale_root, octave) + s for s in scale] + [midi(scale_root, octave + 1) + s for s in scale]
    cur = len(scale) // 2 + 2
    t = 0.0
    for bar, (root, oc, kind) in enumerate(chords):
        tones = set(x % 12 for x in chord_tones(root, oc, kind)[:3])
        b = 0
        while b < beats_per_bar:
            length = rng.choice([1, 1, 2, 2, 3]) if beats_per_bar % 3 == 0 else rng.choice([1, 1, 2, 2, 4])
            length = min(length, beats_per_bar - b)
            if rng.random() < density:
                cur = int(np.clip(cur + rng.choice([-2, -1, -1, 1, 1, 2]), 0, len(scale_m) - 1))
                if b == 0:   # 마디 첫 박은 화음 구성음으로
                    for d in [0, 1, -1, 2, -2]:
                        k = int(np.clip(cur + d, 0, len(scale_m) - 1))
                        if scale_m[k] % 12 in tones:
                            cur = k
                            break
                notes.append((scale_m[cur], t + b * beat_sec, length * beat_sec))
            b += length
        t += beats_per_bar * beat_sec
    return notes


DORIAN = [0, 2, 3, 5, 7, 9, 10]
AEOLIAN = [0, 2, 3, 5, 7, 8, 10]
HARMONIC = [0, 2, 3, 5, 7, 8, 11]

# ---------------- 낮: 6/8 민요풍, D 도리안, 류트 + 피리 + 프레임 드럼 ----------------
def make_day():
    eighth = 60 / 200.0             # 8분음표(점4분 ≈ 67bpm)
    bar = eighth * 6
    prog = [("D", 3, "m"), ("C", 3, ""), ("D", 3, "m"), ("A", 2, "m"), ("F", 3, ""), ("C", 3, ""), ("G", 3, ""), ("D", 3, "m")]
    chords = prog * 4
    total = bar * len(chords)
    buf = np.zeros(int((total + 3) * SR))
    pattern = [0, 2, 1, 3, 2, 1]     # 류트 아르페지오(구성음 번호)
    for i, ch in enumerate(chords):
        tones = chord_tones(*ch)
        for k, idx in enumerate(pattern):
            add(buf, pluck(tones[idx], 1.6, 0.5, i * 6 + k), i * bar + k * eighth, 0.28 if k else 0.36)
        add(buf, pluck(tones[0] - 12, 2.4, 0.3, i), i * bar, 0.3)
        add(buf, drum("frame", 0.6, i), i * bar, 0.35)
        add(buf, drum("frame", 0.6, i + 50), i * bar + 3 * eighth, 0.18)
        if i % 2 == 1:
            add(buf, drum("tamb", 0.2, i), i * bar + 5 * eighth, 0.12)
    # 피리: 1~8마디 쉼(류트만), 9~24 선율, 25~32 한 옥타브 위 변주
    mel = melody_line(chords[8:24], 6, eighth, "D", DORIAN, 4, 0.8, np.random.default_rng(3))
    for m, s, d in mel:
        add(buf, flute(m, d * 0.95), 8 * bar + s, 0.22)
    mel2 = melody_line(chords[24:], 6, eighth, "D", DORIAN, 5, 0.7, np.random.default_rng(9))
    for m, s, d in mel2:
        add(buf, flute(m, d * 0.95), 24 * bar + s, 0.15)
    finish("bgm_day", reverb(buf, 0.3), total)


# ---------------- 조용한 밤: 3/4 느린 류트 + 낮은 지속음, A 에올리안 ----------------
def make_night_calm():
    beat = 60 / 58.0
    bar = beat * 3
    prog = [("A", 2, "m"), ("F", 2, ""), ("G", 2, ""), ("E", 2, "m"), ("A", 2, "m"), ("D", 3, "m"), ("E", 2, ""), ("A", 2, "m")]
    chords = prog * 2
    total = bar * len(chords)
    buf = np.zeros(int((total + 4) * SR))
    for i, ch in enumerate(chords):
        tones = chord_tones(*ch)
        add(buf, bowed(tones[0], bar + 0.3, 3), i * bar, 0.10)
        for k, idx in enumerate([0, 2, 4]):
            add(buf, pluck(tones[idx] + 12, 3.0, 0.2, i * 3 + k), i * bar + k * beat, 0.22)
    mel = melody_line(chords[4:12], 3, beat, "A", AEOLIAN, 4, 0.45, np.random.default_rng(21))
    for m, s, d in mel:
        add(buf, flute(m, d * 0.9, 4.0), 4 * bar + s, 0.12)
    finish("bgm_night_calm", reverb(buf, 0.45), total)


# ---------------- 웨이브 전투: 4/4 빠름, D 화성단음계, 큰 북 + 낮은 현 연타 + 호른 ----------------
def make_night_wave():
    beat = 60 / 132.0
    bar = beat * 4
    prog = [("D", 2, "m"), ("D", 2, "m"), ("Bb", 1, ""), ("C", 2, ""), ("D", 2, "m"), ("G", 2, "m"), ("A", 1, ""), ("A", 1, "")]
    chords = prog * 4
    total = bar * len(chords)
    buf = np.zeros(int((total + 3) * SR))
    for i, ch in enumerate(chords):
        tones = chord_tones(*ch)
        root = tones[0]
        # 낮은 현 8분 연타(첫 박 강세)
        for k in range(8):
            add(buf, bowed(root if k % 4 != 3 else root + 7, beat * 0.45, 8), i * bar + k * beat / 2, 0.20 if k % 2 == 0 else 0.13)
        # 큰 북: 1·(2.5)·3 + 4박 작은 북
        add(buf, drum("taiko", 0.8, i), i * bar, 0.55)
        add(buf, drum("taiko", 0.8, i + 7), i * bar + beat * 1.5, 0.30)
        add(buf, drum("taiko", 0.8, i + 3), i * bar + beat * 2, 0.45)
        add(buf, drum("snare", 0.25, i), i * bar + beat * 3, 0.25)
        add(buf, drum("snare", 0.25, i + 1), i * bar + beat * 3.5, 0.18)
        if i >= 8:   # 9마디부터 류트가 화음을 긁는다
            for k, idx in enumerate([0, 1, 2]):
                add(buf, pluck(tones[idx] + 12, 0.8, 0.8, i * 3 + k), i * bar + beat * 2 + k * 0.018, 0.12)
    # 호른: 17마디부터 두 마디마다 긴 음
    for i in range(16, len(chords), 2):
        tones = chord_tones(*chords[i])
        add(buf, horn(tones[0] + 12, bar * 1.7), i * bar, 0.16)
        add(buf, horn(tones[2] + 12, bar * 1.7), i * bar, 0.10)
    finish("bgm_night_wave", reverb(buf, 0.2), total)


if __name__ == "__main__":
    make_day()
    make_night_calm()
    make_night_wave()
