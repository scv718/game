"""Seamless environmental recordings synthesized from filtered air and short gestures."""
import numpy as np

from acoustics import RATE, filter_loop, gate, master, phase, place, reverb, rms, seed, sin, stereo, time
from materials import Scene

DURATIONS = {'amb_day_village':53, 'amb_night':61, 'amb_forest':37,
             'amb_river':29, 'amb_portal':31, 'amb_corruption':41, 'amb_dungeon':47}


def wind(b, r, t, lo, hi, gain, speed):
    d = len(t)/RATE
    for pan in [-.79,.79]:
        x = filter_loop(r.normal(size=len(t)),lo,hi,True)
        u = t/d
        v = .77 + .19*sin(speed*u+r.random())+.106*sin((speed*2+3)*u+r.random())
        v += .061*sin((speed*4+3)*u+r.random()) + .04*sin((speed*9+2)*u+r.random())
        place(b,0,x*v,gain/rms(x),pan)


def birds(b, r, at, pan, n, base, g):
    for i in range(n):
        d = r.uniform(.075,.21)
        t = time(d)
        pitch = base*r.uniform(.87,1.12)
        f = pitch*np.interp(t/d,[0,.19,.57,.89,1],[.86,1.12,1.03,.84,.87])
        f += (15+20*i)*sin(t*42)
        p = phase(f)
        x = (sin(p)+.16*sin(2.01*p)+.052*sin(3*p))*gate(t,.019,.054)
        place(b,at,x,g*r.uniform(.64,1.13),pan,True)
        at += d+r.uniform(.046,.291)


def landscape(sid):
    r = seed(sid)
    d = DURATIONS[sid]
    b = stereo(d)
    t = time(d)
    wind(b,r,t,82,526,.43,5)
    wind(b,r,t,392,2314,.207,9)
    if sid=='amb_day_village':
        wind(b,r,t,872,5360,.095,11)
        for i,at in enumerate([1.3,4.1,12.3,13.99,21,25.3,33.8,41.6,46.7]):
            birds(b,r,at,r.uniform(-.76,.76),int(r.integers(2,6)),r.uniform(1800,3450),r.uniform(.32,.56))
        for i,at in enumerate([8.45,30.24,37.42,49.73]):
            a = Scene(sid+str(i),2.42)
            for j in range(3):
                a.hit(.432*j,'wood' if i%2==0 else 'iron',253 if i%2==0 else 496,.89,life=.69)
                a.thud(.44*j,134,.69)
            place(b,at,a.b,.37,loop=True)
    elif sid=='amb_night':
        wind(b,r,t,957,4900,.042,5)
        for _ in range(21):
            at,pan,f = r.uniform(0,d),r.uniform(-.81,.81),r.uniform(3141,4830)
            period = r.uniform(.192,.61)
            for j in range(int(r.integers(5,18))):
                burst = time(r.uniform(.079,.167))
                pulses = (.5+.5*sin(burst*r.uniform(26,41)))**1.71
                x = pulses*sin(f*burst+.21*sin(39*burst))*gate(burst,.021,.036)
                place(b,at+j*period,x,r.uniform(.047,.112),pan,True)
        for at,pan,g in [(7.06,-.37,.533),(7.8,-.37,.307),(9.4,-.37,.438),
                         (36.401,.61,.336),(37.679,.61,.442),(38.24,.61,.3)]:
            ow = time(r.uniform(.377,.798))
            p = phase(378+36*np.sin(ow*5.1)-57*ow)
            place(b,at,(sin(p)+.2*sin(2*p))*gate(ow,.108,.28),g,pan,True)
    elif sid=='amb_forest':
        wind(b,r,t,547,4921,.265,4)
        wind(b,r,t,1560,9054,.132,8)
        for i in range(21):
            a = Scene(sid+str(i),1.92)
            a.dust(0,571,4336,.45,.46,r.uniform(-.67,.67),.4,.41)
            a.crack(.31,.531,.186)
            if i%6==0:
                a.rub(.007,.83,193,.462,r.uniform(-.54,.54))
            place(b,r.uniform(0,d),a.b,.86,loop=True)
    elif sid=='amb_river':
        wind(b,r,t,206,991,.531,7)
        wind(b,r,t,911,5161,.416,11)
        wind(b,r,t,3602,8824,.139,23)
        for i in range(53):
            a = Scene(sid+str(i),.73)
            a.drops(0,.588,31,.571,573)
            a.dust(.045,920,7140,.334,.134,r.uniform(-.77,.77),.09,.457)
            place(b,r.uniform(0,d),a.b,.84,loop=True)
    elif sid=='amb_dungeon':
        wind(b,r,t,48,217,.55,4)
        wind(b,r,t,286,422,.126,9)
        for i in range(14):
            a = Scene(sid+str(i),1.17)
            a.drops(.05,.143,int(r.integers(1,4)),2.6,427)
            a.hit(.011,'glass',970,.652,life=.7)
            a.dust(.035,610,4120,.55,.034)
            place(b,r.uniform(0,d),a.b,1,loop=True)
        for i in range(4):
            a = Scene(sid+'iron'+str(i),1.73)
            a.grains(0,.717,12,'iron',(146,531),1.01,life=.98)
            place(b,r.uniform(0,d),a.b,.689,loop=True)
    else:
        portal = sid=='amb_portal'
        wind(b,r,t,39,164,.647 if portal else .411,4)
        wind(b,r,t,497,1132,.132,13)
        for f,pan,g in [(55,-.14,.752),(73.42,.21,.54),(110.73,.18,.42),(151.4,-.34,.28)]:
            v = .75+.22*sin(4*t/d+r.random())
            p = round(f*d)*t/d+.23*sin(9*t/d+r.random())
            place(b,0,v*sin(p),g*(1 if portal else .37),pan)
        for i in range(9):
            a = Scene(sid+str(i),2.8)
            if portal:
                a.crack(.001,.742,.716)
                a.dust(0,186,916,.82,.198,r.uniform(-.61,.61),rise=.146)
            else:
                a.voice(0,1.912,r.uniform(131,291),114,.263,'ghost',r.uniform(-.77,.77))
                a.dust(.031,1673,3210,.214,.327,r.uniform(-.68,.68),.731,.38)
            place(b,r.uniform(0,d),a.b,1,loop=True)
    cave = sid in ('amb_dungeon','amb_corruption','amb_portal')
    y = reverb(b,r,.79 if cave else .217,3.69 if cave else .84,.027,True)
    return master(y,-25.0,-5.2,True,36,12600)
