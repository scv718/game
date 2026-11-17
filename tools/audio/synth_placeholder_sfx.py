# -*- coding: utf-8 -*-
"""P1-A 임시 효과음·환경음 합성(2026-11-16, Claude). 노트: D:/game-notes/11 사운드 목록.md

칩튠 쪽 효과음(사각파·삼각파·노이즈, 8비트 양자화)과 반복 환경음을 numpy로 만든다.
음질보다 '정확한 순간에 울리는지' 확인용 임시음이다. 정식 음원이 오면 같은 이름으로 덮어쓴다.

사용: python tools/audio/synth_placeholder_sfx.py   → assets/audio/{ui,sfx,ambient}/<id>_NN.wav
"""
import os
import wave
import numpy as np

SR = 44100
ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "audio")
rng = np.random.default_rng(20261116)


def t_of(sec):
    return np.arange(int(SR * sec)) / SR


def env(n, attack=0.004, release=None, curve=4.0):
    """빠른 어택 + 지수 감쇠."""
    e = np.ones(n)
    a = max(1, int(SR * attack))
    e[:a] = np.linspace(0, 1, a)
    k = np.linspace(0, 1, n - a)
    e[a:] = np.exp(-curve * k) if release is None else np.clip(1 - k / release, 0, 1)
    return e


def square(freq, t, duty=0.5):
    ph = np.cumsum(np.broadcast_to(freq, t.shape) / SR)
    return np.where((ph % 1.0) < duty, 1.0, -1.0)


def tri(freq, t):
    ph = np.cumsum(np.broadcast_to(freq, t.shape) / SR)
    return 4 * np.abs((ph % 1.0) - 0.5) - 1


def sine(freq, t):
    ph = np.cumsum(np.broadcast_to(freq, t.shape) / SR)
    return np.sin(2 * np.pi * ph)


def noise(n):
    return rng.uniform(-1, 1, n)


def lowpass(x, cutoff):
    a = np.exp(-2 * np.pi * cutoff / SR)
    y = np.empty_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc = (1 - a) * v + a * acc
        y[i] = acc
    return y


def crush(x, bits=6, hold=2):
    """칩튠 느낌: 비트 깎기 + 샘플 유지."""
    q = 2 ** (bits - 1)
    y = np.round(x * q) / q
    if hold > 1:
        y = np.repeat(y[::hold], hold)[: len(x)]
    return y


def norm(x, peak=0.85):
    m = np.max(np.abs(x)) or 1.0
    return x / m * peak


def save(group, name, x, peak=0.85):
    os.makedirs(os.path.join(ROOT, group), exist_ok=True)
    x = norm(x, peak)
    data = (np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
    path = os.path.join(ROOT, group, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data)
    print("wrote", os.path.normpath(path), "%.2fs" % (len(x) / SR))


def bell(f0, sec, partials=((1, 1), (2.0, 0.6), (2.76, 0.45), (5.4, 0.25), (8.9, 0.12)), decay=1.6):
    t = t_of(sec)
    x = np.zeros_like(t)
    for ratio, amp in partials:
        x += amp * np.sin(2 * np.pi * f0 * ratio * t) * np.exp(-t * decay * (0.6 + ratio * 0.25))
    return x * env(len(t), 0.002, None, 0.0)


# ---------------- UI ----------------
for i, f in enumerate([1250, 1450]):
    t = t_of(0.05)
    save("ui", "ui_click_%02d" % (i + 1), crush(square(f, t, 0.25) * env(len(t), 0.001, None, 9)))

t = t_of(0.22)
f = np.where(t < 0.1, 330, 220)
save("ui", "ui_error_01", crush(square(f, t, 0.5) * env(len(t), 0.002, None, 2.5)), 0.7)

t = t_of(0.16)
f = np.where(t < 0.07, 660, 990)
save("ui", "ui_command_01", crush(square(f, t, 0.125) * env(len(t), 0.002, None, 3)), 0.7)

# ---------------- 생산 ----------------
for i, (f0, nb) in enumerate([(170, 900), (150, 1100), (190, 800)]):
    t = t_of(0.18)
    knock = sine(f0 * np.exp(-t * 12), t) * env(len(t), 0.001, None, 14)
    crack = lowpass(noise(len(t)), nb) * env(len(t), 0.0005, None, 30) * 1.4
    save("sfx", "work_chop_%02d" % (i + 1), crush(knock + crack, 7, 2))

for i, f0 in enumerate([1900, 2250, 2050]):
    t = t_of(0.28)
    ping = (square(f0, t, 0.5) * 0.35 + sine(f0 * 1.51, t) * 0.5) * env(len(t), 0.0005, None, 11)
    clack = noise(len(t)) * env(len(t), 0.0003, None, 60)
    save("sfx", "work_mine_%02d" % (i + 1), crush(ping + clack, 6, 2), 0.7)

# ---------------- 전투(아군) ----------------
for i, cut in enumerate([2500, 3200, 2000]):
    t = t_of(0.16)
    sweep = lowpass(noise(len(t)), cut) * np.sin(np.pi * np.clip(t / 0.14, 0, 1)) ** 2
    tick = square(1600 + 200 * i, t, 0.25) * env(len(t), 0.001, None, 40) * 0.25
    save("sfx", "merc_sword_swing_%02d" % (i + 1), crush(sweep * 1.6 + tick, 6, 2), 0.75)

for i, f0 in enumerate([620, 560, 680]):
    t = t_of(0.2)
    twang = tri(f0 * np.exp(-t * 4), t) * env(len(t), 0.001, None, 10)
    air = lowpass(noise(len(t)), 4000) * env(len(t), 0.001, None, 25) * 0.4
    save("sfx", "merc_bow_shot_%02d" % (i + 1), crush(twang + air, 6, 2), 0.7)

for i, base in enumerate([440, 523]):
    t = t_of(0.32)
    steps = base * np.array([1, 1.26, 1.5, 2.0])
    f = steps[np.minimum((t / 0.06).astype(int), 3)] * (1 + 0.02 * np.sin(2 * np.pi * 22 * t))
    save("sfx", "merc_magic_cast_%02d" % (i + 1), crush(square(f, t, 0.25) * env(len(t), 0.003, None, 3.5), 6, 2), 0.65)

# ---------------- 전투(적) ----------------
for i, cut in enumerate([600, 800, 500]):
    t = t_of(0.12)
    thud = lowpass(noise(len(t)), cut) * 2.5 + sine(110 - 20 * i, t) * 0.6
    save("sfx", "hit_flesh_%02d" % (i + 1), crush(thud * env(len(t), 0.0005, None, 18), 6, 2), 0.8)

for i, f0 in enumerate([520, 440, 600]):
    t = t_of(0.34)
    glide = square(f0 * np.exp(-t * 5), t, 0.5) * env(len(t), 0.002, None, 5) * 0.6
    burst = lowpass(noise(len(t)), 1500) * env(len(t), 0.001, None, 14)
    save("sfx", "enemy_death_small_%02d" % (i + 1), crush(glide + burst, 5, 3), 0.75)

# ---------------- 핵심 이벤트 ----------------
# 용병 사망: 일반 타격과 확실히 다르게 — 낮은 종 울림 + 긴 꼬리 + 아래로 내려가는 사각파 두 음
for i, f0 in enumerate([98.0, 87.3]):
    t = t_of(2.8)
    toll = bell(f0, 2.8, decay=1.1)
    f = np.where(t < 0.35, f0 * 4, f0 * 3)
    dirge = square(f, t, 0.5) * env(len(t), 0.01, None, 3.0) * 0.18
    save("sfx", "merc_death_%02d" % (i + 1), toll + dirge, 0.9)

# 웨이브 나팔: 비브라토 있는 톱니 계열 두 음(낮게-높게-길게)
t = t_of(2.6)
f = np.where(t < 0.55, 233, np.where(t < 0.75, 0, 311))
vib = 1 + 0.012 * np.sin(2 * np.pi * 5.5 * t) * (t > 0.9)
saw = np.zeros_like(t)
for k in range(1, 9):
    saw += np.sin(2 * np.pi * np.cumsum(f * vib * k / SR)) / k
amp = np.where(t < 0.55, np.minimum(t / 0.06, 1), np.where(t < 0.75, 0, np.minimum((t - 0.75) / 0.08, 1) * np.exp(-(t - 0.75) * 0.6)))
save("sfx", "event_wave_horn_01", lowpass(saw * amp, 2600), 0.85)

# 해질녘 종: 중간 높이 종 두 번
t = t_of(3.6)
x = bell(330, 3.6, decay=1.3)
x2 = np.zeros_like(x)
off = int(SR * 1.1)
x2[off:] = bell(330, 3.6 - 1.1, decay=1.3)[: len(x) - off] * 0.8
save("sfx", "event_night_bell_01", x + x2, 0.8)

# 포탈 울림(해질녘 연출용, P2이지만 순서에 필요): 낮은 굉음이 3초간 커졌다 사라짐
t = t_of(3.2)
rumble = lowpass(noise(len(t)), 140) * 4 + sine(41, t) * 0.7 + sine(61.5, t) * 0.4
shape = np.sin(np.pi * np.clip(t / 3.2, 0, 1)) ** 1.5
crackle = (noise(len(t)) > 0.995) * noise(len(t)) * 0.8
save("sfx", "event_portal_surge_01", rumble * shape + crackle * shape, 0.85)

# 건설: 망치 두 번 + 나무 소리
t = t_of(0.42)
x = np.zeros_like(t)
for k, at in enumerate([0.0, 0.2]):
    o = int(SR * at)
    tt = t[: len(t) - o]
    hit = sine(200 - 30 * k, tt) * env(len(tt), 0.001, None, 22) + lowpass(noise(len(tt)), 1200) * env(len(tt), 0.0005, None, 40) * 1.5
    x[o:] += hit
save("sfx", "build_place_01", crush(x, 6, 2), 0.8)
t = t_of(0.42)
x = np.zeros_like(t)
for k, at in enumerate([0.0, 0.16]):
    o = int(SR * at)
    tt = t[: len(t) - o]
    x[o:] += sine(180 + 25 * k, tt) * env(len(tt), 0.001, None, 22) + lowpass(noise(len(tt)), 1000) * env(len(tt), 0.0005, None, 40) * 1.5
save("sfx", "build_place_02", crush(x, 6, 2), 0.8)


# ---------------- 환경음(반복) ----------------
def loopable(x, fade_sec=1.0):
    """끝 fade_sec를 처음과 겹쳐 이음매 없이 반복되게 한다."""
    n = int(SR * fade_sec)
    head, body, tail = x[:n], x[n:-n] if n else x, x[-n:]
    w = np.linspace(0, 1, n)
    return np.concatenate([tail * (1 - w) + head * w, body])


# 낮 마을: 약한 바람 + 드문드문 새소리 (20초 반복)
T = 20.0
t = t_of(T + 1.0)
wind = lowpass(lowpass(noise(len(t)), 500), 500) * (0.6 + 0.4 * np.sin(2 * np.pi * t / 7.0) ** 2) * 6
birds = np.zeros_like(t)
for _ in range(16):
    at = rng.uniform(0.3, T - 0.5)
    o = int(SR * at)
    f0 = rng.uniform(2600, 4200)
    for c in range(int(rng.integers(1, 4))):
        dur = rng.uniform(0.06, 0.12)
        tt = t_of(dur)
        chirp = sine(f0 * (1 + 0.35 * np.sin(np.pi * tt / dur)), tt) * np.sin(np.pi * tt / dur) ** 2
        s = o + int(SR * c * 0.14)
        birds[s : s + len(tt)] += chirp * rng.uniform(0.15, 0.35)
save("ambient", "amb_day_village_01", loopable(wind * 0.5 + birds), 0.5)

# 포탈: 낮은 웅웅(맥놀이) + 가끔 지직 (8초 반복, 주파수를 1/8Hz 배수로 맞춰 이음매 없음)
T = 8.0
t = t_of(T)
hum = sine(55.0, t) * 0.6 + sine(55.125, t) * 0.5 + sine(82.5, t) * 0.3 + sine(110.25, t) * 0.15
hum *= 0.75 + 0.25 * np.sin(2 * np.pi * t / 4.0)
tl = t_of(T + 0.5)
rumble = lowpass(noise(len(tl)), 220) * 2.0
cr = np.zeros_like(tl)
for _ in range(10):
    o = int(rng.uniform(0.6, T - 0.3) * SR)
    n = int(rng.uniform(0.02, 0.08) * SR)
    cr[o : o + n] += crush(noise(n), 4, 4) * np.linspace(1, 0, n) * 0.35
# 웅웅 성분은 주기가 8초에 딱 맞아 그대로 반복되고, 노이즈 성분만 끝을 처음에 겹쳐 잇는다
save("ambient", "amb_portal_01", hum + loopable(rumble + cr, 0.5), 0.6)
