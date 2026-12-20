"""Original cues for Twilight Citadel. One grid cell is an eighth note.
In a melody, '-' ties a note and '.' leaves space. Cue tails wrap into bar one.
"""
from acoustics import master, reverb, seed, stereo
from instruments import note_at

# Bass, then a playable four-string shape. The melody moves independently.
CHORD = {
    'D': (38,50,57,62,66), 'Ds': (38,50,57,62,64), 'D6': (38,50,57,59,66),
    'D/F': (42,50,57,62,66), 'D/A': (45,50,57,62,66), 'G/D': (38,50,55,59,62),
    'G': (43,50,55,59,62), 'G6': (43,52,55,59,62), 'G/B': (47,55,59,62,67),
    'C': (36,48,55,60,64), 'C9': (36,48,55,60,62), 'C/E': (40,48,55,60,64),
    'Em': (40,52,55,59,64), 'Em7': (40,50,55,59,64), 'Am': (45,52,57,60,64),
    'A': (45,52,57,61,64), 'As': (45,52,57,62,64), 'A7': (45,49,55,57,64),
    'Bm': (35,47,54,59,62), 'Bm7': (35,47,54,57,62), 'F#m': (42,49,54,57,61),
    'F': (41,48,53,57,60), 'F/A': (45,48,53,57,60), 'Dm': (38,50,57,62,65),
    'Dm/A': (45,50,57,62,65), 'D5': (38,50,57,62,69), 'Dm7':(38,48,53,57,62),
    'Bb': (34,46,53,58,62), 'Bb/D': (38,50,53,58,65), 'Bb9': (34,48,53,58,62),
    'Gm': (43,50,55,58,62), 'Eb': (39,51,55,58,63), 'Eb/D': (38,51,55,58,63),
    'A0': (33,45,52,57,61), 'Am0': (33,45,52,57,60), 'Cs': (36,48,55,60,65),
    'Bdim': (35,47,53,59,62), 'Gm/D': (38,50,55,58,62), 'F/D': (38,48,53,57,60),
}

# A call up a fifth, a step down and a third back towards home.
FIELD = [
    '69 74 - 76 78 -', '79 - 78 76 - 74', '71 - 74 69 - -', '69 - - . 66 69',
    '71 - 74 79 - 78', '76 74 - 69 - 71', '67 71 74 73 - 71', '69 - - - . .',
    '69 74 - 76 78 81', '79 - 78 76 74 -', '71 74 78 76 - 74', '73 - - 69 . 69',
    '71 74 79 81 - 79', '78 - 76 74 - 71', '69 - 71 73 - 76', '74 - - - . .'
]
HILL = [
    '78 - - 76 74 71','73 - 76 78 - 81','79 - 78 74 - 71','69 - - - . .',
    '66 67 69 74 - 76','72 - - 67 - 69','71 74 71 67 - 64','69 - - . . .',
    '74 - 78 81 - -','83 - 81 79 78 76','78 - 74 71 69 -','66 - - . 64 66',
    '67 - 71 76 - 74','73 71 69 64 - 69','74 - - 76 - 78','74 - - - . .'
]
MARKET = [
    '67 - 69 71 74 - - 71','69 67 - - 64 - - .','72 - 71 69 67 - 64 67','69 - - - . 62 64 66',
    '67 71 - 74 76 - 74 -','71 - 69 67 64 - - 67','69 - 71 72 74 72 71 69','67 - - - - . . .',
    '71 - 74 76 79 - - 76','74 - 71 69 67 - - .','64 - 67 72 71 - 67 64','66 - - - 69 - . .',
    '76 - 74 71 69 - 67 69','72 - 71 69 67 64 - .','62 67 69 - 71 - 69 66','67 - - - . . . .',
]
NIGHT = ['57 - 62 - - -','60 - - 57 53 -','55 - - - . .','52 - - - - .',
         '50 - 53 - 57 -','58 - - 57 55 -','53 - 52 - . .','50 - - - . .']
WATCH = ['62 - - 69 - 67 - -', '65 - - - 64 - 62 -', '58 - 62 65 - - 64 -','60 - - - . . . .',
         '55 - 62 - 67 - 65 -','64 - - 62 - 60 57 -','58 - 60 - 61 - 64 -','62 - - - - . . .']
WAR = ['50 - 57 - - 55 53 -','50 - - . 53 55 57 -','58 - 57 55 - 53 50 -','48 - - - . . 48 52',
       '53 - 57 - 60 - 62 -','58 - - 57 55 - 53 -','52 - 55 58 57 - 52 -','50 - - - . . . .']


class Score:
    def __init__(self, name, bars, cells, bar):
        self.rng = seed(name)
        self.buf = stereo(bars*bar)
        self.step = bar/cells
        self.cells = cells
        self.bar = bar

    def play(self, bar, cell, inst, pitch, vel, pan=0, length=None):
        pos = bar*self.bar+cell*self.step+self.rng.normal(0,.009 if inst!='drum' else .003)
        if self.cells in (6,8) and self.step >= .3:
            pos += (.016 if cell%2==1 else 0) + (.021 if bar%4==3 else 0)
        note_at(self.buf, self.rng, inst, pos, pitch, vel*self.rng.uniform(.91,1.09),
                pan+self.rng.uniform(-.045,.045), length, True)

    def phrase(self, start, line, inst, gain, pan, shift=0):
        for k, notes in enumerate(line):
            tokens = notes.split()
            assert len(tokens) == self.cells, notes
            for i, token in enumerate(tokens):
                if token in ('.','-'):
                    continue
                n = 1
                while i+n < len(tokens) and tokens[i+n]=='-':
                    n += 1
                pitch = int(token)+shift
                length = n*self.step
                if inst in ('lute','psaltery','pizz'):
                    length = None
                else:
                    length = length*.98+.035
                v = gain * (1.08 if i==0 else .91 if n==1 else 1) * (1-.18*(k%4==3))
                self.play(start+k,i,inst,pitch,v,pan,length)

    def pad(self, j, shape, gain, high=False):
        self.play(j,-.15,'tenor',shape[0],gain,-.17,self.bar+.25)
        self.play(j,-.09,'tenor',shape[2],gain*.62,.30,self.bar+.24)
        if high:
            self.play(j,.15,'viol',shape[3],gain*.47,-.47,self.bar+.14)

    def arpeggio(self,j,ch,pattern,v,pan=-.31):
        for p,digit in enumerate(pattern):
            if digit=='.':
                continue
            i = int(digit)
            self.play(j,p,'lute',ch[i],v*(1.13 if p==0 else .77 if p%2 else .91),pan)

    def roll(self,j,cell,ch,v,pan=.28,inst='lute'):
        for i,f in enumerate(ch[1:]):
            self.play(j,cell+.059*i,inst,f,v*(1-.12*i),pan)

    def finish(self,verb,rt,target):
        x = reverb(self.buf, self.rng, verb, rt, .022, True)
        return master(x,target,-3.2,True,36,14300)


def village():
    s = Score('The Cooper and the Lark',72,6,2.)
    a = 'D G6 Bm7 D/A G D/F Em A D G Bm A G D/F A7 D'
    b = 'Bm F#m G D D/F C Em As D G Bm F#m Em A D Ds'
    c = 'G D/F Em Bm G Em7 As A'
    sections = ['D G/D D6 As G D/F Em A',a,c,b,c,'D G Bm A G D/F A7 D','D G/D Ds D6 G D/F Em As']
    j = 0
    for section, seq in enumerate(sections):
        for k,chord in enumerate(seq.split()):
            ch = CHORD[chord]
            v = [.79,.74,.88,.78,.65,.74,.65][section]
            if k%8==7:
                s.roll(j,0,ch,.23)
                s.play(j,3,'lute',ch[2],.13,-.3)
                s.play(j,4,'lute',ch[3],.12,-.3)
            elif section in (2,4):
                s.arpeggio(j,ch,['1.324.','14.3.2','1.243.','1324..'][k%4],.225*v)
            else:
                s.arpeggio(j,ch,['12342.','132.42','1.2343','1243.2','132432','1.324.'][j%6],.24*v)
            if section!=0 or k>=4:
                s.play(j,0,'pizz',ch[0],.224*v,.04)
                if k%4!=3 and section not in (4,6):
                    s.play(j,3,'pizz',ch[2]-12,.138,.06)
            if section in (1,3,5) and (k>=4 or section!=1):
                s.play(j,0,'drum',43,.138,.0)
                s.play(j,3,'tabor',51,.085,.29)
                s.play(j,2,'brush',69,.13,.43)
                if k%4!=3:
                    s.play(j,5,'rattle',68,.113,.39)
                if k%4==2:
                    s.roll(j,3,ch,.082,.41)
            if section in (2,3,4,5) or section==1 and k>7:
                s.pad(j,ch,.118 if section!=4 else .154,k%8 in [4,5,6])
            if section==0 or section==4 or section==6:
                if k%2==0:
                    s.play(j,3,'psaltery',ch[3]+12,.092,.33)
                    s.play(j,5,'psaltery',ch[2]+12,.068,.33)
            if section in (1,3) and k%4==3:
                s.play(j,2,'psaltery',ch[4],.106,.45)
                s.play(j,4,'psaltery',ch[3],.116,.43)
                s.play(j,5,'psaltery',ch[2],.084,.41)
            j += 1
    assert j==72
    s.phrase(1, ['. . . 57 62 -','64 - 66 69 - -','64 - - . . .'],'pipe',.192,.12)
    s.phrase(8,FIELD,'flute',.31,.075)
    s.phrase(16,FIELD[8:],'lute',.131,-.46,-12)
    s.phrase(24,['59 62 67 71 - 69','66 - - 62 . .','64 - 67 71 - 69','66 - 62 59 - .',
                 '55 59 62 67 - 71','67 - 64 62 - 59','57 - 62 - 64 -','61 - . . . .'],'psaltery',.194,.14)
    s.phrase(32,HILL,'pipe',.319,.11)
    s.phrase(48,['59 - - 62 - -','57 - - - . .','55 - - 59 - -','54 - - . . .',
                 '55 - - 62 - -','64 - 59 - - .','62 - - - 57 -','61 - - . . .'],'viol',.194,-.06)
    s.phrase(56,FIELD[8:],'flute',.282,.07)
    s.phrase(64,FIELD[:4],'psaltery',.158,.33,-12)
    return s.finish(.35,1.62,-20.4)


def market():
    s = Score('Road to the Eastern Ford',56,8,2.5)
    a = 'G Em C D G Em Am G Em G C D Em Am D G'
    b = 'C G Am Em C G/B Am D'
    for j,name in enumerate(a.split()+b.split()+a.split()+b.split()+a.split()[:8]):
        ch = CHORD[name]
        quiet = 16<=j<24 or j>=40
        s.arpeggio(j,ch,['1.24.3.2','13.2.432','12.3.2.4','1.2.34..'][j%4],.147 if quiet else .176,-.25)
        if j%4!=3:
            s.roll(j,4,ch,.116 if not quiet else .078,.37,'psaltery')
        s.play(j,0,'pizz',ch[0],.214)
        if not quiet:
            s.play(j,4,'pizz',ch[1],.14)
            for p in [0,4]:
                s.play(j,p,'drum',45,.115 if p==0 else .082,.0)
                s.play(j,p+1,'brush',65,.117,.54)
                s.play(j,p+3,'brush',65,.093,.53)
            for p in [2,6]:
                s.play(j,p,'tabor',55,.084,.24)
                s.play(j,p+.04,'rattle',68,.108,.39)
        if 8<=j<20 or 28<=j<48:
            s.pad(j,ch,.113,32<=j<40)
        if j%4==3 and j<48:
            for k in range(3):
                s.play(j,5+k,'psaltery',ch[4-k],.1,.27)
    s.phrase(0,MARKET[:8],'psaltery',.198,.15)
    s.phrase(8,MARKET[8:],'pipe',.32,.11)
    mid = ['64 - 67 72 - - 71 69','67 - 62 59 - - . .','60 - 64 69 - - 67 64','59 - - - . . . .',
           '60 64 67 - 72 71 69 -','67 - 62 59 - - . .','57 - 60 - 64 - 67 69','66 - - - - - . .']
    s.phrase(16,mid,'viol',.207,-.05)
    s.phrase(24,MARKET,'flute',.315,.06)
    s.phrase(32,MARKET[8:],'psaltery',.108,.44,-12)
    s.phrase(40,mid,'lute',.23,.18)
    s.phrase(48,MARKET[:8],'pipe',.24,.12,-12)
    return s.finish(.33,1.58,-20.5)



def title():
    s = Score('Twilight Citadel',32,8,3.)
    a = 'Dm F Bb C Gm Dm/A A0 Dm'
    b = 'Bb F/A C Gm Bb Gm As A'
    c = 'G D/F Em Bm G D/A As D'
    for j,name in enumerate((a+' '+b+' '+a+' '+c).split()):
        ch = CHORD[name]
        s.pad(j,ch,.276 if 8<=j<24 else .192,j%8 not in (0,7))
        if j<8 or j>=24:
            s.arpeggio(j,ch,['1.2.43.2','1.3..42.','12.4.3.2','1..2.4..'][j%4],.146)
        if j%4==0:
            s.play(j,0,'tower',50 if j in (0,16) else ch[1],.107,-.26,6.1)
        if 8<=j<24:
            for beat in [0,3,4,6]:
                s.play(j,beat,'marc',ch[0]+12,.165 if beat==0 else .097,.21,.53)
            s.play(j,0,'drum',36,.273)
            if j%4<3:
                s.play(j,4,'drum',43,.109,-.21)
                s.play(j,6,'drum',46,.107,.29)
            if j%2==0:
                s.roll(j,.1,ch,.133,.48,'psaltery')
        if j in [7,15,23,31]:
            for i in range(3):
                s.play(j,i+4,'chime',ch[2+i]+12,.044,.35)
    s.phrase(0,WATCH,'pipe',.252,.04)
    s.phrase(0,WATCH[:4],'psaltery',.105,.28)
    s.phrase(8,['58 - - 65 - 64 62 -','60 - - - 57 - 60 -','64 - 67 - 64 - 60 -','62 - - - . . . .',
                '58 - 62 65 - - 69 -','67 - - 65 - 62 - -','64 - 62 - 57 - 62 -','61 - - - - . . .'],'viol',.305,.10)
    s.phrase(16,WATCH,'horn',.322,.01,-12)
    s.phrase(16,WATCH,'viol',.184,.37)
    s.phrase(24,['59 - 62 - 67 - 66 -','64 62 - - - . . .','59 - - 64 - 62 - -','57 - - - . . . .',
                 '55 - 62 - 67 - 66 -','64 - - 62 - 57 - -','62 - 64 - - . . .','62 - - - - . . .'],'lute',.246,-.12)
    return s.finish(.54,2.85,-20.2)


def night():
    s = Score('Lanterns on the Wall',40,6,3.25)
    a = 'Dm F Gm C Dm Bb Am0 D5'
    b = 'Gm Bb F/A Cs Gm Dm/A A0 Dm'
    c = 'Bb/D Gm/D Dm D5 F/D Bb/D Am0 D5'
    for j,name in enumerate((c+' '+a+' '+b+' '+a+' '+c).split()):
        ch = CHORD[name]
        s.pad(j,ch,.168 if j%8<6 else .126,15<=j<31)
        if j%8 not in (2,6):
            s.play(j,.08,'lute',ch[1],.149,-.26)
            s.play(j,2,'lute',ch[2],.096,-.25)
            if j%3!=2:
                s.play(j,3.5,'psaltery',ch[4],.065,.39)
        if j%8 in (0,5):
            s.play(j,3,'chime',ch[3]+12,.035,.46,4.19)
        if 16<=j<24:
            s.play(j,0,'drum',38,.064,0)
            s.play(j,4,'brush',61,.092,.41)
            s.play(j,2,'pizz',ch[0]+12,.115,-.32)
        if j%8==7:
            s.roll(j,.1,ch,.077,.41,'psaltery')
    s.phrase(3,['. . 62 - 69 -','65 - - 64 - .','62 - - - . .'],'tenor',.116,.19)
    s.phrase(8,NIGHT,'pipe',.183,.08)
    s.phrase(16,['55 - - 62 - -','58 - 60 62 - .','57 - - - - .','60 - - 55 - .',
                 '55 - 57 58 - -','57 - 53 - 50 -','52 - - - . .','50 - - - . .'],'viol',.153,.08)
    s.phrase(24,NIGHT,'psaltery',.116,.11,12)
    s.phrase(32,NIGHT[:4],'tenor',.121,-.32)
    return s.finish(.63,3.39,-22.1)


def dungeon():
    s = Score('The Drowned Archive',32,10,3.95)
    a = 'D5 Eb/D Dm Gm/D Bb/D D5 Eb/D D5'
    b = 'Gm Bb Dm/A Eb Gm/D Dm Eb/D D5'
    for j,name in enumerate((a+' '+b+' '+b+' '+a).split()):
        ch = CHORD[name]
        s.play(j,-.31,'tenor',ch[0],.149,-.12,s.bar+.66)
        s.play(j,.25,'tenor',ch[2],.082,.29,s.bar+.16)
        if j%3!=2:
            s.play(j,1,'pizz',ch[1],.142,-.41)
            s.play(j,6,'pizz',ch[2],.085,-.40)
        if j%4 in (1,3):
            s.play(j,4,'chime',ch[4],.041,.48,4.73)
            s.play(j,7,'psaltery',ch[3],.066,.29)
        if 8<=j<24:
            s.play(j,0,'drum',35,.121)
            s.play(j,6,'drum',40,.059,.32)
            s.play(j,8,'brush',59,.108,-.33)
            if j%2==0:
                s.play(j,3,'viol',ch[3],.06,-.36,2.74)
                s.play(j,1,'vowel',ch[2],.053,.46,4.97)
        if j in [3,11,15,23,29]:
            s.play(j,1,'tower',ch[1]-12,.069,-.31,5.2)
    s.phrase(4,['. . 62 - - 63 - - - .','62 - - - . . . . . .',
                '. . 57 - - 58 - - 55 -','50 - - - - . . . . .'],'pipe',.092,.27)
    s.phrase(12,['55 - - - . . . 50 - -','53 - 57 - - - - . . .',
                 '58 - - - 55 - - 51 - -','50 - - - - - . . . .'],'viol',.112,-.04)
    s.phrase(19,['. . 63 - - 62 - - . .','58 - - - - . . . . .',
                 '57 - - - 53 - - . . .','51 - - - 58 - 55 - - .','50 - - - - - . . . .'],'pipe',.107,.04)
    return s.finish(.82,4.6,-22)



def battle():
    s = Score('The Western Approach',64,8,2.)
    a = 'Dm Dm Bb C F Gm A0 D5'
    b = 'Gm Bb Dm/A C Bb Gm As A'
    c = 'D5 Eb/D Dm Bb/D Gm/D Bb/D Eb/D Dm'
    seq = (a+' '+b+' '+a+' '+c+' '+b+' '+c+' '+a+' '+b).split()
    for j,name in enumerate(seq):
        ch = CHORD[name]
        sec = j//8
        v = [1,.86,.98,.63,.88,1.03,1.15,.8][sec]
        s.pad(j,ch,.186*v,sec in (1,2,6))
        pattern = ['011.2011','0.1201.1','012.13.2','0.11.2.1'][j%4]
        if sec==3:
            pattern = '0..1..2.'
        for i,slot in enumerate(pattern):
            if slot=='.':
                continue
            accent = i in [0,3,4,6]
            pitch = ch[int(slot)]
            s.play(j,i,'marc',pitch,v*(.273 if accent else .179),-.21,.337 if accent else .218)
            if sec in (2,5,6) or (sec==0 and j%4==2):
                s.play(j,i+.038,'marc',pitch+12,.142 if accent else .102,.38,.244)
        if sec in (0,2,4,6):
            s.roll(j,0,ch,.091,.31,'psaltery')
            s.roll(j,4,ch,.072,.31)
        accents = [[0,3,4,6],[0,2,5,6],[0,1.5,3,4,6.5],[0,3,6]][j%4]
        if sec==3:
            accents = [0,5]
        for idx,p in enumerate(accents):
            s.play(j,p,'drum',35 if not idx else 39,v*(.564 if not idx else .348))
            s.play(j,p+.049,'tabor',44 if not idx else 48,.206*v,.23)
        if sec!=3:
            for p in (2,6):
                s.play(j,p-.02,'tabor',52,.175*v,-.36)
                s.play(j,p,'rattle',67,.161*v,.56)
            if j%4==3:
                for p in (5.5,6.0,6.5,7.5):
                    s.play(j,p,'tabor',49,.23*v,.36 if p%1 else -.28)
        if sec in (1,4,5):
            s.play(j,0,'horn',ch[1],.157,-.27,1.39)
            if j%4 in (1,2):
                s.play(j,4,'horn',ch[2],.131,.31,.82)
    s.phrase(4,WAR[4:],'horn',.236,-.14)
    s.phrase(8,WATCH,'viol',.235,.11)
    s.phrase(16,WAR,'horn_ff',.29,.023)
    s.phrase(24,NIGHT_4,'tenor',.23,-.16)
    s.phrase(32,WATCH,'viol',.26,-.17)
    s.phrase(40,NIGHT_4,'horn',.247,.04)
    s.phrase(48,WAR,'horn_ff',.291,-.06)
    s.phrase(48,WAR,'viol',.162,.27,12)
    s.phrase(56,WATCH,'marc',.18,.16,-12)
    return s.finish(.43,2.26,-19.8)


NIGHT_4 = ['50 - - - . 57 - 55','51 - 55 - 58 - . .','57 - - 53 50 - . .','46 - 53 - 58 57 53 -',
           '55 - - - 58 - 62 -','58 - 57 - 53 - . .','51 - 55 - 58 - 55 -','50 - - - . . . .']


def boss():
    s = Score('Debt of the Dead',48,12,2.)
    a = 'D5 Eb/D Dm D5 Bb Gm Eb A0'
    b = 'Gm/D F/D Eb/D D5 Gm/D Bb/D Eb/D Dm'
    c = 'Bb C Dm Dm/A Eb Gm As A'
    for j,name in enumerate((a+' '+b+' '+c+' '+b+' '+a+' '+c).split()):
        ch = CHORD[name]
        sec = j//8
        v = [1.11,1.0,.83,.70,1.14,1.0][sec]
        s.pad(j,ch,.24*v,sec!=3)
        if j%4 in (0,2):
            s.play(j,0,'tower',ch[1],.226,-.32,3.51)
            s.play(j,.12,'vowel',ch[2],.24,.36,4.27)
            s.play(j,-.07,'vowel',ch[1]+12,.154,-.39,3.88)
        if sec in (1,3,4):
            s.play(j,0,'horn',ch[0]+12,.175,-.23,1.82)
            s.play(j,0,'viol',ch[3],.139,.16,1.8)
        for i in range(12):
            if sec==3 and i%3!=0:
                continue
            n = [0,1,1,2,1,1,0,1,3,2,1,1][i]
            accented = i in (0,3,6,9)
            s.play(j,i,'marc',ch[n],v*(.284 if accented else .141),-.29,.28 if accented else .137)
            if accented or sec==4 and i%2==0:
                s.play(j,i+.09,'marc',ch[n]+12,.145*v,.33,.244)
        accents = [[0,3,5,6,9,10],[0,2,6,8,9],[0,3,6,7,9,11],[0,4,8,10]][j%4]
        if sec==3:
            accents = [0,6,10]
        for i,p in enumerate(accents):
            s.play(j,p,'drum',[34,42,38,46][i%4],v*(.59 if i==0 else .383))
            s.play(j,p+.06,'tabor',46,.233*v,-.31 if i%2 else .31)
            if i==0 or p==6:
                s.play(j,p+.051,'drum',40,.381*v,.08)
                s.play(j,p+.1,'rattle',65,.177,-.45)
        if j%4==3 and sec!=3:
            for p in (7,8,9,10,11):
                s.play(j,p,'tabor',51,.202*v,.27)
        if sec not in (2,3):
            s.play(j,0,'horn_ff',ch[1],.224,-.06,.686)
            s.play(j,6,'horn_ff',ch[2],.193,.19,.43)
    lament = ['50 - - 57 - - 55 - - 53 - -','51 - - - - - 55 - 58 - - -',
              '57 - - - - - 53 - - 50 - -','45 - - - - . . . . 45 50 53',
              '58 - - 57 - - 53 - 50 - - -','55 - - 58 - - 62 - - - - -',
              '63 - - 62 - - 58 - - 55 - -','57 - - - - - 52 - - . . .']
    s.phrase(0,lament,'viol',.197,.22,12)
    s.phrase(8,lament,'horn',.22,.11)
    s.phrase(16,lament,'viol',.234,-.1,12)
    s.phrase(24,lament,'pipe',.201,.09)
    s.phrase(32,lament,'horn_ff',.249,.2)
    s.phrase(40,lament,'viol',.243,-.11,12)
    return s.finish(.49,2.49,-19.8)


CUES = {'bgm_day':village, 'bgm_day_road':market, 'bgm_night_calm':night,
        'bgm_night_wave':battle, 'bgm_boss':boss, 'bgm_title':title, 'bgm_dungeon':dungeon}
