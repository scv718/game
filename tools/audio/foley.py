"""Close sounds for town, orders, weapons, creatures, and distant signals."""
import numpy as np

from acoustics import air, gate, phase, sin, slide, time
from materials import Scene


def desk(sid,key):
    times = {'ui_hover':.086,'ui_click':.166,'ui_open':.467,'ui_close':.344,
             'ui_command':.33,'ui_select_unit':.336,'ui_coin':.476,'ui_save':.78,
             'ui_confirm':.703,'ui_time_speed':.24,'ui_error':.334,'hire_worker':.835}
    a = Scene(key,times[sid],.066,.29,110)
    if sid=='ui_click':
        a.hit(0,'wood',a.u(345,402),.66,life=.41)
        a.hit(.016,'bone',962,.23,life=.52)
        a.dust(.002,840,4400,.14,.014)
        a.thud(0,188,.49,.019)
    elif sid=='ui_hover':
        a.hit(0,'wood',685,.33,life=.32)
        a.dust(.002,480,2600,.18,.008)
    elif sid=='ui_error':
        a.hit(.001,'oak',187,.71,life=.47)
        a.hit(.103,'oak',139,.9,life=.46)
        a.hit(.11,'wood',286,.46,life=.51)
        a.dust(.065,350,1460,.098,.062)
    elif sid=='ui_confirm':
        a.hit(0,'wood',310,.75,life=.71)
        a.note(.009,'lute',69,.72)
        a.note(.085,'psaltery',74,.52)
        a.hit(.098,'bronze',1760,.11,life=.59)
    elif sid in ('ui_open','ui_close','ui_save'):
        opening = sid=='ui_open'
        a.swish(0,.258 if opening else .18,.192,low=660,high=7740,space=.42 if opening else -.37)
        a.crack(.023,.214,.068)
        a.dust(.047,1450,6410,.087,.085,rough=.68)
        at = .026 if opening else .142
        a.hit(at,'wood',327 if opening else 235,.67,life=.61)
        a.hit(at+.021,'bone',788,.31,life=.62)
        if sid=='ui_save':
            a.thud(.156,160,.66,.031)
            a.note(.253,'lute',62,.28)
            a.note(.322,'psaltery',69,.3)
    elif sid=='ui_coin':
        for p,f,v in [(0,1571,.47),(.032,2105,.46),(.087,1810,.27),(.135,2074,.19)]:
            a.hit(p,'bronze',f,v,a.u(-.21,.21),.81)
        a.hit(.007,'wood',414,.49,life=.55)
    elif sid=='ui_command':
        a.hit(0,'oak',221,.77,life=.5)
        a.hit(.037,'iron',651,.36,life=.366)
        a.dust(.019,1070,7420,.115,.037,rough=.3)
    elif sid=='ui_select_unit':
        a.dust(0,650,4600,.137,.049,rise=.018,rough=.4)
        a.hit(.025,'wood',a.u(328,453),.73,life=.62)
        a.grains(.03,.072,4,'bronze',(876,1424),.25,width=.13,life=.43)
    elif sid=='ui_time_speed':
        a.hit(.002,'bone',753,.74,life=.68)
        a.hit(.045,'wood',509,.68,life=.69)
        a.hit(.048,'iron',1040,.2,life=.28)
    elif sid=='hire_worker':
        a.swish(.003,.272,.157,low=570)
        a.hit(.128,'wood',273,.67)
        a.chord(.16,[62,66,69],'lute',.52)
    return a.finish(-22.7,-5.5)


def village(sid,key):
    times = {'work_chop':.55,'work_mine':.66,'work_farm':.739,'work_tree_fall':2.17,'resource_drop':.61,
             'build_place':.891,'building_collapse':2.43,'gate_breach':2.67,'gate_open':1.7,'gate_close':1.51,
             'hit_wall':.61,'hit_gate':.79,'hit_palisade':.52,'building_hit':.72,'torch_snuff':.83,
             'food_shortage':1.74,'hire_merc':1.28,'expedition_depart':1.86,'expedition_return':1.79,
             'potion_drink':.825,'event_scout_return':1.26}
    a = Scene(key,times[sid],.184,.87,47)
    if sid=='work_chop':
        a.hit(.002,'wood',a.u(189,240),.57,life=.62)
        a.hit(.009,'oak',135,.46,life=.56)
        a.thud(.003,103,.93,.067)
        a.dust(.002,243,1410,.34,.041)
        a.dust(.016,1075,4330,.137,.033)
        a.crack(.001,.19,.40)
        a.grains(.06,.222,8,'bone',(650,1370),.122)
    elif sid=='work_mine':
        a.hit(.001,'stone',384,.91)
        a.hit(.003,'iron',a.u(672,792),.43,life=.62)
        a.thud(.001,142,.47,.059)
        a.grains(.019,.291,12,'stone',(401,1770),.265)
        a.dust(.016,490,5800,.149,.056)
    elif sid=='work_farm':
        a.swish(0,.32,.12,low=680)
        a.thud(.119,154,.425,.061)
        a.hit(.133,'wood',395,.259,life=.73)
        a.dust(.1,580,3900,.164,.134,rough=.67)
        a.crack(.116,.27,.111)
    elif sid=='resource_drop':
        a.thud(0,96,.84,.087)
        a.hit(.005,'oak',204,.69,life=.64)
        a.grains(.003,.227,7,'wood',(226,479),.46,life=.73)
        a.dust(.054,430,3800,.197,.082,rough=.51)
    elif sid=='work_tree_fall':
        a.rub(0,.68,147,.69)
        a.crack(.012,.71,.32)
        a.swish(.173,1.15,.228,low=260,high=4510,peak=.59,space=.55)
        a.dust(.37,1800,4900,.11,.27,rise=.246,rough=.65)
        a.thud(.908,66,1.37,.174)
        a.hit(.921,'oak',148,.84)
        a.crack(.913,.56,.25)
        a.grains(.91,.44,19,'wood',(143,417),.43,life=.82)
    elif sid=='build_place':
        a.thud(.003,96,.66,.082)
        a.hit(.001,'oak',183,.88,life=.84)
        a.hit(.167,'wood',274,.96)
        a.grains(.005,.239,7,'wood',(291,578),.221,life=.66)
        a.note(.183,'lute',62,.49)
        a.note(.255,'psaltery',69,.384)
        a.hit(.183,'iron',589,.169,life=.51)
    elif sid in ('building_collapse','gate_breach'):
        breach = sid=='gate_breach'
        a.wet,a.rt=.38,1.68
        a.thud(.006,64,1.55,.244)
        a.dust(.006,62,520,.42,.412,rough=.35)
        a.crack(.002,.89,.45)
        a.rub(.02,.54,86,.42)
        a.grains(.007,.59,28,'oak' if breach else 'stone',(125,465),.829,width=.65,life=.86)
        if breach:
            a.hit(.009,'iron',221,.623,life=1.62)
            a.hit(.392,'iron',311,.446,life=1.23)
            a.grains(.242,.82,17,'iron',(508,1064),.36,life=.51)
        a.thud(.61,51,1.26,.23)
        a.grains(.64,1.15,46,'stone',(188,992),.547,width=.72,life=.85)
        a.dust(.48,410,5900,.211,.347,rough=.42)
    elif sid in ('gate_open','gate_close'):
        opening = sid=='gate_open'
        a.hit(.002,'iron',294,.61,life=.68)
        a.hit(.052,'oak',129,.66)
        a.rub(.083,.91 if opening else .72,155 if opening else 125,.41)
        a.dust(.1,71,391,.27,.32,rough=.23)
        a.grains(.126,.71,21,'iron',(551,1257),.186,life=.37,scatter=1)
        at = .935 if opening else .745
        a.thud(at,78,.73 if opening else 1.37,.108)
        a.hit(at+.006,'oak',134,.8)
        a.hit(at+.072,'iron',346,.339,life=.63)
    elif sid in ('hit_wall','hit_gate','hit_palisade','building_hit'):
        a.thud(.002,a.u(80,119),.91)
        if sid=='hit_wall':
            a.hit(.001,'stone',291,.97)
            a.grains(.013,.33,13,'stone',(440,1570),.365)
        else:
            a.hit(.001,'oak',a.u(135,186),.871,life=1.19 if sid=='hit_gate' else .79)
            a.crack(.003,.216,.263)
            a.grains(.021,.28,8,'wood',(165,427),.327,life=.67)
            if sid=='hit_gate':
                a.hit(.021,'iron',266,.58)
                a.rub(.013,.263,104,.31)
            if sid=='building_hit':
                a.grains(.036,.308,7,'stone',(224,861),.436)
                a.dust(0,180,660,.28,.099)
    elif sid=='torch_snuff':
        a.swish(.001,.349,.156,low=396,high=5000)
        a.dust(.1,2300,8120,.133,.133,rough=.46)
        a.crack(.016,.351,.18)
    elif sid=='potion_drink':
        a.hit(.001,'glass',1396,.31,life=.37)
        a.thud(.063,246,.73,.029)
        a.drops(.09,.19,10,.23,274)
        for p in [.185,.344]:
            a.drops(p,.07,4,.44,156)
            a.thud(p+.06,157,.36,.025)
            a.dust(p,220,1230,.087,.049)
    elif sid=='food_shortage':
        a.hit(.002,'oak',163,.63)
        a.note(.034,'tower',57,.29,-.12,1.68)
        a.note(.349,'lute',53,.5,.08)
        a.note(.53,'lute',50,.44,.08)
    elif sid=='hire_merc':
        a.grains(0,.161,6,'bronze',(1122,2169),.3,life=.72)
        a.hit(.007,'wood',338,.81)
        a.swish(.062,.305,.15,low=715,high=8200)
        a.hit(.221,'edge',781,.36)
        a.chord(.207,[50,57,62],'lute',.56)
        a.note(.276,'horn',57,.39,.06,.662)
    else:
        returned = sid=='expedition_return'
        scout = sid=='event_scout_return'
        a.swish(0,.304,.14,low=580)
        a.grains(.015,.238,9,'bronze',(670,1500),.232,life=.49)
        a.chord(.073,[62,67,69] if scout else ([69,66,62] if returned else [50,57,62]),
                'psaltery' if scout else 'lute',.461,.119)
        if not scout:
            for j,p in enumerate([.016,.19,.41,.565]):
                a.thud(p,103,.418-.047*j,.054)
                a.hit(p+.002,'wood',218,.27,life=.81)
            a.note(.241,'pipe' if returned else 'horn',62 if returned else 57,.331,.19,.94)
    return a.finish(-19.3,-3.8)



def bow(a,at,g,pan,heavy=False):
    f = a.u(75,99) if heavy else a.u(225,267)
    t = time(.43 if not heavy else .68)
    p = slide(t,1.27*f,f,.013)
    x = (sin(p)+.63*sin(2.016*p)+.38*sin(3.06*p)+.225*sin(5.031*p))
    x *= np.exp(-t/(.038 if not heavy else .091))
    x += .29*air(a.r,t,1840,9100)*np.exp(-t/.013)
    a.put(at,x*gate(t,.0004,.06),.36*g,pan)
    a.dust(at,931,5274,.146*g,.034,pan,.0005,.14)
    a.hit(at+.004,'wood',f*1.39,.43*g,pan,.83)
    a.swish(at+.015,.268 if heavy else .178,.31*g,pan,839,8112,.28,.28)
    if heavy:
        a.hit(at+.002,'iron',286,.43*g,pan,.64)
        a.thud(at+.007,73,1.29*g,.153)


def combat(sid,key):
    times = {'merc_sword_swing':.48,'merc_dagger':.37,'merc_spear_thrust':.48,'merc_hammer_swing':.72,
             'merc_bow_shot':.499,'enemy_arrow':.467,'musket_shot':1.07,'ballista_shot':1.102,
             'hit_flesh':.342,'hit_armor':.529,'merc_hurt':.482,'soldier_death':.839,'merc_death':3.17,
             'enemy_death_small':.612,'enemy_death_big':1.226,'skill_arrow_volley':1.23,
             'skill_blade_wave':.843,'skill_execute':1.223,'skill_knight_smash':1.45,'skill_shield':.779,
             'skill_axe':.993,'skill_dagger':.663}
    a = Scene(key,times[sid],.178,.86,52)
    if sid in ('merc_sword_swing','merc_dagger','merc_spear_thrust','merc_hammer_swing'):
        d,base,f,mat = {'merc_sword_swing':(.237,324,1115,'edge'),'merc_dagger':(.141,617,1519,'edge'),
                        'merc_spear_thrust':(.177,408,667,'iron'),'merc_hammer_swing':(.317,157,331,'iron')}[sid]
        d *= a.u(.87,1.09)
        a.swish(0,d,.49,low=base,peak=.417)
        a.swish(.012,d*.91,.183,low=base*1.8,high=8180,peak=.54)
        a.hit(d*.36,mat,f,.194,life=.48)
        if sid=='merc_hammer_swing':
            a.thud(.154,83,.741,.088)
            a.hit(.158,'oak',128,.421)
        if sid=='merc_spear_thrust':
            a.hit(.051,'wood',382,.33,life=.69)
    elif sid in ('merc_bow_shot','ballista_shot','enemy_arrow'):
        if sid=='enemy_arrow':
            a.swish(.002,.179,.181,low=1100,high=8100,peak=.71,space=-.37)
            a.hit(.055,'bone',654,.18)
            a.scale *= 1.18
        bow(a,.011 if sid=='enemy_arrow' else .002,1,0,sid=='ballista_shot')
    elif sid=='skill_arrow_volley':
        for i in range(6):
            bow(a,.04*i+a.u(.001,.017),a.u(.54,.76),a.u(-.41,.41))
        a.grains(.251,.422,12,'wood',(150,428),.283,life=.65)
        a.swish(0,.584,.28,low=1540,high=6000,peak=.61)
    elif sid=='musket_shot':
        a.hit(.001,'iron',719,.411,life=.39)
        a.thud(.018,81,1.36,.128)
        a.dust(.016,540,10100,.699,.028)
        a.dust(.017,140,827,.767,.078,rough=.39)
        a.crack(.018,.173,.31)
        for p,pan in [(.105,-.43),(.141,.56),(.228,-.3)]:
            a.dust(p,156,1292,.167,.071,pan,.013)
        a.wet,a.rt=.36,1.51
    elif sid in ('hit_flesh','hit_armor','merc_hurt'):
        a.thud(.002,a.u(96,138),.962,.054)
        a.dust(.001,485,2563,.306,.027)
        a.dust(.006,170,607,.381,.056)
        if sid=='hit_armor':
            a.hit(.001,'iron',a.u(464,716),.897,life=.64)
            a.hit(.013,'edge',1250,.245,life=.542)
            a.grains(.029,.11,6,'bronze',(650,2063),.218,life=.41)
        elif sid=='merc_hurt':
            a.hit(.002,'oak',167,.425,life=.61)
            a.grains(.018,.122,7,'iron',(530,890),.321,life=.45)
            a.dust(.019,460,1990,.171,.064,rise=.012)
        else:
            a.crack(.003,.087,.24)
            a.grains(.003,.037,7,'bone',(177,761),.209,life=.51)
    elif sid in ('soldier_death','enemy_death_small','enemy_death_big'):
        soldier = sid=='soldier_death'
        big = sid=='enemy_death_big'
        a.thud(.005,91 if not big else 67,.981,.118)
        a.dust(.001,257,1087,.311,.116)
        if not soldier:
            a.voice(.001,.72 if big else .317,81 if big else a.u(128,181),
                    52 if big else 85,.193,'troll' if big else 'growl')
            a.crack(.086,.171,.215)
        t = .399 if big else .216
        a.thud(t,63 if big else 98,1.117 if big else .678,.101)
        a.dust(t,210,3652,.204,.079)
        a.grains(t,.265,8,'iron' if soldier else 'bone',(273,852),.396,life=.47)
    elif sid=='merc_death':
        a.wet,a.rt=.49,2.42
        a.thud(.006,69,.86,.162)
        a.hit(.011,'iron',312,.429)
        a.grains(.017,.351,10,'iron',(461,903),.18)
        a.note(.041,'belfry',50,1,0,3.07)
        a.note(.311,'tenor',45,.47,-.29,2.06)
        a.note(.323,'tenor',53,.311,.29,1.79)
        a.swish(.084,.95,.091,low=244,peak=.29)
    elif sid in ('skill_blade_wave','skill_execute','skill_dagger'):
        twin = sid=='skill_dagger'
        execute = sid=='skill_execute'
        a.swish(.001,.23 if twin else .37,.496,low=370,high=8200,space=.62)
        a.hit(.07 if twin else .131,'edge',a.u(814,1241),.56,life=.87)
        if twin:
            a.swish(.111,.208,.482,low=690,high=9174,space=-.53)
            a.hit(.204,'edge',1411,.44,life=.56)
        else:
            a.swish(.053,.412,.237,low=171,high=3515,peak=.29)
            a.thud(.178,77,.92,.094)
            a.dust(.127,743,7990,.124,.098)
        if execute:
            a.hit(.217,'iron',318,.598,life=1.18)
            a.crack(.229,.231,.24)
            a.thud(.226,51,1.2,.173)
            a.wet,a.rt=.341,1.194
    elif sid in ('skill_knight_smash','skill_shield','skill_axe'):
        shield = sid=='skill_shield'
        p = .145 if shield else .237
        a.swish(0,p*1.54,.39,low=225)
        a.thud(p,85 if shield else 59,1.36,.119 if shield else .211)
        a.hit(p,'iron',396 if shield else 260,.817,life=.89)
        a.hit(p+.01,'oak',134,.871,life=1.22)
        a.dust(p+.009,170,1360,.27,.13)
        if sid=='skill_axe':
            a.hit(p-.02,'edge',674,.563)
            a.crack(p,.29,.415)
        if not shield:
            a.grains(p,.47,14,'stone',(171,775),.459,life=.96)
            a.wet,a.rt=.313,1.156
    return a.finish(-19.4,-3.6)



def magic(sid,key):
    times = {'merc_magic_cast':.664,'skill_fireball':1.12,'skill_fire_wall':2.04,
             'skill_lightning':.942,'skill_storm':1.78,'skill_ice':1.23,'skill_frost_field':1.84,
             'skill_water':.974,'skill_tide':1.73,'skill_earth':1.32,'skill_wind':1.26,
             'skill_void':1.32,'skill_void_collapse':2.293,'skill_knight_undying':2.28,
             'skill_arcane_mark':1.159,'skill_shadow_decoy':1.51,'enemy_gaze':.893}
    a = Scene(key,times[sid],.31,1.15,45)
    if sid=='merc_magic_cast':
        a.swish(.001,.299,.257,low=788,high=7150,peak=.35)
        a.swish(.023,.241,.28,low=243,high=1711,peak=.31)
        a.hit(.054,'glass',a.u(808,946),.31,life=.59)
        a.thud(.081,161,.39,.057)
        a.grains(.057,.136,7,'glass',(1459,3220),.09,life=.19)
    elif sid in ('skill_fireball','skill_fire_wall'):
        wall = sid=='skill_fire_wall'
        a.swish(0,.433,.443,low=168,high=3624,peak=.32,space=.42)
        a.thud(.112,78,1.073,.16)
        a.dust(.113,106,997,.448,.219,rough=.38)
        a.dust(.134,711,4025,.193,.164,rough=.58)
        a.crack(.094,.63,.274)
        if wall:
            for p,pan in [(.19,-.51),(.409,.55),(.745,-.18)]:
                a.crack(p,.654,.334,pan)
                a.dust(p,176,1460,.279,.265,pan,.112,.43)
    elif sid in ('skill_lightning','skill_storm'):
        storm = sid=='skill_storm'
        a.swish(0,.127,.172,low=1725,high=9146)
        p = .051
        for _ in range(4 if storm else 2):
            pan = a.u(-.39,.39)
            a.crack(p,.149,.68,pan)
            a.dust(p,1200,12013,.502,.034,pan)
            a.dust(p,165,1676,.373,.055,pan)
            a.thud(p+.009,69,.69,.115)
            t = time(.184)
            carrier = phase(113+air(a.r,t,104,701)*1794)
            x = np.tanh(sin(carrier)*2.9)*gate(t,.001,.076)
            x *= (.5+.5*sin(t*72+.15*sin(t*16)))**1.7
            a.put(p,x,.48,pan)
            a.dust(p+.009,2160,5820,.118,.107,pan,rough=.79)
            p += a.u(.108,.224)
        if storm:
            a.dust(.31,54,386,.473,.376,rough=.61)
            a.thud(.629,48,1.09,.267)
            a.wet,a.rt=.44,1.97
    elif sid in ('skill_ice','skill_frost_field'):
        field = sid=='skill_frost_field'
        p = .21 if field else .09
        a.swish(0,p*1.58,.318,low=1404,high=7720,peak=.49)
        a.thud(p,99,.79,.114)
        a.dust(p,2640,11880,.26,.063)
        a.dust(p,686,6837,.173,.195,rough=.54)
        for i,f in enumerate([1174.66,1760,2217.46,2637.02]):
            a.hit(p+.028*i,'glass',f,.36-i*.055,a.u(-.42,.42),.85)
        a.grains(p,.63,28,'glass',(1670,4560),.207,width=.79,life=.218)
        if field:
            for i in range(3):
                t = p+.149*(i+1)
                a.crack(t,.102,.23,i*.44-.44)
                a.hit(t,'glass',578+291*i,.36,i*.53-.53)
                a.thud(t,111,.552,.087)
    elif sid in ('skill_water','skill_tide'):
        tide = sid=='skill_tide'
        a.swish(0,.46,.271,low=365,high=4270,peak=.39)
        a.dust(.12,591,6941,.18,.13,rough=.61)
        a.thud(.129,103,.74,.089)
        a.drops(.072,.523,139,.216,506)
        a.drops(.13,.287,52,.27,205)
        a.dust(.161,1770,8970,.213,.176,rough=.509)
        if tide:
            a.swish(.22,.76,.36,low=138,high=3380,peak=.39,space=.65)
            a.dust(.31,560,6734,.238,.254,rough=.35)
            a.drops(.396,.689,93,.192,523)
            a.thud(.454,57,.78,.217)
    elif sid=='skill_earth':
        a.thud(.003,55,1.34,.251)
        a.dust(.006,76,396,.427,.23,rough=.48)
        a.crack(.005,.38,.421)
        a.grains(.001,.74,47,'stone',(159,830),.728,width=.59,life=.96)
        a.thud(.19,91,.71,.163)
    elif sid=='skill_wind':
        for pos,d,pan in [(0,.55,-.26),(.127,.64,.23),(.349,.721,-.16)]:
            a.swish(pos,d,.283,low=385,high=5891,peak=.364,space=.53)
            a.dust(pos,738,970,.089,.132,pan,.115)
    elif sid in ('skill_void','skill_void_collapse','skill_shadow_decoy','enemy_gaze'):
        big = sid=='skill_void_collapse'
        shade = sid=='skill_shadow_decoy'
        p = .941 if big else (.121 if shade else .267)
        a.swish(.001,p+.161,.291,low=186,high=3740,peak=.57,space=-.54)
        for pan in [-.46,.46]:
            a.voice(.003,p+.198,124 if not shade else 210,227,.076,'ghost',pan)
            a.dust(p,150,456,.24,.122,pan,rough=.473)
        t = time(.801 if not big else 1.242)
        sub = sin(slide(t,154,54,.103))+.39*sin(slide(t,236,80,.16))
        a.put(p,sub*gate(t,.013,.311)*np.exp(-t/.187),.672)
        if shade:
            a.swish(.139,.39,.269,low=1632,high=8140,peak=.63,space=.74)
            a.voice(.234,.84,317,147,.111,'ghost',.22)
        if big:
            a.wet,a.rt=.57,1.93
            a.thud(p,49,1.57,.214)
            a.hit(p,'iron',151,.456,life=1.39)
            a.crack(p,.315,.365)
            a.grains(p,.54,23,'glass',(604,2110),.21,life=.32)
        if sid=='enemy_gaze':
            a.hit(.127,'glass',531,.331)
            a.hit(.145,'glass',706,.282)
    elif sid=='skill_knight_undying':
        a.thud(.019,59,.93,.186)
        a.hit(.016,'iron',193,.569,life=1.74)
        a.note(.083,'tower',57,.621,0,2.172)
        a.note(.128,'vowel',62,.49,.23,1.768)
        a.swish(.012,.607,.195,low=473)
    elif sid=='skill_arcane_mark':
        a.hit(.019,'iron',614,.526)
        a.swish(.011,.293,.235,low=683,high=7176)
        a.thud(.096,93,.851,.106)
        a.chord(.098,[81,88,93],'chime',.303,.041)
        a.grains(.135,.366,11,'bronze',(844,2162),.114)
    return a.finish(-19.9,-3.9)



def creatures(sid,key):
    times = {'troll_roar':2.865,'wolf_howl':2.71,'goblin_shout':.984,'slime_squish':.567,
             'spider_hiss':.708,'skeleton_rattle':.592,'ghoul_moan':.97,'enemy_dread_bell':2.768,
             'enemy_wraith_wail':1.844,'ghost_return':2.671}
    a = Scene(key,times[sid],.263,1.23,49)
    if sid=='troll_roar':
        a.wet,a.rt=.397,1.73
        a.thud(.008,58,.79,.191)
        a.dust(.002,74,583,.19,.389,rise=.096,rough=.31)
        a.voice(0,1.71,76,53,.342,'troll')
        a.voice(.047,1.569,105,66,.179,'growl',.26)
        a.voice(.074,1.419,55,43,.209,'growl',-.24)
        a.dust(1.053,320,1160,.193,.272,rise=.213,rough=.54)
    elif sid=='wolf_howl':
        a.voice(0,1.975,451,343,.236,'howl',-.22)
        a.voice(.463,1.43,573,429,.075,'howl',.47)
        a.wet,a.rt=.49,2.04
    elif sid=='goblin_shout':
        a.voice(0,.401,a.u(243,318),148,.286,'goblin')
        a.voice(.124,.396,238,164,.163,'goblin',-.33)
        a.dust(.018,1051,3310,.141,.129,rise=.043)
        a.grains(.003,.183,8,'iron',(425,891),.21,life=.33)
    elif sid=='slime_squish':
        a.drops(.001,.181,45,.286,141)
        a.drops(.038,.22,68,.142,532)
        a.dust(.019,360,1219,.223,.061,rough=.636)
        a.thud(.004,107,.672,.061)
    elif sid=='spider_hiss':
        a.dust(.002,3400,8300,.233,.125,rise=.033,rough=.37)
        a.dust(.005,1462,2340,.198,.107,rise=.048,rough=.489)
        a.grains(.004,.184,7,'bone',(869,1542),.412)
    elif sid=='skeleton_rattle':
        a.grains(.001,.324,11,'bone',(492,1768),.696,width=.22,life=.879,scatter=1.)
        a.hit(.002,'bone',571,.981)
        a.hit(.074,'wood',404,.661,life=.561)
        a.dust(.003,1070,5188,.163,.137,rough=.713)
    elif sid=='ghoul_moan':
        a.voice(.004,.624,139,91,.311,'growl')
        a.dust(.024,277,1483,.103,.139,rise=.05,rough=.33)
    else:
        a.wet,a.rt=.64,2.14
        if sid=='enemy_dread_bell':
            a.note(.009,'tower',46,.79,-.11,2.749)
            a.note(.322,'tower',51,.39,.11,2.336)
            a.rub(.029,.51,151,.34)
        else:
            a.swish(0,.748,.154,low=563,high=4407,peak=.432,space=.41)
            a.voice(.021,1.067,379,201,.156,'ghost',.17)
            a.voice(.096,1.113,192,249,.096,'ghost',-.29)
            if sid=='ghost_return':
                a.note(.238,'tower',50,.518,.12,2.31)
                a.note(.31,'vowel',57,.398,-.21,1.78)
    return a.finish(-20.6,-3.9)


def signals(sid,key):
    times = {'event_night_bell':4.034,'event_dawn_bell':2.649,'event_wave_horn':3.517,
             'event_portal_surge':2.481,'event_threat_up':1.644,'jingle_victory':4.103,
             'jingle_defeat':4.739,'jingle_dawn':3.42}
    a = Scene(key,times[sid],.449,1.966,39)
    if sid=='event_night_bell':
        for p,g,pan in [(0,.88,-.16),(1.219,.56,.18)]:
            a.note(p,'belfry',57,g,pan,3.964-p)
            a.thud(p+.003,102,g*.72,.122,pan)
            a.dust(p+.004,260,1467,.137*g,.059,pan)
    elif sid=='event_dawn_bell':
        a.note(.017,'belfry',62,.719,0,2.592)
        a.note(.218,'chime',81,.15,.23,1.829)
        a.dust(.013,310,2102,.084,.067)
    elif sid=='event_wave_horn':
        for p,note,g in [(.005,37,.911),(.449,41,.641),(.678,35,1.13),(1.583,38,.411)]:
            a.note(p,'drum',note,g)
        for p,note,d in [(.049,50,.563),(.652,57,1.81)]:
            a.note(p,'horn_ff',note,1.03,-.176,d)
            a.note(p+.041,'horn',note,.44,.356,d*.987)
            a.note(p+.074,'horn',note-12,.291,-.23,d*.96)
    elif sid=='event_portal_surge':
        a.swish(0,1.648,.312,low=128,high=3111,peak=.62,space=.56)
        a.voice(.087,1.606,87,205,.112,'ghost',-.24)
        a.note(.013,'vowel',50,.64,.32,1.804)
        a.thud(1.083,52,1.07,.218)
        a.crack(1.04,.59,.311)
        a.dust(.408,685,6247,.153,.234,rise=.623,rough=.37)
    elif sid=='event_threat_up':
        a.note(0,'drum',37,.93)
        a.note(.17,'drum',39,.622)
        a.note(.118,'horn',45,.46,.08,.712)
        a.note(.336,'viol',51,.33,-.21,.799)
    elif sid=='jingle_dawn':
        a.chord(.07,[50,57,62,66,69],'lute',.514,.163)
        a.note(.277,'tenor',50,.451,-.17,2.473)
        a.note(.597,'tenor',57,.31,.32,1.926)
        a.note(.561,'flute',74,.423,.05,.523)
        a.note(1.039,'flute',76,.404,.05,.286)
        a.note(1.294,'flute',78,.374,.05,.835)
    elif sid=='jingle_victory':
        for p,n,d in [(0,50,.357),(.335,57,.479),(.77,55,.24),(1.006,54,.366),(1.36,50,1.423)]:
            a.note(p,'horn',n,.687,-.16,d)
            a.note(p+.018,'viol',n+12,.356,.23,d)
        for p,n,g in [(0,36,.991),(.738,42,.539),(1.012,41,.444),(1.364,38,.863)]:
            a.note(p,'drum',n,g)
        a.chord(1.357,[50,57,62,66,69],'psaltery',.338,.064)
        a.note(1.381,'tower',62,.258,.328,2.645)
    elif sid=='jingle_defeat':
        a.thud(0,48,.77,.266)
        a.note(.009,'tower',46,.584,-.09,4.638)
        for p,n,d in [(.047,53,.826),(.847,51,.633),(1.423,45,2.179)]:
            a.note(p,'horn',n,.657,-.118,d)
            a.note(p+.027,'tenor',n-12,.656,.15,d)
        a.note(1.41,'vowel',50,.594,.27,2.961)
        a.note(1.43,'tenor',38,.609,-.18,2.901)
    return a.finish(-19.8,-4.3)
