"""Bake the 40 deep chambers. Run python tools/build_dungeon_depths.py GODOT [11 12 ...]."""

import os
import subprocess
import sys
from itertools import pairwise
from math import cos, pi, sin, tau
from pathlib import Path
from random import choice, seed
from random import uniform as rnd
from tempfile import TemporaryDirectory

import build_dungeon_rooms as room
from build_dungeon_rooms import (
    METAL,
    STONE,
    arch,
    block,
    box,
    brass,
    chain,
    dark,
    disc,
    dye,
    flame,
    iron,
    lathe,
    plaque,
    rod,
    rust,
)

GLOW, FLOW, SKY, CRYSTAL, LAVA, IRIS = range(8, 14)
WOOD, OAK, STEEL = "683c29", "ad7040", "817f88"
BONE, HOT, ICE = "c7b799", "ff611b", "63d7ff"
SIDES = (-1, 1)
# masonry, trim, paving, local light
PALETTES = [
    ("435955", "80998c", "435758", "53ddff"),
    ("584b48", "937f66", "605553", "ffb854"),
    ("453736", "845b4d", "493d3f", "ff6423"),
    ("796157", "d7bb88", "685c5d", "ffcb60"),
    ("33404e", "657b83", "384650", "42f6c5"),
    ("373250", "8483ac", "3c4058", "aeaaff"),
    ("443345", "846171", "4a3844", "ff4368"),
    ("473947", "9c7668", "524644", "ff9840"),
]


def arc(x, y, z, radius, width, color, start=0, end=tau, kind=METAL, count=32):
    for j in range(count):
        a = start + (end - start) * j / count
        b = start + (end - start) * (j + 1) / count
        plaque(
            [
                (x + cos(t) * r, y + sin(t) * r)
                for t, r in [(a, radius), (b, radius), (b, radius - width), (a, radius - width)]
            ],
            z,
            0.08,
            color,
            0.002,
            kind,
        )


def beam(x, y, a, b, z, w, color, kind=STONE):
    size = max(0.001, ((a - x) ** 2 + (b - y) ** 2) ** 0.5)
    u, v = (b - y) * w / size / 2, (x - a) * w / size / 2
    plaque([(x + u, y + v), (x - u, y - v), (a - u, b - v), (a + u, b + v)], z, 0.146, color, 0.013, kind)


def gem(x, y, z, w, h, color, tilt=0, kind=GLOW):
    top = (x + tilt, y + h)
    bottom = (x, y)
    for s in SIDES:
        edge = (x + w * s + tilt * 0.43, y + h * 0.43)
        plaque([bottom, edge, top], z, 0.14, dye(color, 0.57 if s < 0 else 1), 0.012, kind)
    beam(x, y, top[0], top[1], z + 0.016, 0.023, dye(color, 1.6), kind)


def gear(x, y, z, r, teeth=12, wood=False):
    base = OAK if wood else STEEL
    for i in range(teeth):
        t = tau * i / teeth

        def at(d, offset=0, t=t):
            return x + r * d * cos(t + offset), y + r * d * sin(t + offset)

        beam(*at(0.76), *at(1.14), z, 0.16 * r, base, METAL)
        if i % 2 == 0:
            beam(x, y, *at(0.94), z - 0.036, 0.115 * r, WOOD if wood else brass)
        if wood:
            beam(*at(1.09, -0.12), *at(1.09, 0.12), z + 0.036, 0.07 * r, OAK)
        disc(*at(0.88), z + 0.05, 0.036 * r, brass, n=8)
    arc(x, y, z + 0.023, r, 0.19 * r, base)
    arc(x, y, z + 0.05, 0.83 * r, 0.038 * r, brass)
    disc(x, y, z + 0.065, 0.28 * r, iron)
    disc(x, y, z + 0.123, 0.17 * r, brass, n=8)
    disc(x, y, z + 0.145, 0.072 * r, light, GLOW)


def wheel(x, y, z, radius, rpm):
    with room.solid.rotating(x, y, rpm):
        for j in range(12):
            angle = tau * j / 12

            def at(distance, delta=0, angle=angle):
                return x + radius * distance * cos(angle + delta), y + radius * distance * sin(
                    angle + delta
                )

            if j % 2 == 0:
                beam(*at(0.09), *at(0.9), z - 0.08, 0.121 * radius, WOOD)
                beam(*at(0.18), *at(0.83), z - 0.052, 0.048 * radius, OAK)
            shade = dye(OAK, 0.82 + 0.17 * sin(2.6 * j))
            blade = [at(0.85, -0.12), at(1.1, -0.19), at(1.1, 0.09), at(0.86, 0.14)]
            plaque(blade, z + 0.018, 0.32, shade)
            beam(*at(1.09, -0.19), *at(1.09, 0.09), z + 0.032, 0.048, STEEL, METAL)
            disc(*at(0.82), z + 0.095, 0.035, brass, n=8)
        arc(x, y, z + 0.048, radius * 0.9, 0.149, WOOD, kind=STONE, count=24)
        for r in [0.74, 0.9]:
            arc(x, y, z + 0.077, radius * r, 0.032, brass, count=24)
        disc(x, y, z + 0.084, radius * 0.29, iron, n=12)
        disc(x, y, z + 0.154, radius * 0.219, brass, n=12)
        disc(x, y, z + 0.194, radius * 0.122, WOOD, n=8)
    for side in SIDES:
        beam(x, y, x + side * radius * 0.52, 0.07, z + 0.21, 0.109, WOOD)
    disc(x, y, z + 0.26, radius * 0.089, brass, n=8)
    for j in range(15):
        room.veil(x + rnd(-0.54, 0.54), 0.18, z + 0.27, 0.024, 0.043, room.SPRAY)


def sun(x, y, z, r, color, n=8):
    for i in range(n):
        a = tau * i / n
        plaque(
            [
                (x + r * d * cos(a + t), y + r * d * sin(a + t))
                for t, d in [(-0.2, 0.63), (0, 1.08), (0.2, 0.63)]
            ],
            z,
            0.11,
            brass,
            0.01,
            METAL,
        )
    disc(x, y, z, 0.63 * r, brass)
    disc(x, y, z + 0.055, 0.51 * r, color, GLOW)


def stream(x, y, w, color, z=-4.15):
    kind = LAVA if color == HOT else FLOW
    tint = "ffb63e" if kind == LAVA else dye(color, 1.35)
    count = max(4, int(w * 12))
    room.solid.face(
        [
            (x - w * 0.495, y, z - 0.06),
            (x + w * 0.495, y, z - 0.06),
            (x + w * 0.47, 0, z + 0.13),
            (x - w * 0.47, 0, z + 0.13),
        ],
        dye(color, 0.72),
        kind,
        room.front,
    )
    for i in range(count):
        dx = x + w * ((i + 0.5) / count - 0.5)
        width = 0.51 * w / count
        front = z + rnd(-0.035, 0.035)
        top = (dx, y, front)
        shade = dye(color, rnd(0.55, 1.07))
        for j in range(1, 5):
            t = j * 0.25
            foot = (dx + 0.018 * sin(i) * t, y * (1 - t * t), front + t * 0.21)
            a, b = (width, 0, 0), (width * (1 - t * 0.12), 0, 0)
            room.solid.face(
                [room.sub(top, a), room.add(top, a), room.add(foot, b), room.sub(foot, b)],
                shade,
                kind,
                room.front,
            )
            top, width = foot, b[0]
        size = rnd(0.093, 0.167)
        lathe((dx, 0.012, front + 0.22), [(0, size), (size * 0.83, size * 0.49)], tint, 6, kind)
        room.veil(dx, 0.11, front + 0.29, 0.034, 0.047, room.CINDERS if kind == LAVA else room.SPRAY)
    room.veil(x, 0.19, z + 0.42, w * 0.8 + 0.36, 0.31, room.MIST)


def pipe(x, y, r, color):
    disc(x, y, -4.42, r, iron)
    arc(x, y, -4.32, r, r * 0.22, rust)
    disc(x, y, -4.23, r * 0.76, dark, STONE)
    for i in range(8):
        t = tau * i / 8
        disc(x + cos(t) * r * 0.89, y + sin(t) * r * 0.89, -4.26, 0.044, brass, n=6)
    stream(x, y - r * 0.41, r * 1.17, color)


def spike(x, y, z, r, h, color, dx=0):
    foot = room.ring((x, y, z), r, 7)
    shoulder = room.ring((x + dx * 0.36, y + h * 0.52, z + 0.042), r * 0.65, 7)
    room.join(foot, shoulder, color)
    room.join(shoulder, room.ring((x + dx, y + h, z + 0.11), 0.007, 7), dye(color, 1.16))


def shard(x, y, z, h, r, lean, color):
    phase = rnd(0, tau)
    foot = room.ring((x, y, z), r, 6, phase, 0.74)
    crown = room.ring((x + lean * 0.73, y + h * 0.72, z + 0.026), r * 0.84, 6, phase, 0.74)
    tip = (x + lean, y + h, z + 0.057)
    for i in range(6):
        normal = room.sub(foot[i], (x, y, z))
        side = [foot[i - 1], foot[i], crown[i], crown[i - 1]]
        room.solid.face(side, dye(color, rnd(0.45, 0.97)), CRYSTAL, normal)
        room.solid.face([crown[i - 1], crown[i], tip], dye(color, rnd(0.86, 1.44)), CRYSTAL, normal)
    front = max(range(6), key=lambda i: foot[i][2])
    rod(crown[front], tip, min(0.014, r * 0.11), dye(color, 1.42), GLOW, 4)


def crystals(x, y, z, h, color):
    drift = rnd(-0.31, 0.31)
    for i in [-2, 2, -1, 1, 0]:
        height = h * rnd(0.72, 1.08) / (1 + abs(i) * 0.55)
        width = rnd(0.13, 0.24) * min(height, 1.12)
        shard(x + i * 0.217, y, z + rnd(-0.12, 0.11), height, width, drift * height + i * 0.16, color)
    for i in range(5):
        spike(x + rnd(-0.43, 0.43), y - 0.05, z + 0.18, 0.16, rnd(0.12, 0.35) * h, room.stone, drift)


def rails(x, y, z, w):
    for j in range(2):
        box(x, y + j * 0.38, z, w, 0.072, 0.115, OAK, 0.012)
    for a in [-0.46, 0, 0.46]:
        box(x + w * a, 0, z, 0.14, y + 0.56, 0.156, WOOD)


def switch(x, y, z):
    disc(x, y, z, 0.13, iron)
    beam(x, y, x + 0.34, y + 0.48, z + 0.06, 0.09, STEEL)
    disc(x + 0.34, y + 0.48, z + 0.1, 0.095, HOT, GLOW)


def cart(x, z):
    for s in SIDES:
        disc(x + 0.44 * s, 0.23, z + 0.28, 0.22, iron)
        disc(x + 0.44 * s, 0.23, z + 0.31, 0.103, brass)
    plaque([(x - 0.55, 0.36), (x + 0.55, 0.36), (x + 0.85, 1.05), (x - 0.85, 1.05)], z + 0.27, 0.61, WOOD)
    for y, w in [(0.38, 1.23), (0.94, 1.77)]:
        box(x, y, z, w, 0.124, 0.65, STEEL, kind=METAL)
    for s in SIDES:
        beam(x + 0.37 * s, 0.36, x + 0.62 * s, 1.04, z + 0.31, 0.086, iron)
    crystals(x, 1.02, z, 0.45, ICE)


def tank(x, h, color, r=0.52):
    lathe((x, 0, -4.14), [(0, r), (h, r)], color, 14, FLOW)
    for y in [0, h * 0.75, h]:
        lathe((x, y, -4.14), [(0, r + 0.08), (0.12, r + 0.08)], brass, 14, METAL)
    for s in SIDES:
        box(x + s * r * 0.77, 0, -4.14 + r * 0.69, 0.092, h, 0.12, iron)
    lathe((x, h + 0.11, -4.14), [(0, r), (0.14, r * 0.59), (0.23, r * 0.55)], iron, 12, METAL)


def cauldron(x, y, z, r):
    lathe(
        (x, y, z),
        [(0, 0.57 * r), (0.17 * r, 0.86 * r), (0.82 * r, r), (0.91 * r, r * 0.98)],
        iron,
        14,
        METAL,
        0.68,
    )
    lathe((x, y + 0.83 * r, z), [(0, 1.08 * r), (0.12, 1.08 * r)], brass, 14, METAL, 0.68)
    lathe((x, y + 0.84 * r + 0.12, z), [(0, 0.9 * r), (0.02, 0.92 * r)], HOT, 18, LAVA, 0.68)
    for i in range(10):
        a = pi * i / 9
        rod(
            (x + 0.65 * r * cos(a), y + 0.13 * r, z + 0.47 * r * sin(a)),
            (x + r * cos(a), y + 0.82 * r, z + 0.68 * r * sin(a)),
            0.037 * r,
            STEEL,
        )
    room.veil(x, y + r * 1.04, z + 0.34, 1.24 * r, 0.67 * r, room.AURA)
    for s in SIDES:
        arc(x + s * r, y + 0.73 * r, z + 0.16, 0.19, 0.06, brass)
    for i in range(4):
        flame(x + r * rnd(-0.62, 0.62), y + 0.87 * r + 0.12, z, r * rnd(0.29, 0.66))
        room.veil(x + (i - 1.5) * r * 0.34, y + 0.97 * r, z + 0.27, 0.49 * r, 0.73 * r, room.STEAM, 0.095)


def frame(x, w, h):
    for s in SIDES:
        box(x + s * w, 0, -4.22, 0.23, h, 0.34, WOOD)
        beam(x + s * w, 0.57 * h, x + s * w * 0.47, h, -4.08, 0.18, OAK)
        for y in [0.14, h - 0.31]:
            box(x + s * w, y, -4.22, 0.268, 0.121, 0.39, iron)
    box(x, h, -4.22, w * 2 + 0.55, 0.25, 0.42, OAK)


def waterworks(d):
    for s in SIDES:
        for k, j in enumerate([3.94, 6.74]):
            x = s * j
            spill = (s < 0) == (k == 0)
            room.recess(x, 0.98, 0.81, broken=not spill and d in (11, 14))
            if d == 13 and spill:
                tank(x, 1.21, "97e349", 0.42)
            elif d in (12, 15) and spill:
                with room.solid.rotating(x, 0.93, -s * 2):
                    gear(x, 0.93, -4.04, 0.68, wood=True)
            elif (d == 11 and spill) or (d == 14 and k == 1):
                pipe(x, 1.0, 0.49, ICE)
            else:
                for i in range(-3, 4):
                    rod((x + 0.23 * i, 0, -4.31), (x + 0.23 * i, 1.65 - i * i * 0.048, -4.31), 0.037, rust)
                stream(x, 0.39, 1.78, "3484b4", -4.23)
                chain((x - 1.1, 1.78, -3.92), (x + 0.76, 1.49, -3.92), 0.88)
            for i in range(3):
                room.foliage(x + s * rnd(0.59, 1.11), 2.16, -3.85, rnd(0.79, 1.93))
            for i in range(4):
                block(x + (i - 1.5) * 0.56, -0.035, -3.4, 0.546, rnd(0.11, 0.23), 0.53, room.trim, 0.018)
            room.rubble(x + 0.75, -3.41, 0.19, 9)
    if d == 11:
        room.recess(0, 1.98, 0.3)
        for s in SIDES:
            wheel(s * 1.021, 0.891, -3.686, 0.763, s * 4)
            stream(s * 0.26, 2.42, 0.45, "4ca5d0", -4.3)
            for i in range(3):
                block((0.69 + 0.57 * i) * s, 0, -3.23, 0.56, 0.21, 0.41, room.trim)
            box(s * 1.27, 0.2, -3.32, 1.72, 0.049, 0.38, brass, 0.009, kind=METAL)
        box(0, 0.028, -3.74, 4.17, 0.07, 1.07, "45adc4", kind=FLOW)
        stream(0, 0.17, 0.8, ICE, -3.46)
        room.veil(0.21, 1.1, -3.46, 0.47, 1.62, room.SHAFT, 0.39)
    elif d == 12:
        room.recess(0, 1.87, 0.26)
        for i in range(-5, 6):
            x = i * 0.31
            beam(x, 0.42, x, 2.8, -3.86, 0.116, STEEL, METAL)
            spike(x, 0.51, -3.85, 0.11, -0.38, brass)
        for y in [0.52, 1.29]:
            box(0, y, -3.88, 3.69, 0.12, 0.24, rust)
        stream(0, 0.39, 3.28, ICE)
        gear(0, 1.02, -3.55, 0.56)
        # The oxidised depth gauge is scenery. It carries no encounter state.
        box(-1.62, 0.068, -3.614, 0.276, 1.681, 0.173, iron, 0.021, kind=METAL)
        box(-1.62, 0.179, -3.513, 0.103, 1.37, 0.054, "253c26", 0.01)
        for i in range(9):
            width = 0.284 if i in (2, 6) else 0.151
            box(-1.592, 0.266 + i * 0.14, -3.476, width, 0.034, 0.032, brass, 0.003, kind=METAL)
        box(-1.652, 0.18, -3.454, 0.054, 0.884, 0.022, "9ad746", 0.005, kind=GLOW)
        beam(-1.807, 1.067, -1.371, 1.067, -3.419, 0.061, "aff457", GLOW)
        for y in (0.118, 1.661):
            disc(-1.62, y, -3.426, 0.049, brass, METAL, 8)
    elif d == 13:
        for i in range(-1, 2):
            tank(i * 1.25, 1.42 - 0.39 * abs(i), "88e543")
            for k in range(6):
                disc(
                    i * 1.25 + rnd(-0.25, 0.25),
                    rnd(0.25, 1.22),
                    -3.56,
                    rnd(0.024, 0.066),
                    "d3ff9f",
                    GLOW,
                    8,
                )
        stream(0, 0.44, 0.51, "98e836", -3.42)
    elif d == 14:
        box(0, -0.023, -3.832, 4.28, 0.065, 1.31, "396a81", 0.019, kind=room.WATER)
        for i in range(6):
            w = 2.66 + 0.16 * i
            plaque(
                [
                    (-w / 2, 0.94 - 0.128 * i),
                    (w / 2, 0.94 - 0.128 * i),
                    (w / 2 + 0.12, 0.8 - 0.128 * i),
                    (-w / 2 - 0.12, 0.8 - 0.128 * i),
                ],
                -3.73 + i * 0.061,
                0.58,
                OAK if i % 2 else WOOD,
            )
        for s in SIDES:
            beam(0.52 * s, 0.39, 1.56 * s, 1.65, -3.88, 0.09, OAK)
            beam(1.18 * s, 1.2, 1.62 * s, 1.69, -3.83, 0.23, WOOD)
            rails(s * 3, 0.43, -3.65, 1.4)
            for u in (0.69, 1.15):
                beam(u * s, 0.97, (u + 0.2) * s, 0.12, -3.388, 0.077, iron, METAL)
                for y in (0.289, 0.54, 0.83):
                    disc(s * (u + 0.22 * (0.96 - y)), y, -3.358, 0.036, brass, METAL, 7)
            box(s * 1.68, 0.079, -3.64, 0.15, 0.92, 0.16, WOOD)
            chain((s * 1.68, 0.91, -3.53), (s * 0.99, 0.71, -3.33), 0.39)
            for i in range(4):
                plank = (i * 0.39 + 0.31) * s
                box(plank, 0.041, -3.289, 0.361, 0.058, 0.12, WOOD, 0.01)
                room.veil(plank, 0.069, -3.22, 0.054, 0.032, room.SPRAY)
            room.rubble(1.831 * s, -3.36, 0.17, 7)
        box(0, 0.914, -3.886, 2.83, 0.08, 0.41, OAK, 0.012)
        room.skull(0.13, 0.994, -3.88, 0.28)
    else:
        room.recess(0, 1.72, 0.37)
        stream(0, 2.8, 3.19, "338ad4")
        for s in SIDES:
            chain((s * 2.35, 2.85, -3.74), (s * 0.4, 0.41, -3.62), 0.24)
            for j in range(4):
                spike(s * (1.51 - 0.26 * j), 0, -3.64, 0.174, 1.29 - j * 0.23, BONE, -s * 0.25)
        gear(0, 1.0, -3.62, 0.74, 16)
        gem(0, 0.58, -3.32, 0.21, 0.86, ICE)
        for i in range(-5, 6):
            box(i * 0.287, 1.38 + 0.18 * cos(i), -3.95, 0.12, 1.27, 0.18, iron, kind=METAL)


def mine(d):
    for s in SIDES:
        for bay, x in enumerate((3.95, 6.96)):
            frame(x * s, 1.29, 1.57 + 0.16 * (bay + s))
            box(s * x, 0, -4.77, 2.68, 2.39, 0.21, "100f1a")
            for k in range(6):
                spike(
                    s * x + rnd(-1.13, 1.13),
                    0,
                    -4.56,
                    0.38,
                    rnd(0.65, 2.02),
                    choice(["4c4242", "635458", "443737"]),
                    rnd(-0.44, 0.44),
                )
            if (bay == 0) == (s < 0):
                crystals(s * x + 0.12, 0, -3.94, rnd(0.95, 1.46), ICE if d != 20 else HOT)
            elif d in (17, 18) and s > 0:
                cart(s * x, -3.97)
            else:
                for i in range(3):
                    h = 0.56 + 0.59 * i
                    beam(s * x - 1.2, h, s * x + 1.16, h - 0.42, -4.04, 0.135, WOOD)
                rails(s * x, 0.37, -3.58, 2.3)
            room.rubble(s * x, -3.52, 0.38, 18)
            if bay == 1:
                chain((s * (x + 0.76), 2.31, -3.72), (s * (x + 0.76), 1.11, -3.72), 0)
                flame(s * (x + 0.76), 0.77, -3.72, 0.35)
    if d == 16:
        frame(0, 1.5, 2.21)
        box(0, 0, -4.51, 2.75, 2.47, 0.19, dark)
        for i in [-1.19, -0.81, 0.81, 1.19]:
            chain((i, 2.89, -3.9), (i, 0.27, -3.9), 0)
        for i in range(3):
            box(0, i * 0.11, -3.92, 2.81, 0.105, 1.27 - i * 0.21, OAK)
        rails(0, 0.71, -3.56, 2.75)
        gear(0, 1.28, -4.08, 0.44)
    elif d == 17:
        for i in range(4):
            beam(-2.5, i * 0.2, 2.5, i * 0.2 + 0.88, -4.53, 0.11, WOOD)
        cart(-0.81, -3.76)
        cart(0.92, -4.14)
        beam(-1.88, 0.02, 1.82, 0.62, -3.35, 0.15, STEEL)
    elif d == 18:
        room.recess(0, 1.98, 0.48, True)
        for i in range(17):
            x = rnd(-1.86, 1.83)
            spike(x, -0.02, -4.21, rnd(0.18, 0.44), rnd(0.34, 1.61), "393045", rnd(-0.67, 0.46))
        for x, z, h, r, lean, tint in [
            (-1.31, -3.9, 0.99, 0.24, -0.51, "626cd1"),
            (-0.87, -3.8, 1.28, 0.29, -0.32, "2b9ab3"),
            (-0.42, -3.85, 1.77, 0.39, 0.37, ICE),
            (0.08, -3.66, 0.88, 0.24, -0.23, "63fff8"),
            (0.38, -3.85, 1.33, 0.24, 0.61, "866ef4"),
            (0.72, -3.73, 0.81, 0.19, 0.62, ICE),
        ]:
            shard(x, 0.01, z, h, r, lean, tint)
        for x in (-1.31, -0.39, 0.52, 1.38):
            room.rubble(x, -3.421, 0.31, 18)
        beam(1.23, 0.08, 1.63, 1.05, -3.49, 0.079, OAK)
        beam(1.22, 1.09, 1.94, 0.87, -3.44, 0.107, STEEL, METAL)
        beam(1.22, 1.09, 1.07, 0.96, -3.44, 0.079, STEEL, METAL)
        for i in range(9):
            shard(rnd(-1.7, 0.92), 0, -3.21, rnd(0.09, 0.35), 0.066, rnd(-0.22, 0.21), ICE)
        for i in range(12):
            room.veil(rnd(-1.58, 1.18), rnd(0.42, 1.49), -3.39, 0.064, 0.105, room.STAR)
    elif d == 19:
        frame(0, 1.81, 1.94)
        for s in SIDES:
            for i in range(2):
                x = s * (0.91 + i * 0.57)
                lathe((x, 0, -3.98), [(0, 0.29), (0.53, 0.34), (1, 0.29)], "aa3024")
                for y in [0.15, 0.8]:
                    lathe((x, y, -3.98), [(0, 0.35), (0.1, 0.35)], iron, 10, METAL)
                rod((x, 1, -3.98), (x + 0.2, 1.39, -3.98), 0.037, BONE)
                flame(x + 0.2, 1.39, -3.98, 0.27)
        box(0, 0, -3.75, 0.89, 0.83, 0.79, OAK)
        switch(-0.13, 0.68, -3.31)
    else:
        for s in SIDES:
            gear(1.43 * s, 0.96, -4.01, 0.53)
        gear(0, 0.97, -3.91, 0.835, 16)
        for j in range(5):
            r = 0.68 - 0.117 * j
            z = -3.756 + j * 0.122
            y = 1.035 - 0.106 * j
            disc(0, y, z, r, iron, METAL, 12)
            arc(0, y, z + 0.02, r, 0.064, STEEL, count=12)
            for side in SIDES:
                start = j * 0.88 + side * pi * 0.5
                arc(0, y, z + 0.055, r * 0.94, 0.053, HOT, start, start + 1.74, GLOW, 6)
        for side in SIDES:
            beam(1.91 * side, 0.042, 0.45 * side, 1.27, -4.18, 0.19, STEEL, METAL)
            room.rubble(1.13 * side, -3.46, 0.21, 14)


def forge(d):
    for s in SIDES:
        for slot, j in enumerate([3.67, 6.33]):
            x = s * j
            fired = (slot == 0) == (s == 1)
            room.recess(x, 0.87, 0.77, broken=not fired)
            if fired:
                for i in range(-4, 5):
                    flame(x + 0.18 * i, 0.07, -4.33, rnd(0.57, 1.22))
                box(x, 0, -4.06, 1.75, 0.18, 0.46, HOT, kind=LAVA)
                for i in range(-3, 4):
                    box(x + 0.24 * i, 0, -3.89, 0.087, 1.57 - 0.04 * i * i, 0.11, iron, kind=METAL)
                box(x, 0.56, -3.79, 1.94, 0.099, 0.16, STEEL, kind=METAL)
                room.veil(x, 0.47, -3.57, 1.31, 0.82, room.AURA)
            else:
                for i in range(5):
                    block(x + (i - 2) * 0.37, 0, -3.74, 0.36, rnd(0.19, 0.33), 0.69, room.stone)
                for i in range(3):
                    box(x, 0.28 + i * 0.314, -4.13, 1.82, 0.078, 0.74, iron, kind=METAL)
                    for k in range(4 - i):
                        box(
                            x - 0.65 + 0.38 * k,
                            0.36 + i * 0.314,
                            -4.1,
                            0.336,
                            0.188,
                            0.63,
                            choice([brass, STEEL, "b94828"]),
                            0.053,
                            0.13,
                            METAL,
                        )
                room.rubble(x + 0.46, -3.51, 0.25, 14)
            chain((x - 0.99, 2.37, -3.68), (x + 0.91, 2.17, -3.74), rnd(0.81, 1.57))
        cauldron(7.65 * s, 0, -3.73, 0.48 if s < 0 else 0.62)
        for i in range(14):
            room.veil(s * rnd(2.92, 7.42), rnd(0.12, 0.56), -3.41, 0.028, 0.055, room.CINDERS)
    if d == 21:
        for s in SIDES:
            for i in range(5):
                beam(
                    s * 0.16,
                    0.94,
                    s * 1.77,
                    0.27 + i * 0.33,
                    -4.08 - i * 0.03,
                    0.26,
                    WOOD if i % 2 else rust,
                )
            gear(s * 1.53, 1.04, -3.61, 0.57)
        stream(0, 2.44, 0.32, HOT)
    elif d == 22:
        for i in [-1, 0, 1]:
            pipe(i * 1.27, 1.46 - 0.36 * abs(i), 0.53, HOT)
        for i in [-1, 1]:
            box(i * 0.95, 0.12, -3.65, 1.96, 0.08, 0.56, HOT, kind=FLOW)
        box(0, 0.05, -3.29, 4.12, 0.24, 0.14, iron)
    elif d == 23:
        outline = [(-1.56, 1.25), (1.34, 1.25), (1.34, 0.82), (-0.74, 0.82)]
        plaque(outline, -3.57, 0.8, STEEL, 0.054, METAL)
        lathe(
            (0, 0, -3.99),
            [(0, 1.04), (0.26, 0.92), (0.36, 0.56), (0.77, 0.46), (0.87, 0.86)],
            iron,
            8,
            METAL,
            0.61,
        )
        for s in SIDES:
            beam(s * 0.68, 1.32, s * 1.47, 2.39, -4.03, 0.12, OAK)
            beam(s * 0.37, 1.36, s * 1.02, 1.77, -3.93, 0.33, STEEL, METAL)
        beam(-0.11, 1.26, 0.1, 0.82, -3.54, 0.068, HOT, GLOW)
        flame(-0.12, 1.27, -3.91, 0.49)
    elif d == 24:
        for s in SIDES:
            chain((s * 1.75, 2.71, -3.83), (s * 0.21, 0.34, -3.84), 0.48)
            beam(s * 1.12, 2.25, s * 0.31, 0.48, -3.98, 0.18, "ffa956", GLOW)
        lathe((0, 0, -4.06), [(0, 1.67), (0.61, 1.76)], iron, 16, METAL, 0.41)
        lathe((0, 0.61, -4.06), [(0, 1.61), (0.05, 1.61)], ICE, 16, FLOW, 0.39)
        for i in range(8):
            room.veil(rnd(-1.37, 1.37), rnd(0.67, 0.91), -3.65, 0.56, 0.64, room.STEAM)
    else:
        room.recess(0, 1.67, 0.55)
        stream(-0.21, 2.36, 0.34, HOT, -4.24)
        cauldron(0, 0.03, -3.99, 1.07)
        for s in SIDES:
            stream(1.32 * s, 1.38, 0.21, HOT, -4.39)
            chain((s * 1.1, 0.88, -3.73), (s * 1.89, 2.4, -3.86), 0.1)
            spike(s * 1.49, 0, -3.92, 0.34, 1.55, iron, -s * 0.16)
            disc(s * 1.47, 0.72, -3.59, 0.18, brass)
            disc(s * 1.47, 0.72, -3.51, 0.11, HOT, GLOW)
            for i in range(12):
                room.veil(s * rnd(0.2, 1.61), rnd(0.28, 0.78), -3.26, 0.036, 0.057, room.CINDERS)
        sun(0, 0.57, -3.15, 0.39, "ff9a25")


def lancet(x, lean, color):
    z = -4.39
    shape = [
        (-0.57, 0.13),
        (0.57, 0.13),
        (0.57, 1.34),
        (0.34, 1.65),
        (0, 1.88),
        (-0.34, 1.65),
        (-0.57, 1.34),
    ]
    plaque([(x + a, b) for a, b in shape], z, 0.16, "281527")
    for row in range(3):
        for j in [-1, 0, 1]:
            cx, y = x + 0.33 * j, 0.39 + row * 0.446 + (0.21 if j == 0 else 0)
            tint = color if j != 0 else "efaa58"
            gem(cx, y - 0.21, z + 0.04, 0.157, 0.424, dye(tint, 0.48 + 0.21 * row))
    for s in SIDES:
        beam(x + s * 0.49, 0.08, x + s * 0.49, 1.33, z + 0.09, 0.065, brass, METAL)
        beam(x + s * 0.49, 1.33, x, 1.82, z + 0.09, 0.065, brass, METAL)
    room.veil(x - 0.21 * lean, 0.99, -3.93, 0.28, 1.41, room.SHAFT, 0.52 * lean)


def eclipse():
    y = 1.072
    for i in range(24):
        angle = i * tau / 24
        length = 0.82 if i % 3 == 0 else 0.67 + 0.056 * sin(i * 3.6)
        plaque(
            [
                (radius * cos(angle + delta), y + radius * sin(angle + delta))
                for radius, delta in [(0.51, -0.087), (length, 0), (0.51, 0.087)]
            ],
            -3.984,
            0.071,
            "d7983c",
            0.008,
            METAL,
        )
    arc(0, y, -3.93, 0.735, 0.026, brass, count=48)
    disc(0, y, -3.89, 0.574, "ff7628", GLOW, 48)
    disc(0.015, y + 0.018, -3.858, 0.519, "0b0712", STONE, 48)
    arc(0, y, -3.82, 0.544, 0.021, "ffdc76", kind=GLOW, count=48)
    for s in SIDES:
        beam(s * 0.76, y, s * 1.48, y, -4.09, 0.063, brass, METAL)
        gem(1.12 * s, y - 0.18, -3.98, 0.087, 0.36, HOT)
        for k in range(3):
            room.candles(s * (0.51 + 0.30 * k), 0.42, -3.87, 2)
        room.veil(0.76 * s, 1.03, -3.63, 0.161, 1.23, room.SHAFT, -0.74 * s)


def shrine(d):
    for s in SIDES:
        for x in [3.31, 5.76, 8.12]:
            broken = s < 0 and x == 5.76 and d in (26, 29)
            room.pillar(x * s, -4.24, 1.14 if broken else 3.1, broken)
            if broken:
                room.rubble(x * s, -3.51, 0.36, 24)
            else:
                room.candles(x * s, 0.04, -3.35, 3 if x == 3.31 else 5)
        for i, x in enumerate([4.56, 6.95]):
            if (s < 0) == (i == 0):
                lancet(s * x, s, "9764ba" if d < 29 else "ca4d36")
            else:
                room.standard(s * x, -4.35)
            arch(s * x, 1.2, -4.32, 0.88, 0.22, 11, room.trim)
        if d != 30:
            room.candelabra(1.91 * s, -3.51)
        else:
            chain((s * 1.43, 1.78, -3.81), (s * 3.01, 2.37, -3.85), 0.92)
    room.recess(0, 1.59, 0.73)
    for i in range(3):
        box(0, 0.135 * i, -4.12, 3.13 - 0.26 * i, 0.13, 1.44 - i * 0.28, room.trim)
    if d == 26:
        sun(0, 1.01, -3.96, 0.75, light, 16)
        disc(-0.15, 1.07, -3.81, 0.377, dark, STONE)
        for s in SIDES:
            room.candles(s * 0.97, 0.41, -3.94, 5)
    elif d == 27:
        box(0, 0.4, -4.03, 0.128, 1.18, 0.176, brass)
        beam(-1.42, 1.18, 1.42, 1.64, -3.8, 0.095, brass)
        gem(0, 1.16, -3.7, 0.17, 0.55, light)
        for s in SIDES:
            y = 0.73 + s * 0.19
            for k in SIDES:
                rod((1.06 * s, 1.41 + s * 0.17, -3.81), (1.06 * s + 0.41 * k, y, -3.88), 0.018, brass)
            lathe((s * 1.06, y - 0.11, -3.9), [(0, 0.19), (0.14, 0.45)], brass, 16, METAL)
            if s == -1:
                room.skull(-1.06, y + 0.04, -3.91, 0.203)
            else:
                flame(1.06, y + 0.04, -3.9, 0.48)
    elif d == 28:
        for i in range(-6, 7):
            h = 1.34 - abs(i) * 0.143
            x = i * 0.205
            lathe((x, 0.41, -4.09), [(0, 0.087), (h, 0.087)], brass, 10, METAL)
            box(x, h + 0.14, -3.99, 0.105, 0.129, 0.03, dark, 0.006)
            lathe((x, h + 0.35, -4.09), [(0, 0.11), (0.046, 0.11)], "e1c087", 8, METAL)
        for i in range(13):
            box((i - 6) * 0.15, 0.44, -3.65, 0.137, 0.11, 0.32, BONE, 0.006)
            if i % 7 in (0, 1, 3, 4, 5):
                box((i - 6) * 0.15 + 0.075, 0.54, -3.71, 0.06, 0.061, 0.21, dark, 0.004)
    elif d == 29:
        for s in SIDES:
            for i in range(6):
                x = s * (0.15 + i * 0.215)
                h = 1.32 - abs(i) * 0.119
                color = ["ea9041", "93376e", "4846af", "ad3054", "74bfe4", "d5a639"][i]
                gem(x, 0.4, -4.19, 0.192, h, color, s * 0.05)
            for i in range(5):
                gem(s * rnd(0.17, 1.24), 0.42, -3.82, 0.068, rnd(0.17, 0.54), ICE, rnd(-0.12, 0.12))
    else:
        eclipse()


def skyline(group, d):
    color = ["235359", "403974", "762945", "812d2f"][group - 4]
    box(0, -8, -12, 27, 11, 0.29, color, kind=SKY)
    for i in range(118 if group == 5 else 48):
        x = rnd(-9.64, 9.64)
        y = rnd(-3.3, -1.49)
        disc(x, y, -10.08, rnd(0.008, 0.028), choice([light, "eee5dd", room.trim]), GLOW, 6)
        if group == 5 and i % 7 == 0:
            room.veil(x, y, -10.01, 0.12, 0.18, room.STAR)

    for layer in range(2):
        z = -9.4 + 1.51 * layer
        tint = dye(color, 0.61 - layer * 0.27)
        for i in range(32):
            x = -10 + i * 0.66 + rnd(-0.19, 0.19)
            h = -2.29 + 0.67 * layer + rnd(-0.27, 0.31) + 0.19 * cos(x * 1.86 + d)
            if group == 4:
                spike(x, -4.33, z, 0.66, h + 4.33 + rnd(0, 0.71), tint, rnd(-0.72, 0.72))
                continue
            w = rnd(0.29, 0.79)
            if i % 7 == 3:
                h += 0.37
            box(x, -6, z, w, h + 6, w, tint)
            if group != 6 or i % 3:
                spike(x, h, z, w * 0.68, rnd(0.25, 0.91), tint)
            else:
                for k in (-1, 0, 1):
                    box(x + k * 0.33 * w, h, z, w * 0.23, 0.136, w * 0.86, tint, 0.006)
            for row in range(3):
                if rnd(0, 1) > 0.49:
                    box(
                        x,
                        h - 0.21 - row * 0.24,
                        z + w * 0.55,
                        0.039,
                        0.091,
                        0.03,
                        dye(light, rnd(0.31, 0.82)),
                        0.004,
                        kind=GLOW,
                    )
    if group >= 5:
        for x in (-6.1, -0.8, 5.33):
            for i in (-1, 0, 1):
                arch(x + i * 1.7, -1.275, -6.47, 0.73, 0.17, 8, dye(color, 0.41))
                box(x + i * 1.7, -0.45, -6.51, 1.72, 0.105, 0.36, dye(color, 0.42))


def horizon(group, d):
    skyline(group, d)
    for i in range(20):
        height = 0.48 + 0.055 * sin(i * 3.83 + d)
        block(-9.5 + i, -0.39, -4.16, 0.99, height, 0.272, room.stone)
    for s in SIDES:
        supports = [2.97, 5.48, 7.98] if s < 0 else [3.11, 5.12, 7.81]
        for index, i in enumerate(supports):
            x = i * s
            if group == 4:
                for k in range(4):
                    spike(
                        x + rnd(-0.5, 0.5),
                        0,
                        -4.38,
                        rnd(0.18, 0.57),
                        rnd(0.48, 2.05 if index != 1 else 1.1),
                        room.trim,
                        s * rnd(0.04, 0.64),
                    )
            elif group == 5:
                h = [0.92, 0.54, 1.15][index] + 0.09 * s
                lathe(
                    (x, 0.03, -4.35),
                    [(0, 0.35), (0.18, 0.35), (0.24, 0.20), (h - 0.08, 0.16), (h, 0.27)],
                    room.trim,
                )
                lathe((x, h, -4.35), [(0, 0.29), (0.08, 0.29)], brass, 10, METAL)
                gem(x, h + 0.11, -4.22, 0.142, 0.42, light)
            else:
                height = [1.38, 0.75, 1.63][index] + 0.13 * s
                box(x, 0, -4.42, 0.53, height, 0.59, room.stone)
                for y in [0.08, height - 0.12]:
                    box(x, y, -4.42, 0.67, 0.118, 0.76, brass, kind=METAL)
                gem(x, 0.22, -4.083, 0.11, height - 0.39, light)
                spike(x, height, -4.42, 0.27, 0.39, iron)
        if group != 4:
            for a, b in pairwise(supports):
                chain(
                    (s * a, 0.76 if a < 4 else 0.48, -4.21),
                    (s * b, 0.48 if b < 6 else 1.06, -4.21),
                    rnd(0.26, 0.54),
                )


def cap(x, z, h, r, color):
    lathe((x, 0, z), [(0, r * 0.31), (h * 0.3, r * 0.22), (h, r * 0.112)], BONE, 9)
    lathe((x, h, z), [(0, r * 0.91), (0.09, r)], color, 12, GLOW)
    lathe(
        (x, h + 0.09, z),
        [(0, r), (0.27 * r, r * 0.84), (0.52 * r, r * 0.54), (0.58 * r, 0.025)],
        "2b6670",
        12,
    )
    for k in range(7):
        a = k * pi / 6
        rod((x + 0.8 * r * cos(a), h + 0.08, z + 0.8 * r * sin(a)), (x, h + 0.02, z), 0.013, BONE)


def pod(x, y, z, h, color):
    lathe(
        (x, y, z),
        [(0, 0.03), (0.24 * h, 0.29 * h), (0.55 * h, 0.35 * h), (0.76 * h, 0.28 * h), (h, 0.02)],
        color,
        12,
        GLOW,
    )
    for s in SIDES:
        for i in range(5):
            a, b = pi * i / 5, pi * (i + 1) / 5

            def point(t, s=s):
                return (x + s * 0.31 * h * sin(t), y + h * (1 - cos(t)) * 0.5, z + 0.14 * h * sin(t))

            rod(point(a), point(b), 0.045, room.trim, STONE)
    rod((x, y + h, z), (x, 3.19, z), 0.026, room.trim, STONE)
    for s in SIDES:
        for j in range(3):
            points = []
            for k in range(9):
                t = pi * (k / 8 - 0.5)
                rise = 0.28 + j * 0.19 + 0.133 * s * sin(t)
                radius = (0.354 - 0.68 * (rise - 0.52) ** 2) * h
                points.append((x + radius * sin(t), y + h * rise, z + radius * cos(t)))
            for a, b in pairwise(points):
                rod(a, b, 0.016, "749493", STONE, 4)


def fossil_arch():
    for layer in range(3):
        rx = 1.61 - 0.257 * layer
        ry = 0.784 - 0.163 * layer
        z = -3.73 - 0.36 * layer
        tint = [BONE, "857964", "53454a"][layer]
        for i in range(28):
            a = tau * i / 28
            b = tau * (i + 1.02) / 28
            width = 0.11 + 0.07 * abs(cos(a))
            rim = [
                (r * cos(t), 0.895 + height * sin(t))
                for t, r, height in [
                    (a, rx, ry),
                    (b, rx, ry),
                    (b, rx - width, ry - width),
                    (a, rx - width, ry - width),
                ]
            ]
            plaque(rim, z + 0.042 * cos(2 * a), 0.28, dye(tint, rnd(0.75, 1.11)), 0.013)
    for side in SIDES:
        for i in range(6):
            t = 0.11 + i * 0.205
            x = side * 1.44 * sin(t)
            y = 0.895 + 0.679 * cos(t)
            length = (0.29 + 0.23 * (i % 3 == 1)) * (1.0 - 0.34 * t)
            spike(x, y, -3.715, 0.109, -length, BONE, -side * 0.09)
            spike(x, 1.79 - y, -3.625, 0.103, rnd(0.28, 0.46), "cdb692", -side * 0.074)
        for i in range(4):
            x = (1.37 + 0.104 * i) * side
            spike(x, 0, -3.61, 0.162, 0.62 + i * 0.14, "746963", side * 0.19)
        room.rubble(side * 1.58, -3.36, 0.26, 12)
    gem(0, 0.54, -4.06, 0.196, 0.63, "5efff7")
    room.veil(0, 0.83, -3.91, 0.72, 0.65, room.AURA)


def abyss(d):
    for s in SIDES:
        for i in range(19):
            room.veil(s * rnd(0.21, 8.04), rnd(-0.32, 0.82), rnd(-4.77, -3.34), 0.036, 0.049, room.BUBBLE)
        for x, w in [(4.69, 0.38), (4.17, 0.11), (7.21, 0.16)]:
            room.veil(s * x, 0.73, -4.04, w, 1.72, room.SHAFT, 0.83)
        for k in range(9):
            x = s * rnd(2.77, 8.34)
            cap(x, rnd(-4.4, -3.67), rnd(0.11, 0.63), rnd(0.09, 0.31), choice([light, ICE]))
        if d in [31, 35]:
            for i in range(6):
                x = (3.19 + 0.81 * i) * s
                height = rnd(0.87, 1.87)
                last = (x, 0.014, -3.84)
                for k in range(1, 9):
                    t = k / 8
                    at = (x + 0.63 * s * sin(t * pi * 0.89), height * t, -3.84 - 0.49 * t)
                    rod(last, at, 0.15 * (1.0 - t * 0.75), dye(BONE, 0.96 - 0.16 * t), STONE, 7)
                    last = at
                room.rubble(x, -3.6, 0.25, 8)
        elif d == 33:
            for x in [3.76, 6.21]:
                pod(s * x, rnd(0.27, 0.74), -4.03, 1.27, "639498")
        else:
            for x in [3.74, 4.32, 6.19, 6.74]:
                cap(s * x, -4.14, rnd(0.45, 1.64), rnd(0.34, 0.69), light)
    if d == 31:
        for s in SIDES:
            for j in range(4):
                x = s * (0.37 + j * 0.44)
                for i in range(8):
                    a = i * pi / 10
                    b = a + pi / 10

                    def rib(t, x=x, s=s, j=j):
                        return (x + s * 0.44 * sin(t), (1.02 - j * 0.057) * (1 - cos(t)), -3.65 - j * 0.179)

                    rod(rib(a), rib(b), 0.121 - 0.007 * i, BONE, STONE, 8)
        for i in range(6):
            room.skull(rnd(-1.36, 1.36), 0.02, rnd(-4.15, -3.56), rnd(0.122, 0.2))
    elif d == 32:
        for j in range(17):
            x = rnd(-1.75, 1.75)
            cap(x, rnd(-4.45, -3.77), rnd(0.21, 1.04), rnd(0.19, 0.45), ICE)
        for x, h in [(-1.23, 1.28), (0.18, 1.64), (1.02, 0.96)]:
            cap(x, -4.03, h, 0.71, light)
    elif d == 33:
        for i in range(-1, 2):
            pod(i * 1.25, 0.21 + abs(i) * 0.18, -3.95, 1.51 - abs(i) * 0.48, "80cca5" if i else "d99058")
            for k in range(4):
                rod((i * 1.25, 0.33, -3.94), (i * 1.25 + rnd(-0.89, 0.89), 0.01, -3.54), 0.018, BONE)
    elif d == 34:
        for j in range(5):
            x = (j - 2) * 0.92
            h = 1.26 - 0.22 * abs(j - 2)
            r = 0.58 if j == 2 else 0.36
            lathe(
                (x, h, -4),
                [(0, r), (0.21, r * 0.93), (0.39, r * 0.61), (0.45, r * 0.12)],
                ICE if j % 2 else light,
                12,
                FLOW,
            )
            for i in range(7):
                for k in range(6):

                    def tail(t, x=x, i=i, h=h, r=r):
                        return (
                            x + (i - 3) * 0.16 * r + 0.09 * sin(i + t * 0.83),
                            h - 0.139 * t,
                            -3.99 + r * 0.4 * cos(i),
                        )

                    rod(tail(k), tail(k + 1), 0.017, light, GLOW)
        for i in range(54):
            disc(rnd(-2.31, 2.31), rnd(0.09, 2.17), -4.47, rnd(0.013, 0.048), ICE, GLOW, 8)
    else:
        fossil_arch()


def orbit(x, y, z, r, angle, color):
    def at(t):
        u, v = r * cos(t), 0.39 * r * sin(t)
        return (x + u * cos(angle) - v * sin(angle), y + u * sin(angle) + v * cos(angle), z + 0.28 * sin(t))

    for j in range(40):
        rod(at(tau * j / 40), at(tau * (j + 1) / 40), 0.028, color, METAL)
    a, b, c = at(0.68)
    disc(a, b, c + 0.05, 0.085, light, GLOW)


def planet(x, y, z, radius, color):
    profile = [(radius * sin(a * pi / 12), radius * max(0.014, cos(a * pi / 12))) for a in range(-6, 7)]
    lathe((x, y, z), profile, color, 20, CRYSTAL)
    disc(x - radius * 0.25, y + radius * 0.27, z + radius * 0.94, radius * 0.091, "f5fcff", GLOW, 9)


def orrery():
    y = 0.868
    for s in SIDES:
        beam(s * 0.54, 0.1, s * 0.73, 0.68, -4.08, 0.105, brass, METAL)
        box(s * 0.64, 0.01, -4.02, 0.53, 0.13, 0.52, STEEL, kind=METAL)
    arc(0, y, -3.971, 0.815, 0.049, brass, count=48)
    for a in [-0.36, 0.36, 0]:
        orbit(0, y, -3.88, 1.47, a, brass if a else ICE)
    with room.solid.rotating(0, y, 0.9):
        for i in range(12):
            a = tau * i / 12
            arc(0, y, -3.717, 0.75, 0.039, "daac61", a + 0.024, a + 0.488, count=5)
            if i % 4 == 0:
                planet(0.73 * cos(a), y + 0.73 * sin(a), -3.62, 0.088, "ffbc58")
            else:
                disc(0.734 * cos(a), y + 0.734 * sin(a), -3.68, 0.025, ICE, GLOW, 8)
    with room.solid.rotating(0, y, -1.25):
        arc(0, y, -3.55, 0.546, 0.024, brass)
        for s in SIDES:
            planet(0.546 * s, y, -3.5, 0.073, ICE)
    planet(0, y, -3.61, 0.359, "8881ed")
    room.veil(0, y, -3.3, 0.76, 0.78, room.AURA)


def stars(d):
    for s in SIDES:
        for x in [4.05, 6.52]:
            y = 0.83 + (0.21 if x > 5 else 0)
            if (x > 5) == (s > 0):
                orbit(s * x, y, -4, 0.63, s * 0.48, brass)
                planet(s * x, y, -4.08, 0.206, ICE if s < 0 else "edaf79")
            elif d in (37, 40):
                points = [
                    (s * x - 0.74, 1.18),
                    (s * x - 0.26, 0.71),
                    (s * x + 0.28, 1.33),
                    (s * x + 0.64, 1.16),
                ]
                for a, b in pairwise(points):
                    beam(*a, *b, -4.58, 0.021, STEEL, METAL)
                for cx, cy in points:
                    room.veil(cx, cy, -4.51, 0.106, 0.18, room.STAR)
                    disc(cx, cy, -4.55, 0.04, "cecfff", GLOW, 8)
            else:
                crystals(s * x, 0.06, -4.01, 0.984, "9e7dff")
            for i in range(9):
                disc(s * x + rnd(-1, 1), rnd(0.14, 2.11), -4.6, rnd(0.016, 0.043), ICE, GLOW, 6)
    if d == 36:
        for s in SIDES:
            beam(0.13, 0.94, s * 0.79, 0.04, -3.84, 0.119, brass)
        beam(-1.22, 0.42, 1.27, 1.54, -3.99, 0.35, brass, METAL)
        beam(-0.38, 0.81, 1.36, 1.58, -3.95, 0.56, "324769", METAL)
        for x in [-0.34, 0.9, 1.29]:
            beam(
                x + 0.12,
                0.989 + x * 0.46 - 0.27,
                x - 0.12,
                0.989 + x * 0.46 + 0.27,
                -3.91,
                0.124,
                brass,
                METAL,
            )
        disc(0.06, 0.994, -3.76, 0.224, brass)
        disc(0.06, 0.994, -3.71, 0.142, light, GLOW)
    elif d == 37:
        for s in SIDES:
            x = 0.94 * s
            disc(x, 0.91, -4.21, 0.643, ICE if s < 0 else "ffb679", GLOW)
            disc(x - 0.186 * s, 1.038, -4.138, 0.54, "18152b", STONE)
            arc(x, 0.91, -4.07, 0.733, 0.039, brass)
        gem(0, 0.09, -3.61, 0.14, 0.83, "f6ecff")
    elif d == 38:
        for i in range(20):
            x, y = rnd(-1.98, 1.91), rnd(0.07, 0.79)
            rod((x, 0, -3.93), (x + 0.12, y, -3.93), 0.016, brass)
            sun(x + 0.12, y, -3.9, rnd(0.08, 0.19), ICE, 5)
        for s in SIDES:
            gem(s * 0.32, 0.38, -3.71, 0.33, 1.32, "fcce69", s * 0.83)
        sun(0, 1.12, -4.08, 0.54, light, 7)
    elif d == 39:
        for y in [0.04, 1.55]:
            lathe((0, y, -3.82), [(0, 0.91), (0.115, 0.86)], brass, 14, METAL, 0.46)
        for s in SIDES:
            box(0.78 * s, 0, -3.91, 0.088, 1.63, 0.164, brass)
            for t in SIDES:
                beam(0, 0.86, 0.64 * s, 0.86 + t * 0.68, -3.87, 0.046, ICE, GLOW)
            plaque(
                [(-0.53, 0.86 + s * 0.596), (0.53, 0.86 + s * 0.596), (0, 0.86)],
                -3.93,
                0.08,
                "996eff",
                0.012,
                FLOW,
            )
        for i in range(23):
            disc(rnd(-0.61, 0.61), rnd(0.16, 1.55), -3.74, 0.025, light, GLOW, n=6)
    else:
        orrery()


def keep(x, z, w, h):
    for j in range(4):
        for k in [-1, 0, 1]:
            block(
                x + k * w / 3,
                h * j / 4,
                z,
                w / 3 - 0.014,
                h * 0.25 - 0.01,
                0.56,
                dye(room.trim, rnd(0.71, 1.03)),
            )
    for i in [-1, 0, 1]:
        box(x + w * 0.38 * i, h, z - 0.19, w * 0.25, 0.34, 0.61, room.stone)
    box(x, h - 0.21, z - 0.17, w + 0.14, 0.22, 0.66, room.trim)
    for i in [-1, 1]:
        box(x + i * w * 0.23, h * 0.39, z, 0.11, 0.45, 0.054, light, kind=GLOW)


def anchor(x, z):
    arc(x, 1.74, z, 0.242, 0.076, brass)
    beam(x, 0.14, x, 1.57, z, 0.163, STEEL, METAL)
    beam(x - 0.58, 1.29, x + 0.58, 1.29, z, 0.13, brass)
    arc(x, 1.11, z, 0.99, 0.139, STEEL, pi * 1.07, pi * 1.93)
    for s in SIDES:
        plaque(
            [(x + s * 0.64, 0.87), (x + s * 0.96, 1.13), (x + s * 1.12, 0.69)],
            z + 0.04,
            0.14,
            light,
            0.018,
            GLOW,
        )
        chain((x, 1.84, z - 0.12), (x + s * 1.87, 2.28, z - 0.18), 1.31)


def eye_relief(x, color):
    y = 0.863
    disc(x, y, -4.186, 0.756, iron)
    arc(x, y, -4.09, 0.744, 0.073, brass)
    for i in range(16):
        angle = i * tau / 16
        disc(x + 0.703 * cos(angle), y + 0.703 * sin(angle), -4.041, 0.031, "eec770", METAL, 7)
    outline = [
        (x + 0.915 * cos(a * pi / 12), y + 0.53 * sin(a * pi / 12) * abs(sin(a * pi / 12)) ** 0.32)
        for a in range(24)
    ]
    plaque(outline, -3.99, 0.118, "18182c", 0.031)
    for i in range(24):
        rod((*outline[i - 1], -3.92), (*outline[i], -3.92), 0.064, brass, METAL, 7)
    disc(x, y, -3.91, 0.454, dye(color, 0.58), IRIS)
    for i in range(32):
        a = i * tau / 32
        b = a + tau / 32
        shade = dye(color, 0.79 + 0.23 * cos(i * 2.91))
        facet = [(x + 0.421 * cos(t), y + 0.421 * sin(t), -3.87) for t in (a, b)]
        room.solid.face([*facet, (x, y, -3.72)], shade, IRIS, room.front)
    arc(x, y, -3.816, 0.461, 0.022, "daba71")
    gem(x, y - 0.413, -3.65, 0.109, 0.826, "110e1d", kind=STONE)
    disc(x - 0.119, y + 0.203, -3.61, 0.062, "edefcf", GLOW, 10)
    disc(x - 0.195, y + 0.11, -3.63, 0.026, "ede4ce", GLOW, 8)


def threshold(d):
    for s in SIDES:
        if d in [41, 44]:
            keep(s * 4.07, -4.09, 1.35, 1.57)
            keep(s * 6.41, -4.27, 1.61, 1.14)
            room.standard(s * 4.08, -3.92)
        else:
            for x in [3.92, 6.51]:
                for i in range(4):
                    spike(s * x + rnd(-0.63, 0.69), 0, -4.31, 0.29, rnd(0.53, 1.72), "4f3243", s * 0.49)
                if (s > 0) == (x > 5):
                    crystals(s * x, 0.07, -3.89, 1.18, light)
                else:
                    keep(s * x, -4.07, 1.16, 0.63)
                    room.rubble(s * x, -3.56, 0.32, 16)
                    for j in range(3):
                        spike(
                            s * x + 0.28 * (j - 1),
                            0.39,
                            -3.74,
                            0.173,
                            0.49 + 0.22 * j,
                            room.stone,
                            -0.23 * s,
                        )
    if d == 41:
        for s in SIDES:
            keep(s * 1.56, -4.02, 0.88, 1.68)
        arch(0, 0.61, -3.94, 1.02, 0.211, 11, room.trim)
        for i in range(-4, 5):
            box(i * 0.233, 0, -4.28, 0.211, 1.64 - 0.036 * i * i, 0.21, WOOD)
        for y in [0.35, 1.02]:
            box(0, y, -4.08, 2.28, 0.139, 0.136, iron)
        sun(0, 0.91, -3.92, 0.55, light)
    elif d == 42:
        for i in range(15):
            box(0.29 * (i - 7), 0.02, -4.06, 0.276, rnd(0.14, 0.24), 1.63, OAK)
        anchor(0, -3.8)
        for x in [-1.44, 1.44]:
            box(x, 0, -3.82, 0.26, 1.12, 0.32, WOOD)
            lathe((x, 0.99, -3.82), [(0, 0.24), (0.18, 0.25)], brass, 10, METAL)
    elif d == 43:
        for s in SIDES:
            for i in range(6):
                shard(
                    s * (0.19 + i * 0.27),
                    0.08,
                    -4.13 + 0.09 * i,
                    1.63 - 0.15 * i,
                    0.225,
                    s * 0.54,
                    light if i % 2 else "b670ef",
                )
        for i in range(5):
            gem(0.038 * sin(i), 0.14 + i * 0.346, -3.53, 0.121, 0.29, "ffeeab")
    elif d == 44:
        for s in SIDES:
            for i in range(5):
                x = s * (0.52 + 0.31 * i)
                beam(x - 0.18, 0.1 + 0.2 * i, x + 0.18, 0.1 + 0.2 * i, -3.89, 0.17, room.trim)
            beam(s * 0.41, 0.39, s * 2.06, 1.51, -4.09, 0.164, brass)
            chain((s * 1.92, 1.89, -3.87), (s * 0.43, 0.49, -3.87), 0.45)
        stream(0, 2.69, 0.24, light, -4.42)
        for i in range(-2, 3):
            block(i * 0.19, 1.29 + 0.24 * cos(i), -4.29, 0.19, 0.23, 0.22, room.trim)
    else:
        for s in SIDES:
            eye_relief(s * 1.03, light if s > 0 else ICE)
            chain((s * 0.59, 0.59, -3.67), (s * 2.56, 1.68, -3.76), 0.67)
            beam(s * 0.12, 0, s * 0.29, 1.82, -4.42, 0.18, iron, METAL)
            for i in range(3):
                spike(s * (0.2 + i * 0.14), 0, -3.48, 0.091, 0.29 - 0.071 * i, STEEL, s * 0.089)


def winged_seal():
    y = 0.982
    for s in SIDES:
        chain((s * 0.51, 1.46, -4.04), (s * 2.72, 2.31, -4.09), 1.15)
        for i in range(6):
            root = 1.27 - i * 0.151
            tip = 1.78 - i * 0.221
            span = 2.28 - i * 0.168
            z = -3.883 + i * 0.039
            feather = [
                (s * 0.53, root),
                (s * 1.21, root + 0.01),
                (s * span, tip),
                (s * (span - 0.12), tip - 0.268),
                (s * 1.09, root - 0.172),
                (s * 0.53, root - 0.18),
            ]
            plaque(feather, z, 0.116, dye("cc813b", 1.13 - 0.063 * i), 0.026, METAL)
            beam(s * 1.05, root - 0.086, s * (span - 0.107), tip - 0.089, z + 0.021, 0.037, "ffe693", GLOW)
        for j in range(3):
            spike(s * (1.42 + 0.145 * j), 0.0, -3.64, 0.135, 0.26 + 0.097 * j, iron, s * 0.04)
    disc(0, y, -3.75, 0.896, "21101a", STONE, 48)
    arc(0, y, -3.676, 0.885, 0.086, brass, count=48)
    arc(0, y, -3.645, 0.775, 0.034, "ff812a", kind=GLOW, count=48)
    for i in range(24):
        a = tau * i / 24
        tip = 0.714 if i % 2 == 0 else 0.526
        plaque(
            [(r * cos(a + t), y + r * sin(a + t)) for r, t in [(0.312, -0.079), (tip, 0), (0.312, 0.079)]],
            -3.61,
            0.09,
            "fac164",
            0.014,
            METAL,
        )
        disc(0.842 * cos(a), y + 0.842 * sin(a), -3.59, 0.026, "ffda78", GLOW, 7)
    disc(0, y, -3.56, 0.378, brass)
    disc(0, y, -3.517, 0.303, "ff9e2a", GLOW)
    gem(0, y - 0.285, -3.399, 0.143, 0.57, "fff2aa")
    room.veil(0, y, -3.29, 1.11, 1.04, room.AURA)
    for i in range(25):
        room.veil(rnd(-2.6, 2.6), rnd(-0.22, 0.75), -3.19, 0.027, 0.043, room.CINDERS)


def heart(d):
    for s in SIDES:
        for x in [3.95, 6.5]:
            x *= s
            if d == 46:
                r = 0.68 if abs(x) < 5 else 0.49
                with room.solid.rotating(x, 0.86, -s if r > 0.5 else s * 1.5):
                    gear(x, 0.86, -4.12, r)
                beam(x - 0.58, 0.09, x + 0.42, 1.73, -4.35, 0.145, iron, METAL)
            elif d == 47:
                tank(x, 1.14 if x < 0 else 1.35, HOT)
            elif d == 48:
                room.standard(x, -4.13)
                room.candles(x, 0.11, -3.89, 6)
            elif d == 49:
                arc(x, 1.08, -4.14, 0.61, 0.072, brass)
                gem(x, 0.61, -4, 0.23, 0.94, light)
            else:
                if (s > 0) == (abs(x) < 5):
                    room.standard(x, -4.27)
                    room.candles(x, 0.04, -3.74, 6)
                else:
                    room.pillar(x, -4.45, 0.78, True)
                    crystals(x - s * 0.31, 0.08, -3.77, 0.817, "e35338")
                    room.rubble(x, -3.63, 0.24, 15)
        for i in range(3):
            box(s * (1.65 + i * 0.18), 0, -4.37, 0.18, 1.3 + i * 0.4, 0.42, iron)
            box(s * (1.65 + i * 0.18), 0.65, -4.14, 0.069, 0.61 + i * 0.4, 0.041, light, kind=GLOW)
    if d == 46:
        for i in range(3):
            y = 0.05 + i * 0.535
            lathe(
                (0, y, -4.09), [(0, 0.72), (0.11, 0.87), (0.26, 0.85), (0.33, 0.69)], brass, 14, METAL, 0.82
            )
            lathe((0, y + 0.32, -4.09), [(0, 0.5), (0.215, 0.5)], light, 14, LAVA)
        for s in SIDES:
            chain((s * 0.45, 1.72, -3.52), (s * 1.63, 0.13, -3.75), 0.16)
    elif d == 47:
        for i in range(7):
            x = (i - 3) * 0.384
            r = 0.163
            y = 0.35 + abs(i - 3) * 0.32
            lathe((x, 0, -4.11), [(0, r), (y, r)], brass, 12, METAL)
            lathe((x, y, -4.11), [(0, r * 0.73), (1.78 - y, r * 0.73)], HOT, 12, LAVA)
            lathe((x, y, -4.11), [(0, 0.2), (0.11, 0.2)], iron, 12, METAL)
        sun(0, 1.07, -3.62, 0.82, "ffc950", 9)
    elif d == 48:
        for i in range(4):
            box(0, 0.101 * i, -4.14, 3.06 - 0.286 * i, 0.1, 1.84 - i * 0.27, room.trim)
        box(0, 0.4, -4.12, 1.44, 0.36, 0.84, room.stone)
        box(0, 0.76, -4.47, 1.46, 0.59, 0.17, "7e1527")
        for i in range(-3, 4):
            spike(i * 0.234, 1.29, -4.32, 0.138, 0.33 - abs(i) * 0.066, brass)
        for s in SIDES:
            box(s * 0.65, 0.61, -4.09, 0.211, 0.57, 0.76, brass)
            room.candles(s * 1.21, 0.245, -3.94, 3)
        room.skull(0, 0.77, -3.95, 0.219)
        for j in range(-2, 3):
            spike(0.095 * j, 1.1, -3.94, 0.072, 0.34 - 0.061 * abs(j), brass)
    elif d == 49:
        for i in range(-4, 5):
            x = i * 0.414
            y = 0.59 + 0.88 * cos(i * 0.42)
            disc(x, y, -4, 0.223, brass, n=12)
            disc(x, y, -3.94, 0.158, dark, STONE)
            gem(x, y - 0.13, -3.85, 0.092, 0.26, [ICE, HOT, "bf8afe"][i % 3])
        arc(0, 0.565, -3.83, 0.401, 0.067, brass)
        disc(0, 0.565, -3.91, 0.361, dark, STONE)
        for i in [-1, 1]:
            room.candles(i * 0.92, 0.12, -3.67, 4)
    else:
        winged_seal()


def border(group, d):
    for s in SIDES:
        x = s * 8.53
        for i in range(10):
            block(s * 9.49, 0, -4.74 + i * 0.92, 1.04, 0.81, 0.91, room.stone)
        room.brazier(x, -2.26)
        room.rubble(s * 8.6, -3.61, 0.31, 17)
        room.rubble(s * 8.86, 2.86, 0.23, 10)
        if group < 4:
            room.pillar(s * 8.91, -4.21, 3.12, group in (0, 1))
        for j in range(3):
            a = 2.45 + j * 0.115
            box(s * a, 0, -3.95, 0.147, rnd(0.4, 0.88), 0.4, room.trim)
        if group == 0:
            for k in range(4):
                room.foliage(s * (8.7 + k * 0.12), 2.18, -3.69, rnd(1, 2))
        if group in (1, 2):
            rails(s * 8.68, 0.48, 3.77, 1.68)
            chain((s * 8.99, 2.64, 3.65), (s * 7.58, 0.61, 3.7), 0.43)
            for y in [0, 0.94, 1.87]:
                box(s * 9.37, y, 3.35, 0.93, 0.95, 0.86, WOOD if group == 1 else iron)
                box(s * 9.37, y, 3.35, 1.03, 0.21, 0.96, brass)
        elif group >= 4:
            for j in range(6):
                spike(s * rnd(8.61, 9.52), 0, rnd(3.52, 4.02), 0.39, rnd(1.29, 4.72), room.stone, s * 0.3)
            crystals(s * 8.79, 1.02, 3.87, 0.84, light)
        if d % 5 == 0:
            room.brazier(s * 2.12, -3.65)
    if d % 5:
        room.lamps(2.14)
    if group in (0, 3):
        room.foreground()


BUILDERS = [waterworks, mine, forge, shrine, abyss, stars, threshold, heart]


def bake(depth, directory):
    group = (depth - 11) // 5
    global light
    room.stone, room.trim, paving, light = PALETTES[group]
    room.crypt = group == 0 or group >= 4
    room.variant = "depth"
    room.solid, room.fire, room.motes = room.Surface(), room.Surface(), room.Surface()
    seed(19117 + depth)
    # End the deep balconies at the coping so the distant scenery stays visible.
    # Both jointed creatures use planted feet on a horizontal reference plane.
    room.floor_tiles(first_row=-4 if group >= 4 else None, level=depth in (12, 18))
    colors = room.solid.data[2]
    original = "43495a" if room.crypt else "6c655b"
    scale = [a / b for a, b in zip(dye(paving), dye(original))]
    for i in range(0, len(colors), 4):
        for j in range(3):
            colors[i + j] *= scale[j]
    if group < 4:
        room.wall()
    else:
        horizon(group, depth)
    BUILDERS[group](depth)
    border(group, depth)
    room.drifting_dust()
    name = f"depths/floor_{depth:02d}"
    for key, surface in zip(["stone", "fire", "motes"], [room.solid, room.fire, room.motes]):
        pos = surface.data[0]
        for x, y, z in zip(pos[0::3], pos[1::3], pos[2::3]):
            if key != "motes" and y > 0 and -7 <= x <= 8 and -3 <= z <= 3:
                raise ValueError(f"{name} intrudes at {x}, {y}, {z}")
        surface.save(directory / (name + key))
    print(name, len(room.solid.data[-1]) // 3, flush=True)
    return name


if __name__ == "__main__":
    with TemporaryDirectory() as folder:
        tmp = Path(folder)
        (tmp / "depths").mkdir()
        Path("assets/production/dungeon_rooms/depths").mkdir(parents=True, exist_ok=True)
        numbers = list(map(int, sys.argv[2:])) or range(11, 51)
        if not all(11 <= d <= 50 for d in numbers):
            raise ValueError("Depth must be 11..50")
        levels = [bake(d, tmp) for d in numbers]
        script = tmp / "pack.gd"
        script.write_text(room.PACK, encoding="utf-8")
        subprocess.run(
            [sys.argv[1], "--headless", "--audio-driver", "Dummy", "--script", str(script), "--", *levels],
            env=dict(os.environ, APPDATA=folder),
            check=True,
            timeout=180,
        )
        for name in levels:
            if not Path("assets/production/dungeon_rooms", name + ".res").is_file():
                raise RuntimeError(f"Missing mesh {name}")
