"""Render exactly the registered variants. Nothing runs during gameplay."""
import argparse
from pathlib import Path
import re

from acoustics import write
from foley import combat, creatures, desk, magic, signals, village
from landscape import DURATIONS, landscape
from score import CUES


def renderer(sid):
    if sid.startswith("ui_") or sid == "hire_worker":
        return desk
    if sid in {"troll_roar", "wolf_howl", "goblin_shout", "slime_squish", "spider_hiss",
               "skeleton_rattle", "ghoul_moan", "enemy_dread_bell", "enemy_wraith_wail", "ghost_return"}:
        return creatures
    if sid == 'event_scout_return':
        return village
    if sid.startswith(('jingle_', 'event_')):
        return signals
    if sid in {"skill_ice", "skill_frost_field", "skill_fireball", "skill_fire_wall", "skill_wind",
               "skill_water", "skill_tide", "skill_lightning", "skill_storm", "skill_earth",
               "skill_void", "skill_void_collapse", "skill_knight_undying", "skill_arcane_mark",
               "skill_shadow_decoy", "merc_magic_cast", "enemy_gaze"}:
        return magic
    if sid.startswith(('skill_', 'merc_', 'enemy_')) or sid in {
            'hit_armor','hit_flesh','musket_shot','ballista_shot','soldier_death'}:
        return combat
    return village


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--output', type=Path, required=True, help='Audio root for the render')
    ap.add_argument('--bank', type=Path, default=Path(__file__).resolve().parents[2]/'scripts/sound_bank.gd')
    ap.add_argument('--masters', type=Path, help='Optional uncompressed copy of each loop')
    ap.add_argument('select', nargs='*', help='IDs or any of ui, sfx, music, ambient, shots, loops')
    opt = ap.parse_args()
    text = opt.bank.read_text(encoding='utf-8-sig')
    entries = re.findall(r'^\s*"(\w+)": \{"dir": "(\w+)", (?:"n": (\d+), )?"bus":', text, re.M)
    assert {k for k,_,n in entries if not n} == set(CUES) | set(DURATIONS)
    unknown = set(opt.select)-{k for k,_,_ in entries}-{'ui','sfx','music','ambient','shots','loops'}
    if unknown:
        ap.error("Unknown IDs or sections: " + str(unknown))
    for sid,folder,n in entries:
        if opt.select and not {sid,folder,'shots' if n else 'loops'}.intersection(opt.select):
            continue
        out = opt.output/folder
        if n:
            for i in range(1,int(n)+1):
                name = f'{sid}_{i:02}'
                buf = renderer(sid)(sid,name)
                write(out/(name+'.wav'),buf)
        else:
            buf = CUES[sid]() if sid in CUES else landscape(sid)
            write(out/(sid+'_01.ogg'),buf,opt.masters)


if __name__ == '__main__':
    main()
