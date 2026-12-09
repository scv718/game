# -*- coding: utf-8 -*-
"""2026-12-10 새 순간 임시 효과음(칩튠 합성, Claude). 노트: D:/game-notes/11 사운드 목록.md §11

속성 스킬(번개·얼음·물·대지·바람), 레전더리 고유 스킬, 바리스타, 부대 병사 사망, 횃불 꺼짐,
새 몬스터(종지기·망령·응시자), 원정 출발/귀환. synth_placeholder_sfx.py는 다시 돌리면 ElevenLabs로 바꾼
파일을 덮어쓰므로 새 ID는 이 파일에서만 만든다. 같은 이름으로 정식 음원이 오면 그 파일로 덮어쓴다.

사용: python tools/audio/synth_skill_sfx.py   → assets/audio/sfx/<id>_01.wav
"""
import os
import wave
import numpy as np

SR = 44100
ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "audio", "sfx")
rng = np.random.default_rng(20261210)


def t_of(sec):
    return np.arange(int(SR * sec)) / SR


def env(n, attack=0.004, curve=4.0):
    e = np.ones(n)
    a = max(1, int(SR * attack))
    e[:a] = np.linspace(0, 1, a)
    e[a:] = np.exp(-curve * np.linspace(0, 1, n - a))
    return e


def osc(kind, freq, t, duty=0.5):
    ph = np.cumsum(np.broadcast_to(freq, t.shape) / SR)
    if kind == "square":
        return np.where((ph % 1.0) < duty, 1.0, -1.0)
    if kind == "tri":
        return 4 * np.abs((ph % 1.0) - 0.5) - 1
    return np.sin(2 * np.pi * ph)


def noise(n):
    return rng.uniform(-1, 1, n)


def lowpass(x, cutoff):
    """한 극 저역 통과. cutoff는 숫자 또는 샘플마다 배열(쓸고 지나가는 바람용)."""
    c = np.broadcast_to(np.asarray(cutoff, dtype=float), x.shape)
    a = np.exp(-2 * np.pi * c / SR)
    y = np.empty_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc = (1 - a[i]) * x[i] + a[i] * acc
        y[i] = acc
    return y


def crush(x, bits=6, hold=2):
    q = 2 ** (bits - 1)
    y = np.round(x * q) / q
    return np.repeat(y[::hold], hold)[: len(x)] if hold > 1 else y


def bell(f0, sec, decay=1.4, partials=((1, 1), (2.0, 0.6), (2.76, 0.45), (5.4, 0.25), (8.9, 0.12))):
    t = t_of(sec)
    x = np.zeros_like(t)
    for ratio, amp in partials:
        x += amp * np.sin(2 * np.pi * f0 * ratio * t) * np.exp(-t * decay * (0.6 + ratio * 0.25))
    return x * env(len(t), 0.002, 0.0)


def at(total, sec, part):
    """part를 sec초 뒤에 놓은 길이 total 배열."""
    out = np.zeros(total)
    o = int(SR * sec)
    n = min(len(part), total - o)
    out[o : o + n] = part[:n]
    return out


def save(name, x, peak=0.85, group="sfx"):
    folder = os.path.join(ROOT, "..", group)
    os.makedirs(folder, exist_ok=True)
    x = x / (np.max(np.abs(x)) or 1.0) * peak
    path = os.path.join(folder, name + "_01.wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())
    print("wrote", os.path.normpath(path), "%.2fs" % (len(x) / SR))


# ---------------- 속성 스킬 ----------------
t = t_of(0.45)
zap = osc("square", 1800 * np.exp(-t * 6), t, 0.25) * env(len(t), 0.001, 7)
crackle = noise(len(t)) * (rng.random(len(t)) > 0.7) * env(len(t), 0.001, 5)
save("skill_lightning", crush(zap * 0.6 + crackle, 5, 2), 0.8)

t = t_of(0.55)
x = lowpass(noise(len(t)), 6000) * env(len(t), 0.002, 9) * 0.5
for k, (f, o) in enumerate([(2637, 0.0), (3136, 0.06), (3951, 0.12), (3520, 0.2)]):
    tt = t_of(0.35)
    x += at(len(t), o, osc("sine", f, tt) * env(len(tt), 0.001, 7) * 0.5)
save("skill_ice", crush(x, 7, 2), 0.75)

t = t_of(0.55)
splash = lowpass(noise(len(t)), 1800) * env(len(t), 0.003, 6) * 2.2
x = splash.copy()
for o in [0.05, 0.14, 0.22, 0.3]:
    tt = t_of(0.08)
    x += at(len(t), o, osc("sine", rng.uniform(300, 500) * (1 + tt * 12), tt) * np.sin(np.pi * tt / 0.08) * 0.5)
save("skill_water", crush(x, 6, 2), 0.8)

t = t_of(0.7)
thump = osc("sine", 90 * np.exp(-t * 3), t) * env(len(t), 0.002, 6)
rumble = lowpass(noise(len(t)), 220) * env(len(t), 0.005, 3.5) * 5
save("skill_earth", crush(thump + rumble, 6, 3), 0.85)

t = t_of(0.65)
swell = np.sin(np.pi * np.clip(t / 0.65, 0, 1)) ** 1.5
whoosh = lowpass(noise(len(t)), 600 + 3400 * np.sin(np.pi * t / 0.65)) * swell * 3
save("skill_wind", crush(whoosh, 6, 2), 0.75)

# ---------------- 레전더리 고유 ----------------
# 셀레나 감옥·압축: 빨려 드는 듯 솟았다가 아래로 꺾이는 보라 음
t = t_of(0.75)
f = np.where(t < 0.35, 220 * (1 + t * 3), 430 * np.exp(-(t - 0.35) * 4)) * (1 + 0.03 * np.sin(2 * np.pi * 14 * t))
x = osc("square", f, t, 0.3) * np.minimum(t / 0.3, 1) * env(len(t), 0.001, 2.5) * 0.6 + osc("sine", f / 2, t) * 0.4
save("skill_void", crush(x, 6, 2), 0.75)

# 차원 붕괴: 깊은 폭음 + 부서지는 노이즈 + 내려가는 쓸림
t = t_of(1.4)
boom = osc("sine", 55 * np.exp(-t * 1.2), t) * env(len(t), 0.003, 3)
shard = crush(lowpass(noise(len(t)), 900), 4, 4) * env(len(t), 0.002, 4) * 1.5
sweep = osc("square", 600 * np.exp(-t * 3), t, 0.5) * env(len(t), 0.002, 5) * 0.25
save("skill_void_collapse", boom + shard + sweep, 0.9)

# 발테르 분쇄·반격: 둔탁한 땅 울림 + 쇳소리
t = t_of(0.7)
thud = osc("sine", 70 * np.exp(-t * 4), t) * env(len(t), 0.001, 5) + lowpass(noise(len(t)), 300) * env(len(t), 0.001, 8) * 3
clang = sum(osc("sine", 523 * r, t) * a for r, a in [(1, 0.5), (2.41, 0.35), (3.9, 0.2)]) * env(len(t), 0.001, 7)
save("skill_knight_smash", crush(thud + clang * 0.6, 6, 2), 0.85)

# 발테르 불멸: 낮은 화음이 부풀어 오르고 반짝임
t = t_of(1.3)
chord = sum(osc("tri", f, t) for f in (110, 138.6, 165)) / 3 * np.minimum(t / 0.25, 1) * np.exp(-np.maximum(t - 0.25, 0) * 2)
shimmer = osc("square", 1320 * (1 + 0.01 * np.sin(2 * np.pi * 9 * t)), t, 0.125) * np.minimum(t / 0.4, 1) * np.exp(-t * 2.5) * 0.2
save("skill_knight_undying", crush(chord + shimmer + bell(220, 1.3, 1.6) * 0.4, 7, 2), 0.8)

# 카르딘 흑철참·참수: 빠른 칼바람
t = t_of(0.35)
slice_ = lowpass(noise(len(t)), 5000) * np.sin(np.pi * np.clip(t / 0.18, 0, 1)) ** 2 * 2
ring = osc("square", 2200 * np.exp(-t * 3), t, 0.125) * env(len(t), 0.001, 10) * 0.3
save("skill_blade_wave", crush(slice_ + ring, 6, 2), 0.75)

# 카르딘 처형: 날카로운 베기 + 묵직한 마무리
t = t_of(0.45)
cut = lowpass(noise(len(t)), 7000) * env(len(t), 0.0005, 25) * 1.5
drop = at(len(t), 0.08, osc("sine", 80 * np.exp(-t_of(0.37) * 5), t_of(0.37)) * env(int(SR * 0.37), 0.001, 6))
save("skill_execute", crush(cut + drop, 6, 2), 0.85)

# 란 사형선고·심판: 오르는 금빛 아르페지오 + 종 한 번
t = t_of(0.6)
steps = 659 * np.array([1, 1.26, 1.5, 2.0])
f = steps[np.minimum((t / 0.07).astype(int), 3)]
x = osc("tri", f, t) * env(len(t), 0.002, 3) * 0.6 + at(len(t), 0.28, bell(1318, 0.32, 5)) * 0.5
save("skill_arcane_mark", crush(x, 7, 2), 0.75)

# 예전 궁수 등급 스킬(관통·다중·화살비): 시위 여러 번
t = t_of(0.5)
x = np.zeros_like(t)
for k, o in enumerate([0.0, 0.07, 0.13, 0.2, 0.26]):
    tt = t_of(0.15)
    x += at(len(t), o, osc("tri", (600 + 40 * k) * np.exp(-tt * 5), tt) * env(len(tt), 0.001, 10))
save("skill_arrow_volley", crush(x + lowpass(noise(len(t)), 4000) * env(len(t), 0.001, 6) * 0.3, 6, 2), 0.75)

# ---------------- 방어 시설·부대 ----------------
t = t_of(0.5)
thunk = osc("sine", 140 * np.exp(-t * 8), t) * env(len(t), 0.001, 10) + lowpass(noise(len(t)), 700) * env(len(t), 0.001, 20) * 2
twang = osc("tri", 180 * np.exp(-t * 2), t) * env(len(t), 0.002, 5) * 0.6
save("ballista_shot", crush(thunk + twang, 6, 2), 0.85)

# 부대·성벽 병사 사망: 용병 사망(종)보다 가볍게 — 내려가는 두 음 + 털썩
t = t_of(0.55)
f = np.where(t < 0.12, 392, 294)
x = osc("square", f, t, 0.5) * env(len(t), 0.003, 4) * 0.4 + at(len(t), 0.1, lowpass(noise(int(SR * 0.2)), 400) * env(int(SR * 0.2), 0.001, 12) * 2)
save("soldier_death", crush(x, 6, 2), 0.75)

t = t_of(0.6)
hiss = lowpass(noise(len(t)), 3000 * np.exp(-t * 4) + 200) * env(len(t), 0.002, 4) * 1.6
save("torch_snuff", crush(hiss + at(len(t), 0.18, osc("sine", 120, t_of(0.15)) * env(int(SR * 0.15), 0.001, 10) * 0.6), 6, 2), 0.7)

# ---------------- 새 몬스터 ----------------
# 장례 종지기 등장: 낮고 어긋난 종 두 번
x = bell(73.4, 2.4, 1.0, ((1, 1), (2.13, 0.6), (2.9, 0.5), (4.7, 0.3), (6.3, 0.15)))
save("enemy_dread_bell", x + at(len(x), 0.9, bell(69.3, 1.5, 1.2) * 0.7), 0.9)

# 떠도는 망령 등장: 오르내리는 울음
t = t_of(1.2)
f = 380 + 160 * np.sin(np.pi * t / 1.2) + 12 * np.sin(2 * np.pi * 6 * t)
x = osc("sine", f, t) * np.sin(np.pi * t / 1.2) ** 1.2 + lowpass(noise(len(t)), 900) * np.sin(np.pi * t / 1.2) * 0.6
save("enemy_wraith_wail", crush(x, 7, 2), 0.7)

# 응시자 노려봄(공격): 떨리는 낮은 웅웅
t = t_of(0.5)
x = osc("square", 160, t, 0.25) * (0.6 + 0.4 * np.sin(2 * np.pi * 18 * t)) * np.sin(np.pi * t / 0.5)
save("enemy_gaze", crush(lowpass(x, 1400), 6, 2), 0.7)

# 큰 적(정예·보스) 사망: 작은 사망음을 낮고 길게 + 무너지는 노이즈(뱅크에 있던 ID, 음원 없어 작은 것으로 대신 울렸음)
t = t_of(0.9)
glide = osc("square", 260 * np.exp(-t * 2.5), t, 0.5) * env(len(t), 0.003, 3) * 0.5
crash = lowpass(noise(len(t)), 600) * env(len(t), 0.002, 4) * 3
save("enemy_death_big", crush(glide + crash + osc("sine", 55, t) * env(len(t), 0.002, 3) * 0.6, 5, 3), 0.85)

# ---------------- 원정 ----------------
t = t_of(1.2)
f = np.where(t < 0.3, 196, 294)
saw = sum(np.sin(2 * np.pi * np.cumsum(f * k / SR)) / k for k in range(1, 7))
amp = np.where(t < 0.3, np.minimum(t / 0.04, 1), np.exp(-(t - 0.3) * 1.6))
drum = sum(at(len(t), o, osc("sine", 90 * np.exp(-t_of(0.2) * 10), t_of(0.2)) * env(int(SR * 0.2), 0.001, 8)) for o in (0.0, 0.3))
save("expedition_depart", lowpass(saw * amp, 2200) + drum * 0.8, 0.8)

t = t_of(1.0)
x = np.zeros_like(t)
for f0, o in [(523, 0.0), (659, 0.14), (784, 0.28), (1047, 0.42)]:
    tt = t_of(0.55)
    x += at(len(t), o, osc("tri", f0, tt) * env(len(tt), 0.003, 4))
save("expedition_return", crush(x, 7, 2), 0.75)


# ================= 2026-12-10 2차: 노트 11 §3 P2/P3 중 게임에 순간이 있는 것 =================
def hit(sec, f0, cut, fdec=10, ncurve=20, ratio=1.5):
    t = t_of(sec)
    return osc("sine", f0 * np.exp(-t * fdec), t) * env(len(t), 0.001, 8) + lowpass(noise(len(t)), cut) * env(len(t), 0.0005, ncurve) * ratio


# 성문 열림/닫힘: 삐걱(내려가는/올라가는 사각파 떨림) + 쿵
t = t_of(0.9)
creak = osc("square", (180 + 60 * np.sin(2 * np.pi * 3 * t)) * (1 + 0.4 * t), t, 0.2) * np.sin(np.pi * t / 0.9) * 0.3
save("gate_open", crush(lowpass(creak, 1200) + at(len(t), 0.7, hit(0.2, 90, 400) * 0.7), 6, 2), 0.75)
creak = osc("square", (240 + 60 * np.sin(2 * np.pi * 3 * t)) * (1 - 0.3 * t), t, 0.2) * np.sin(np.pi * t / 0.9) * 0.3
save("gate_close", crush(lowpass(creak, 1200) + at(len(t), 0.65, hit(0.25, 70, 500) * 1.0), 6, 2), 0.8)

# 용병 피격: 짧은 둔탁 + 낮은 신음 사각파
t = t_of(0.18)
save("merc_hurt", crush(hit(0.18, 180, 900, 12, 25) + osc("square", 220 * np.exp(-t * 3), t, 0.3) * env(len(t), 0.002, 8) * 0.3, 6, 2), 0.75)
# 갑옷 타격: 쇳소리
t = t_of(0.2)
clank = sum(osc("sine", 1400 * r, t) * a for r, a in [(1, 0.5), (1.73, 0.35), (2.6, 0.25)]) * env(len(t), 0.0005, 14)
save("hit_armor", crush(clank + noise(len(t)) * env(len(t), 0.0003, 50) * 0.6, 6, 2), 0.75)
# 적 화살·투창
t = t_of(0.16)
save("enemy_arrow", crush(osc("tri", 480 * np.exp(-t * 5), t) * env(len(t), 0.001, 12) + lowpass(noise(len(t)), 3000) * env(len(t), 0.001, 20) * 0.4, 6, 2), 0.7)
# 건물 피격: 나무 쾅
save("building_hit", crush(hit(0.22, 130, 700, 9, 22, 2.0), 6, 2), 0.8)
# 망령 귀환: 차갑게 오르는 음 + 떨림
t = t_of(1.1)
f = 300 * (1 + t * 0.8) * (1 + 0.02 * np.sin(2 * np.pi * 7 * t))
save("ghost_return", crush(osc("sine", f, t) * np.sin(np.pi * t / 1.1) + osc("sine", f * 1.5, t) * np.sin(np.pi * t / 1.1) * 0.3, 7, 2), 0.7)

# 생산
save("work_farm", crush(hit(0.16, 150, 500, 10, 25, 1.8), 6, 2), 0.7)          # 괭이가 흙을 침
t = t_of(0.25)
save("resource_drop", crush(at(len(t), 0, hit(0.12, 200, 800)) + at(len(t), 0.09, hit(0.12, 170, 700) * 0.7), 6, 2), 0.7)
t = t_of(1.3)
crack = crush(noise(len(t)) * (rng.random(len(t)) > 0.85), 4, 3) * np.clip(1 - t / 0.6, 0, 1) * 0.5
save("work_tree_fall", crack + at(len(t), 0.7, hit(0.6, 60, 300, 3, 6, 3.0)), 0.85)
t = t_of(0.6)
save("food_shortage", crush(osc("square", np.where(t < 0.2, 262, np.where(t < 0.4, 247, 233)), t, 0.5) * env(len(t), 0.003, 2), 6, 2), 0.6)
t = t_of(0.45)
gulp = sum(at(len(t), o, osc("sine", 300 * (1 + t_of(0.08) * 8), t_of(0.08)) * np.sin(np.pi * t_of(0.08) / 0.08)) for o in (0.0, 0.13, 0.26))
save("potion_drink", crush(gulp + at(len(t), 0.36, osc("sine", 1500, t_of(0.09)) * env(int(SR * 0.09), 0.001, 8) * 0.4), 7, 2), 0.7)

# UI
t = t_of(0.18)
coin = at(len(t), 0, osc("square", 1976, t_of(0.06), 0.5) * 0.6) + at(len(t), 0.05, osc("square", 2637, t_of(0.13), 0.5) * env(int(SR * 0.13), 0.001, 5))
save("ui_coin", crush(coin, 6, 2), 0.6, "ui")
t = t_of(0.1)
save("ui_select_unit", crush(osc("square", np.where(t < 0.04, 880, 1175), t, 0.25) * env(len(t), 0.001, 4), 6, 2), 0.6, "ui")
t = t_of(0.4)
save("hire_worker", crush(sum(at(len(t), o, osc("tri", f, t_of(0.2)) * env(int(SR * 0.2), 0.002, 5)) for f, o in [(392, 0), (523, 0.1), (659, 0.2)]), 7, 2), 0.7, "ui")
t = t_of(0.12)
save("ui_time_speed", crush(osc("square", 600 * (1 + t * 6), t, 0.125) * env(len(t), 0.001, 4), 6, 2), 0.55, "ui")
t = t_of(0.35)
save("ui_save", crush(at(len(t), 0, osc("tri", 784, t_of(0.12))) + at(len(t), 0.12, osc("tri", 1175, t_of(0.23)) * env(int(SR * 0.23), 0.002, 4)), 7, 2), 0.6, "ui")
t = t_of(0.03)
save("ui_hover", crush(osc("square", 2000, t, 0.125) * env(len(t), 0.001, 6), 6, 2), 0.4, "ui")

# 적 종류별
t = t_of(1.0)
save("wolf_howl", crush(osc("sine", 420 + 200 * np.sin(np.pi * np.clip(t / 0.6, 0, 1)) - 120 * np.clip(t - 0.6, 0, 1), t) * np.sin(np.pi * t / 1.0) ** 0.8, 7, 2), 0.7)
t = t_of(0.5)
save("goblin_shout", crush(osc("square", 330 * (1 + 0.5 * np.sin(2 * np.pi * 9 * t)) * (1 + t), t, 0.3) * env(len(t), 0.005, 3) + lowpass(noise(len(t)), 1500) * env(len(t), 0.005, 5) * 0.4, 5, 3), 0.7)
t = t_of(0.3)
save("slime_squish", crush(lowpass(noise(len(t)), 500) * env(len(t), 0.005, 6) * 2 + osc("sine", 200 * (1 - t * 2), t) * env(len(t), 0.005, 8) * 0.6, 6, 2), 0.7)
t = t_of(0.4)
save("spider_hiss", crush(lowpass(noise(len(t)), 5000) * np.sin(np.pi * t / 0.4) - lowpass(noise(len(t)), 1500) * np.sin(np.pi * t / 0.4) * 0.8, 6, 2), 0.6)
t = t_of(0.3)
save("skeleton_rattle", crush(sum(at(len(t), o, hit(0.05, 900, 4000, 2, 40, 1.0)) for o in (0.0, 0.05, 0.11, 0.16, 0.22)), 6, 2), 0.7)
t = t_of(0.8)
save("ghoul_moan", crush(lowpass(osc("square", 110 * (1 + 0.04 * np.sin(2 * np.pi * 5 * t)) * (1 - 0.2 * t), t, 0.4), 700) * np.sin(np.pi * t / 0.8), 6, 2), 0.7)

# 게임 흐름
t = t_of(0.9)
save("event_threat_up", crush(sum(at(len(t), o, osc("square", f, t_of(0.3), 0.5) * env(int(SR * 0.3), 0.003, 3)) for f, o in [(147, 0), (156, 0.3)]) + lowpass(noise(len(t)), 200) * env(len(t), 0.01, 2), 6, 2), 0.75)
t = t_of(0.9)
save("event_scout_return", crush(sum(at(len(t), o, osc("tri", f, t_of(0.4)) * env(int(SR * 0.4), 0.003, 3)) for f, o in [(587, 0), (740, 0.15), (880, 0.3), (1175, 0.45)]), 7, 2), 0.7)
