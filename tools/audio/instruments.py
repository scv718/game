"""The small ensemble used for the score, bells, signals and interface."""
from functools import lru_cache

import numpy as np
from scipy import signal

from acoustics import RATE, PI, air, color, drift, gate, hz, phase, place, rms, seed, sin, slide, time


def modes(t, f, parts):
    return sum(g*sin(f*r*t+p)*np.exp(-t/d) for r,g,d,p in parts)


def resonances(x, peaks):
    out = x.copy() * .18
    for f, q, g in peaks:
        b, a = signal.iirpeak(f, q, fs=RATE)
        out += g * signal.lfilter(b, a, x)
    return out


def pluck(rng, f, t, kind):
    # Paired strings. The pluck position sets which partials are suppressed.
    bass = kind == 'pizz'
    wire = kind == 'psaltery'
    pick = rng.uniform(.115,.19) if wire else rng.uniform(.165,.31)
    tau = (.35 if bass else (.82 if wire else .52)) * (221 / f)**.32
    x = np.zeros_like(t)
    for c in range(1 if bass else 2):
        ft = f * (1 + rng.normal(0,.0015) + c*.0017)
        p = slide(t, ft*1.0065, ft, .025)
        y = np.zeros_like(t)
        for n in range(1, min(19, int(8150/f))):
            stretch = (1+(.00013 if wire else .000055)*n*n)**.5
            level = np.sin(n*PI*pick) / (n**(.93 if wire else 1.16))
            rate = (1 + .10*(n-1) + (n*.065)**2) / tau
            y += level*np.exp(-t*rate)*sin(n*p*stretch + rng.uniform(-.04,.04))
        x += np.roll(y*gate(t,.0013,.065),round(RATE*c*.0042))*(1 if not c else .58)
    x += air(rng,t,850,5700 if wire else 3200)*np.exp(-t/.008)*(.07 if bass else .105)
    x += air(rng,t,100,480)*np.exp(-t/.022)*.091
    body = [(108,4,.75),(196,4,.88),(295,7,.48),(496,3,.49),(1120,2,.22),(2500,3,.13)]
    if bass:
        body = [(81,3,1.1),(168,3,.75),(266,4,.75),(570,3,.39),(1205,4,.13)]
    if wire:
        body = [(225,3,.7),(411,4,.58),(615,4,.65),(1050,2,.45),(2610,3,.23)]
    x = resonances(x, body)
    x = color(x,50,9400 if wire else (2250 if bass else 5400))
    return x * gate(t,.0009,.071) / rms(x[:int(.19*RATE)]) * .31


def flute(rng, f, t, dark=False):
    d = t[-1]
    breath = air(rng,t,430,3200)
    attack = .074 if dark else .044
    v = gate(t, min(attack,d*.31),min(.14,d*.31))
    v *= np.minimum(1,1-.16*(t/d)**2 + .033*drift(rng,t,7) + .034*sin(4.8*t))
    v = np.clip(v,0,1)
    pitch = 1 - .014*np.exp(-t/.024) - .012*(t/d)**10 + .0021*drift(rng,t,6)
    pitch += .0033 * np.minimum(1,t/.48) * sin(t*rng.uniform(4.45,5.65))
    p = phase(f*pitch + breath*2.2)
    jet = air(rng,t,820,2070 if dark else 3850)
    x = v * ((.76 if dark else .88)*sin(p+.0009*jet))
    x += (.183 if dark else .113)*v**2*sin(2*p+.24) + (.20 if dark else .13)*v**3*sin(3*p+.33)
    x += .043*v**3*sin(4*p+.041) + .03*v**4*sin(5*p+.16)
    x += (.026*breath + .016*jet*(1+.65*sin(p)))*v
    x += .062*jet*np.exp(-t/.039)*gate(t,.009,.034)
    x = .92*x + .11*resonances(x, [(592,3,1),(1342,5,1.3),(2393,3,.84)])
    return x * (.48 if f<660 else .423)


def bow(rng, f, t, short, soft):
    # A changing bridge spectrum around lightly detuned strings, with a separate bow scrape.
    d = t[-1]
    onset = .026 if short else (.21 if soft else .101)
    x = np.zeros_like(t)
    attack = gate(t, min(onset,d*.34), min(d*.44,.105 if short else .29))
    swell = .80+.15*np.sin(PI*t/d)+.034*drift(rng,t,6)
    if short:
        swell = np.exp(-t/(.32+.16*d))*(.88+.14*sin(t*6))
    for _ in range(2 if short else 3):
        vibrato = .0039*sin(t*rng.uniform(4.35,5.68)+rng.random())*np.minimum(1,t/.42)
        pitch = 1 + vibrato + rng.normal(0,.0029)+.0021*drift(rng,t,7.5)
        pitch += rng.uniform(-.023,.003)*np.exp(-t/.046)
        p = phase(f*pitch) + rng.random()
        # Band-limited sawtooth with the Helmholtz corner rounded at low bow pressure.
        q = .78 if soft else (.835 if short else .82)
        q = q + .023*drift(rng,t,4.6) + .035*np.exp(-t/.048)
        q = np.minimum(q, .91-f/4600)
        x += np.arctan2(q*sin(p), 1-q*np.cos(2*PI*p))
    x += air(rng,t,750,4100) * (.066+.145*np.exp(-t/.088))
    x += air(rng,t,180,880)*.074
    wood = [(98,3,.64),(173,3,.89),(270,5,.56),(420,3,.53),(740,5,.39),
            (1160,3,.22),(1880,3,.19),(2670,3,.22)]
    if f > 220:
        wood = [(244,4,.62),(426,4,.81),(539,4,.43),(725,4,.50),
                (1020,3,.31),(1550,4,.25),(2460,2,.26)]
    x = color(resonances(x,wood), 46, 3200 if soft else 5800)
    return x / rms(x) * (.35 if short else .266) * attack * swell


def brass(rng, f, t, brassiness=.86):
    d = t[-1]
    v = gate(t,min(.09,d*.29),min(.26,d*.34))
    v *= np.clip(.94-.085*t/d+.12*np.exp(-((t-.119)/.073)**2)+.019*drift(rng,t,7),0,1)
    pitch = 1 - .043*np.exp(-t/.04)+.011*np.exp(-((t-.11)/.081)**2)
    pitch += .0029*sin(t*4.73+.2)*np.minimum(1,t/.55)-.012*(t/d)**8+.0019*drift(rng,t,5)
    p = phase(f*pitch)
    x = np.zeros_like(t)
    for k,g in enumerate([.95,.81,.63,.45,.35,.23,.147,.115,.08,.058,.048,.026,.016,.01],1):
        x += g*v**(.85+k*.12)*brassiness**(k-1)*sin(k*p+.033*k*k-.17*k+.013*k*sin(3.12*t))
    x += air(rng,t,380,1820) * (.027*v+.081*np.exp(-t/.063))*gate(t,.021,.1)
    x = np.tanh(x*.74)
    return (.82*x+.22*resonances(x, [(253,2,.82),(700,2,.77),(1490,4,.35)]))*gate(t,.013,.062)*.68


def breath_chord(rng, f, t):
    # A wordless vowel-like resonance formed from four independently drifting sources.
    pulse = np.zeros_like(t)
    for i in range(4):
        ratio = 1 + .0045*drift(rng,t,5) + rng.normal(0,.0039)
        p = phase(f*ratio) + rng.random()
        pulse += np.exp(5*(sin(p)-1))-.184
    pulse += .039*air(rng,t,150,5600)
    a = resonances(pulse,[(590,5,2.3),(1030,9,1.8),(2530,8,.73),(3440,10,.37)])
    o = resonances(pulse,[(380,5,2.5),(760,8,1.43),(2340,8,.64),(3200,11,.27)])
    u = .46+.38*sin(.22*t+rng.random())
    x = color(a*u + o*(1-u),116,4200)
    return x/rms(x)*.22*gate(t,.49,.77)


def belfry(rng, t, f):
    # Tower bell heard through an open louvre. The hum, tierce and nominal
    # ring in pairs. Tiny frequency differences make the tail swell and ebb.
    partials = [
        (.497, .276, 1.64, .41), (.998, .411, 1.24, .69), (1.186, .392, 1.12, .59),
        (1.506, .155, .83, 1.26), (2.004, .731, .97, 1.72), (2.558, .324, .596, 2.33),
        (3.014, .55, .775, 1.15), (3.295, .186, .496, 3.75), (3.912, .279, .52, 2.116),
        (4.241, .304, .39, 2.99), (5.451, .351, .248, 3.245), (6.794, .173, .234, 2.66),
        (8.32, .183, .152, 3.91), (9.906, .172, .094, 3.4), (11.83, .128, .078, 2.67),
        (13.8, .096, .069, 4.17), (16.64, .059, .051, 6.16)
    ]
    x = np.zeros_like(t)
    for ratio, g, tau, split in partials:
        p = rng.uniform(.0,.96)
        vib = .0014 * sin(t*.66) * ratio
        main = f*ratio*t + vib + p
        x += g*(sin(main) + .49*sin(main + t*split + rng.uniform(-.21,.21))) * np.exp(-t/tau)
    x += .27*air(rng,t,1280,5900)*np.exp(-t/.019)
    return x*gate(t,.0029,min(.47,t[-1]*.20))


def bell(t, f, life=.4, tower=False):
    if tower:
        partials = [(.5,.52,1.41),(1,.86,1),(1.004,.21,1.08),(1.193,.3,.89),
                    (1.498,.21,.81),(2.001,.61,.54),(2.541,.17,.41),(2.997,.13,.37),
                    (3.782,.138,.33),(4.159,.122,.24),(5.27,.074,.17),(6.81,.081,.16),(8.44,.046,.08)]
    else:
        partials = [(1,.84,1),(1.003,.16,.86),(2.001,.225,.56),(2.71,.11,.27),(4.085,.08,.18),(5.42,.046,.115)]
    return gate(t,.0026,.08)*modes(t,f,[(r,g,tau*life,.012*j) for j,(r,g,tau) in enumerate(partials) if r*f<14700])


def skin(rng, t, f, sharp=False):
    x = sin(slide(t,2.29*f,f,.017))*np.exp(-t/.18)
    for r,g,tau in [(1.54,.67,.116),(1.98,.29,.152),(2.24,.23,.091),(2.65,.21,.052),(3.48,.15,.061)]:
        x += g*sin(slide(t,r*f*1.31,r*f,.012)+rng.random()*.2)*np.exp(-t/tau)
    x += air(rng,t,135,620)*.33*np.exp(-t/.091)+air(rng,t,780,5700)*(.37 if sharp else .127)*np.exp(-t/.024)
    return np.tanh(x*.71)*gate(t,.0014,.07)


@lru_cache(maxsize=580)
def voice(kind, note, duration, take):
    rng = seed(f'{kind}/{note}/{duration}/{take}')
    f = hz(note) * (1+rng.normal(0,.00115))
    t = time(duration)
    if kind in ('lute','psaltery','pizz'):
        x = pluck(rng,f,t,kind)
    elif kind in ('flute','pipe'):
        x = flute(rng,f,t,kind=='pipe')
    elif kind in ('viol','tenor','marc'):
        x = bow(rng,f,t,kind=='marc',kind=='tenor')
    elif kind=='vowel':
        x = breath_chord(rng,f,t)
    elif kind in ('horn','horn_ff'):
        x = brass(rng,f,t,.987 if kind=='horn_ff' else .79)
    elif kind == 'belfry':
        x = belfry(rng,t,f)
    elif kind in ('chime','tower'):
        x = bell(t,f,duration*.201,kind=='tower')
    elif kind in ('drum','tabor'):
        x = skin(rng,t,f,kind=='tabor')
    elif kind in ('brush','rattle'):
        v = air(rng,t,2400,8100)
        x = v*.22*gate(t,.014,.129)*np.exp(-t/.078)
        if kind == 'rattle':
            x += gate(t,.006,.13)*np.exp(-t/.092)*sum(.042*sin(rng.uniform(2900,8700)*t) for _ in range(11))
    else:
        raise KeyError(kind)
    return x.astype('f')


def note_at(buf, rng, kind, pos, pitch, amp, pan=0, length=None, loop=False):
    d = length or {'pizz':1.52,'lute':2.29,'psaltery':3.14,'drum':1.14,'tabor':.84,
                   'rattle':.44,'brush':.34,'tower':4.75,'chime':1.7}[kind]
    x = voice(kind,pitch,round(d,3),int(rng.integers(3)))
    place(buf,pos,x,amp,pan,loop)
