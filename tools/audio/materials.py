"""Partials, resonators, moving air, particles, and point impacts."""
import numpy as np

from acoustics import RATE, PI, air, color, drift, gate, master, phase, place, reverb, rms, seed, sin, slide, stereo, time
from instruments import modes, note_at, resonances


# Ratio, level and ring time for free modes of several materials.
MODES = {
    'wood': [(1,1,.046),(1.54,.39,.029),(2.71,.54,.026),(4.72,.25,.017),(7.21,.21,.011),(9.7,.11,.008)],
    'oak': [(1,.71,.113),(1.43,.68,.075),(2.73,.47,.059),(4.16,.32,.042),(6.9,.31,.025),(11.2,.15,.011)],
    'stone': [(1,.66,.053),(1.16,.41,.068),(1.64,.49,.057),(2.34,.72,.023),(4.04,.23,.024),(5.66,.35,.016),(9.81,.16,.012)],
    'iron': [(1,.6,.206),(1.72,.42,.117),(2.74,.62,.153),(3.73,.21,.206),(5.44,.44,.087),(6.87,.29,.059),(12.21,.11,.093)],
    'edge': [(1,.69,.144),(1.031,.33,.216),(2.06,.32,.082),(2.41,.42,.183),(3.24,.19,.063),(4.17,.29,.104),(6.41,.23,.038)],
    'bronze': [(1,.71,.109),(1.415,.4,.127),(1.791,.32,.051),(2.71,.29,.08),(3.41,.22,.041),(5.82,.19,.035)],
    'glass': [(1,.96,.225),(1.366,.44,.117),(2.137,.35,.084),(3.56,.21,.034),(4.01,.098,.042)],
    'bone': [(1,.89,.024),(1.32,.44,.031),(1.94,.35,.016),(3.34,.34,.027),(5.77,.26,.015)],
}


class Scene:
    def __init__(self, name, duration, wet=.18, rt=.75, lo=55):
        self.b = stereo(duration)
        self.wet, self.rt, self.lo = wet, rt, lo
        self.r = seed(name)
        self.u = self.r.uniform
        self.scale = self.u(.947,1.052)

    def put(self, pos, x, g=1, pan=0):
        place(self.b,pos,x,g,pan)

    def note(self, pos, kind, pitch, g, pan=0, length=None):
        note_at(self.b,self.r,kind,pos,pitch,g,pan,length)

    def hit(self, pos, mat, f, g, pan=0, life=1):
        parts = MODES[mat]
        t = time(min(1.45, max(.052,4*max(p[2] for p in parts)*life)))
        f *= self.scale*self.u(.98,1.02)
        x = modes(t,f,[(ratio*self.u(.992,1.008),v*self.u(.81,1.15),
                        d*life*self.u(.81,1.17),self.u(0,.41)) for ratio,v,d in parts if ratio*f<14700])
        x += air(self.r,t,1070,9600)*.49*np.exp(-t/.005)
        x += air(self.r,t,max(80,f*.54),min(7600,f*4.5))*.29*np.exp(-t/(.013*life))
        self.put(pos,np.tanh(.73*x)*gate(t,.00047,.018),g,pan)

    def thud(self, pos, f, g, tail=.074, pan=0):
        t = time(tail*5)
        f = self.scale*f
        x = sin(slide(t,f*2.22,f,.014))*np.exp(-t/tail)
        x += .32*sin(slide(t,f*3.17,f*1.46,.01)+.13)*np.exp(-t/(tail*.71))
        x += .46*air(self.r,t,max(f*.61,34),f*3.66)*np.exp(-t/(tail*.6))
        self.put(pos,np.tanh(x)*gate(t,.0011,.033),g,pan)

    def grains(self, pos, d, n, mat, freq, g, width=.39, life=.38, scatter=1.22):
        for _ in range(n):
            tt = self.r.random() ** scatter
            self.hit(pos+tt*d,mat,self.u(*freq),g*self.u(.34,1)*(1-.76*tt),
                     self.u(-width,width),life*self.u(.71,1.18))

    def dust(self, pos, lo, hi, g, tail, pan=0, rise=.0012, rough=0):
        t = time(tail*4+rise)
        x = air(self.r,t,lo,hi)
        if rough:
            x *= np.clip(.78+rough*drift(self.r,t,66),0,1.6)
        x *= gate(t,rise,min(tail,.08))*np.exp(-np.maximum(0,t-rise)/tail)
        self.put(pos,x,g,pan)

    def swish(self,pos,d,g,pan=0,low=285,high=6100,peak=.5,space=.19):
        # Turbulent pass with independent near and far edges.
        t = time(d)
        u = t / d
        v = np.exp(-((u-peak)/.223)**2)
        y = air(self.r,t,low,low*2.44)*(1-u*.57)
        y += .57*air(self.r,t,low*1.89,low*4.8)*u
        y += air(self.r,t,low*2.3,high)*.37*v
        y *= (.9+.085*drift(self.r,t,79))*gate(t,d*.2,d*.3)*v
        self.put(pos,y,g,pan+space*(2*u-1))

    def chord(self,pos,pitches,kind,g,gap=.071,pan=0,d=None):
        for i,note in enumerate(pitches):
            self.note(pos+i*gap,kind,note,g*.89**i,pan+.18*sin(i*.34),d)

    def crack(self,pos,d,g,pan=0):
        # Non-periodic fractures. Each pop has its own short, decaying noise.
        t = time(d)
        a = np.zeros_like(t)
        for _ in range(int(180*d)+7):
            start = int(self.r.random()**1.42 * len(t))
            n = min(len(t)-start,self.r.integers(23,970))
            a[start:start+n] += self.u(.31,1.2)*np.exp(-np.arange(n)/self.u(19,162))
        x = air(self.r,t,410,7390)*a
        self.put(pos,x*gate(t,.001,d*.24),g,pan)

    def drops(self,pos,d,n,g,base=490):
        for _ in range(n):
            t = time(self.u(.036,.082))
            f = self.u(base,base*4.75)
            x = sin(slide(t,f*.67,f*1.27,.011))*np.exp(-t/.012)
            x += air(self.r,t,700,6500)*.25*np.exp(-t/.013)
            self.put(pos+self.u(0,d),x*gate(t,.002,.01),g*self.u(.28,1),self.u(-.52,.52))

    def rub(self,pos,d,f,g,pan=0):
        # Irregular stick-slip creak with its upper partials moving together.
        t = time(d)
        p = phase(f*(.84+.18*sin(t/d*.81)+.059*drift(self.r,t,27)))
        y = np.arctan2(.91*sin(p),1-.91*np.cos(2*PI*p))
        y += air(self.r,t,90,1230)*.37
        x = resonances(y,[(174,4,.67),(353,4,.74),(716,6,.59),(1180,4,.39)])
        x *= np.clip(.57+.33*drift(self.r,t,35),.12,1.2)*gate(t,.052,d*.27)
        self.put(pos,x,g,pan)

    def voice(self,pos,d,f,end,g,shape='growl',pan=0):
        # Noise and a subharmonic excitation through moving vocal resonances.
        t = time(d)
        u = t/d
        howl = shape in ('howl','ghost')
        k = .0038 if howl else .047
        fundamental = np.interp(u,[0,.18,.45,.7,1],[.66*f,f,f*1.052,end*1.08,end*.73])
        p = phase(fundamental*(1+k*drift(self.r,t,64)+.019*sin(4.4*t)))
        source = np.arctan2(.88*sin(p),1-.88*np.cos(2*PI*p))
        if not howl:
            source += .59*sin(.5*p)*(.45+.48*sin(.37*p))+.24*air(self.r,t,85,2520)
            source *= np.clip(.84+.28*drift(self.r,t,44),.28,1.41)
        else:
            source = .7*sin(p)+.36*source
        source += (.36 if shape=='ghost' else .089)*air(self.r,t,210,2540)
        shift = {'goblin':1.35,'troll':.63,'ghost':1.2,'growl':.81}.get(shape,1.)
        open_v = resonances(source,[(612*shift,5,1.17),(1162*shift,6,1.12),(2451*shift,5,.52)])
        close_v = resonances(source,[(381*shift,4,1.32),(790*shift,6,1.13),(2063*shift,5,.42)])
        a = np.sin(u*PI)**.68
        if shape=='howl':
            a *= .3
        x = open_v*a+close_v*(1-a)
        v = gate(t,d*(.22 if howl else .086),d*.38)
        self.put(pos,x/rms(x)*v,g,pan)

    def finish(self,level=-19,cap=-3):
        return master(reverb(self.b,self.r,self.wet,self.rt),level,cap,False,self.lo)
