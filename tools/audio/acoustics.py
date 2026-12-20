"""Offline synthesis and mixing. All time values are seconds, all notes are MIDI numbers."""
from functools import lru_cache
from pathlib import Path
import subprocess
import zlib

import numpy as np
from scipy import signal
from scipy.io import wavfile

RATE = 44100
PI = np.pi


def seed(name):
    return np.random.default_rng(zlib.crc32(('Citadel/' + name).encode()))


def hz(note):
    return 440 * 2 ** ((note - 69) / 12)


def db(d):
    return 10 ** (d / 20)


def time(d):
    return np.arange(round(RATE * d), dtype=np.float64) / RATE


def stereo(d):
    return np.zeros((round(RATE * d), 2), dtype=np.float32)


def sin(cycles):
    return np.sin(2 * PI * cycles)


def phase(f):
    return np.cumsum(f) / RATE


def slide(t, f, end, tau):
    return end * t + (f - end) * tau * (1 - np.exp(-t / tau))


def gate(t, a=.001, r=.03):
    return np.sin(np.minimum(1, t / a) * PI / 2)**2 * np.sin(np.minimum(1, (t[-1] - t) / r) * PI / 2)**2


def rms(x):
    return max(1e-10, np.sqrt(np.mean(x ** 2)))


def color(x, lo, hi, order=2):
    return signal.sosfilt(_filter(lo, hi, order), x, axis=0)


@lru_cache(maxsize=512)
def _filter(lo, hi, order):
    if not lo:
        return signal.butter(order, hi, 'lowpass', fs=RATE, output='sos')
    if not hi:
        return signal.butter(order, lo, 'highpass', fs=RATE, output='sos')
    return signal.butter(order, [lo, hi], 'bandpass', fs=RATE, output='sos')


def air(rng, t, lo, hi):
    x = color(rng.normal(size=len(t)), lo, hi)
    return x / rms(x)


def drift(rng, t, speed):
    xp = np.arange(0, t[-1] + 1 / speed, 1 / speed)
    return np.interp(t, xp, rng.normal(size=len(xp)))


def place(buf, pos, x, amp=1, pan=0, loop=False):
    """Stereo layers keep their width. Mono objects use an equal-power pan."""
    i = round(RATE * pos)
    if loop:
        i %= len(buf)
    if x.ndim == 1:
        a = (1 + pan) * PI / 4
        x = x[:, None] * np.array([np.cos(a), np.sin(a)]).T * amp
    else:
        x = x * amp
    if i < 0:
        x = x[-i:]
        i = 0
    if i >= len(buf):
        return
    n = min(len(buf) - i, len(x))
    buf[i:i+n] += x[:n]
    if loop and n < len(x):
        buf[:len(x)-n] += x[n:]


def reverb(buf, rng, mix=.18, rt=.76, pre=.012, loop=False):
    """Low mids linger longer than high frequencies. Wrap the impulse tail for looping beds."""
    if mix <= 0:
        return buf
    t = time(rt)
    src = buf.mean(axis=1)
    out = buf.copy()
    for j in range(2):
        early = np.zeros_like(t)
        for d, g in ((.006,.40),(.014,-.33),(.026,.28),(.039,.21),(.058,-.14),(.087,.1)):
            early[round(RATE*(d+rng.uniform(0,.005)))] = g
        ir = (air(rng,t,155,2300) * np.exp(-6.9*t/rt)
              + air(rng,t,1800,7100) * np.exp(-12*t/rt)*.47)
        ir *= np.minimum(1, t/.032)
        ir /= np.linalg.norm(ir)
        ir = np.pad(ir + early, (round(RATE*pre),0)).astype('f')
        y = signal.oaconvolve(src, ir)
        out[:,j] += mix*y[:len(src)]
        if loop:
            out[:len(y)-len(src),j] += mix*y[len(src):]
    return out


def filter_loop(x, lo, hi, cyclic):
    if not cyclic:
        return color(x, lo, hi)
    n = RATE // 4
    return color(np.concatenate((x[-n:],x)), lo, hi)[n:]


def loudness(x):
    # K-weighted, gated 400 ms blocks, with a short-sound path for UI clicks.
    b = [1.5308412300503476, -2.650979995154729, 1.169079079921587]
    a = [1, -1.6636551132560204, .7125954280732254]
    y = signal.lfilter(b, a, x, axis=0)
    y = signal.lfilter([1, -2, 1], [1, -1.9891696736297957, .9891990357870394], y, axis=0)
    n = RATE // 10
    if len(x) < 4*n:
        power = np.sum(y*y)/max(len(x),n)
    else:
        z = np.sum(y[:len(y)//n*n].reshape((-1,n*2))**2, axis=1)/n
        blocks = np.convolve(z, [.25]*4, mode='valid')
        first = blocks[blocks > 1e-7]
        power = np.mean(first[first > first.mean()*.1]) if len(first) else 0
    return 10*np.log10(max(power, 1e-12)) - .691


def master(x, target=-20, ceiling=-3.0, loop=False, lo=40, hi=15400):
    x = filter_loop(x, lo, hi, loop).astype('f')
    if not loop:
        x *= gate(time(len(x)/RATE), .0006, min(.064,len(x)/RATE*.11))[:,None]
    x *= db(target - loudness(x))
    # A soft knee only on transient peaks, never normalize quiet endings independently.
    cap = db(ceiling)
    x *= min(1., 1.9*cap/np.max(np.abs(x)))
    k = cap*.63
    over = np.abs(x) > k
    x[over] = np.sign(x[over]) * (k+(cap-k)*np.tanh((np.abs(x[over])-k)/(cap-k)))
    if not np.all(np.isfinite(x)) or np.max(np.abs(x)) > .99 or rms(x) < .0001:
        raise ValueError('Invalid level')
    return x


def write(path, buf, stems=None):
    path = Path(path)
    path.parent.mkdir(parents=True,exist_ok=True)
    samples = np.rint(buf * 32767).astype('<i2')
    if path.suffix == '.ogg':
        subprocess.run(['ffmpeg','-nostdin','-loglevel','error','-y','-f','s16le',
                        '-ar',str(RATE),'-ac','2','-i','pipe:0','-map_metadata','-1',
                        '-c:a','libvorbis','-q:a','5','-metadata','title='+path.stem,
                        str(path)], input=samples.tobytes(), check=True)
        if stems:
            stems.mkdir(parents=True,exist_ok=True)
            wavfile.write(stems/(path.stem+'.wav'), RATE, samples)
    else:
        wavfile.write(path, RATE, samples)
    print(f'{path.name:34s} {len(buf)/RATE:7.3f}s {loudness(buf):5.1f} LUFS {20*np.log10(np.max(np.abs(buf))):5.1f} dB',flush=True)
