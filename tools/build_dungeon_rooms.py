"""Run py tools/build_dungeon_rooms.py PATH_TO_GODOT from the project root."""

import os
import subprocess
import sys
from array import array
from contextlib import contextmanager
from itertools import pairwise
from math import cos, pi, sin, sqrt, tau
from pathlib import Path
from random import choice, random, seed
from random import uniform as rnd
from tempfile import TemporaryDirectory

PACK = """extends SceneTree

func _initialize() -> void:
    for room in OS.get_cmdline_user_args():
        var mesh := ArrayMesh.new()
        for key in ["stone", "fire", "motes"]:
            var arrays := []
            arrays.resize(Mesh.ARRAY_MAX)
            var file := FileAccess.open(get_script().resource_path.get_base_dir().path_join(room + key), FileAccess.READ)
            arrays[Mesh.ARRAY_VERTEX] = file.get_buffer(file.get_32() * 4).to_vector3_array()
            arrays[Mesh.ARRAY_NORMAL] = file.get_buffer(file.get_32() * 4).to_vector3_array()
            arrays[Mesh.ARRAY_COLOR] = file.get_buffer(file.get_32() * 4).to_color_array()
            arrays[Mesh.ARRAY_TEX_UV] = file.get_buffer(file.get_32() * 4).to_vector2_array()
            arrays[Mesh.ARRAY_INDEX] = file.get_buffer(file.get_32() * 4).to_int32_array()
            if file.get_position() < file.get_length():
                arrays[Mesh.ARRAY_TEX_UV2] = file.get_buffer(file.get_32() * 4).to_vector2_array()
            mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
            mesh.surface_set_name(mesh.get_surface_count()-1, key)
        if ResourceSaver.save(mesh, "res://assets/production/dungeon_rooms/" + room + ".res", ResourceSaver.FLAG_COMPRESS) != OK:
            quit(1)
            return
    quit()
"""


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def add(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def mul(a, k):
    return tuple(i * k for i in a)


def dot(a, b):
    return sum(x * y for x, y in zip(a, b))


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def norm(a):
    return mul(a, 1 / max(sqrt(dot(a, a)), 1e-8))


def mean(poly):
    return tuple(sum(p) / len(p) for p in zip(*poly))


def dye(c, k=1):
    return mul(bytes.fromhex(c) if isinstance(c, str) else c, k)


up = (0, 1, 0)
front = (0, 0, 1)
iron, brass, rust = "423934", "bc8a45", "904a2a"
bone, dark = "d9c6a1", "171521"
STONE, METAL, FLOOR, GREEN, CLOTH, SOUL = range(6)


class Surface:
    def __init__(self):
        self.data = [array(t) for t in "ffffI"]
        self.pivots = array("f")

    @contextmanager
    def rotating(self, x, y, rpm):
        """Encode the signed speed in UV.y and the pivot in UV2 for this run of stone vertices."""
        uv = self.data[3]
        start = len(uv)
        yield
        count = (len(uv) - start) // 2
        uv[start + 1 :: 2] = array("f", [rpm]) * count
        self.pivots.extend(array("f", [0]) * (start - len(self.pivots)))
        self.pivots.extend(array("f", [x, y]) * count)

    def face(self, pts, c, kind=STONE, out=up, uv=None):
        n = norm(cross(sub(pts[1], pts[0]), sub(pts[2], pts[0])))
        if dot(n, n) < 0.5:
            return
        flip = dot(n, out) > 0
        if not flip:
            n = mul(n, -1)
        pos, normal, color, tex, idx = self.data
        start = len(pos) // 3
        rgb = tuple(min(1, v / 255) for v in dye(c))
        for i, p in enumerate(pts):
            pos.extend(p)
            normal.extend(n)
            color.extend((*rgb, 1))
            tex.extend(uv[i] if uv else (kind, 0))
            if i >= 2:
                idx.extend((start, start + i, start + i - 1) if flip else (start, start + i - 1, start + i))

    def save(self, path):
        buffers = self.data
        if self.pivots:
            self.pivots.extend(array("f", [0]) * (len(self.data[3]) - len(self.pivots)))
            buffers = [*buffers, self.pivots]
        with path.open("wb") as f:
            for data in buffers:
                f.write(len(data).to_bytes(4, "little"))
                data.tofile(f)


def join(a, b, c, kind=STONE):
    center = mean(a + b)
    for i in range(len(a)):
        q = [a[i - 1], a[i], b[i], b[i - 1]]
        solid.face(q, c, kind, sub(mean(q), center))


def ring(p, r, n, angle=0, ratio=1):
    return [
        (p[0] + r * cos(angle + i * tau / n), p[1], p[2] + ratio * r * sin(angle + i * tau / n))
        for i in range(n)
    ]


def lathe(p, profile, c, n=10, kind=STONE, ratio=1, angle=0):
    last = None
    for h, r in profile:
        row = ring(add(p, (0, h, 0)), r, n, angle, ratio)
        if last:
            join(last, row, c, kind)
        last = row
    solid.face(last, dye(c, 1.09), kind)


def prism(poly, vec, c, bevel=0.025, kind=STONE):
    bottom = [sub(p, vec) for p in poly]
    if bevel:
        center = mean(poly)
        lid = [add(p, mul(norm(sub(center, p)), bevel * 1.35)) for p in poly]
        shoulder = [sub(p, mul(norm(vec), bevel * 0.68)) for p in poly]
        join(shoulder, lid, dye(c, 1.21), kind)
        poly = lid
    else:
        shoulder = poly
    join(bottom, shoulder, dye(c, 0.87), kind)
    solid.face(poly, c, kind, vec)


def box(x, y, z, w, h, d, c, b=0.026, angle=0, kind=STONE):
    points = [
        (x + u * cos(angle) - v * sin(angle), y + h, z + v * cos(angle) + u * sin(angle))
        for u, v in [(-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2)]
    ]
    prism(points, (0, h, 0), c, b, kind)


def rod(a, b, r, c, kind=METAL, n=6):
    axis = norm(sub(b, a))
    u = norm(cross(axis, up if abs(axis[1]) < 0.95 else front))
    v = cross(axis, u)
    offsets = [add(mul(u, r * cos(tau * i / n)), mul(v, r * sin(tau * i / n))) for i in range(n)]
    join([add(a, i) for i in offsets], [add(b, i) for i in offsets], c, kind)


def plaque(poly, z, depth, c, b=0.018, kind=STONE):
    prism([(x, y, z) for x, y in poly], (0, 0, depth), c, b, kind)


def block(x, y, z, w, h, d, c, b=0.034):
    chip = min(w * 0.19, h * 0.23)
    l, r = x - w * 0.5, x + w * 0.5
    a, e, f, g = [rnd(0.1, 1) * chip for _ in range(4)]
    plaque(
        [
            (l + a, y),
            (r - e, y),
            (r, y + e),
            (r, y + h - f),
            (r - f, y + h),
            (l + g, y + h),
            (l, y + h - g),
            (l, y + a),
        ],
        z,
        d,
        c,
        b,
    )


def arch(x, y, z, r, w, num, c, broken=False):
    for i in range(num):
        if broken and num * 0.36 < i < num * 0.58:
            continue
        key = i == num // 2
        a, b = pi * (i + 0.012) / num, pi * (i + 0.988) / num
        inner, outer = r - (0.065 if key else 0), r + w + (0.09 if key else rnd(-0.02, 0.02))
        poly = [
            (x + cos(t) * s, y + sin(t) * s) for t, s in [(a, inner), (a, outer), (b, outer), (b, inner)]
        ]
        plaque(poly, z + (0.08 if key else rnd(-0.018, 0.018)), 0.49, dye(c, rnd(0.78, 1.13)), 0.032)


def floor_tiles(first_row=None, level=False):
    # Under planted feet, fill the seams just below the lids to keep a dark joint without a drop.
    box(0, -0.26, 1.76, 23, 0.25975 if level else 0.18, 10, "292528", 0)
    runner = variant == "boss" and not crypt
    channel = variant == "drain"
    if runner or channel:
        width = 3.36 if runner else 2.29
        box(0, -0.025, 0.38, width, 0.025, 7.24, stone, 0, kind=FLOOR)
    if first_row is None:
        first_row = -5 if crypt else -3
    for j in range(first_row, 5):
        z = j * 1.08
        x = -11 - rnd(0, 1.3)
        while x < 10:
            w = rnd(1.8, 2.58) if crypt else rnd(1.07, 2.56)
            tint = dye("43495a" if crypt else "6c655b", rnd(0.91, 1.075))
            a, b, d, e = [rnd(0.018, 0.125) for _ in range(4)]
            l, r, t, u = x + 0.009, x + w - 0.009, z + 0.008, z + 1.072
            pts = [
                (l + a, t),
                (r - b, t),
                (r, t + b),
                (r, u - d),
                (r - d, u),
                (l + e, u),
                (l, u - e),
                (l, t + a),
            ]
            parts = [pts]
            if random() < (0.045 if crypt else 0.46):
                f, g = rnd(0.25, 0.74), rnd(0.25, 0.74)
                seam = [
                    (x + w * f, t),
                    (x + w * (f * 0.45 + g * 0.55) + rnd(-0.28, 0.28), z + rnd(0.3, 0.79)),
                    (x + w * g, u),
                ]
                parts = [pts[:1] + seam + pts[5:], pts[1:5] + seam[::-1]]
            for part in parts:
                h = rnd(-0.014, 0) - (0.008 if runner or channel else 0)
                if level:
                    h = 0
                prism(
                    [(px, h, pz) for px, pz in part],
                    (0, 0.19, 0),
                    dye(tint, rnd(0.97, 1.03)),
                    0.018 if level else 0.033,
                    FLOOR,
                )
            x += w


def rubble(x, z, size, count):
    for i in range(count):
        s = size * rnd(0.15, 1) / (1 + i * 0.17)
        a, b = x + rnd(-0.67, 0.67), z + rnd(-0.27, 0.27)
        c = dye(stone, rnd(0.56, 1.14))
        v = ring((a, -0.025, b), s, 6, rnd(0, 3), rnd(0.56, 1.1))
        top = [(p[0] + rnd(-0.2, 0.2) * s, rnd(0.44, 1.29) * s, p[2]) for p in v]
        cap = [add(mul(p, 0.64), mul((a, s, b), 0.36)) for p in top]
        join(v, top, dye(c, 0.74))
        join(top, cap, c)
        for k in range(6):
            solid.face([cap[k - 1], cap[k], mean(cap)], dye(c, 1.06))


def flame(x, y, z, h):
    phase = rnd(0, tau)
    for k, offset in enumerate([0, -0.16, 0.15, 0.02]):
        if h < 0.3 and k in (1, 2):
            continue
        height = h * [1, 0.61, 0.47, 0.59][k]
        center = (x + offset * h, y, z + (0.15 * h if k == 3 else 0))
        last, prev = None, 0
        for t, r in [(0, 0.096), (0.21, 0.185), (0.48, 0.14), (0.81, 0.052), (1, 0.003)]:
            row = ring(add(center, (height * 0.08 * sin(t * 5 + k), height * t, 0)), height * r, 7)
            if last:
                for i in range(7):
                    fire.face(
                        [last[i - 1], last[i], row[i], row[i - 1]],
                        (255 if k == 3 else 0, height * 255, 0),
                        uv=[(prev, phase + k)] * 2 + [(t, phase + k)] * 2,
                    )
            last, prev = row, t

    def sprite(p, s, mode):
        uv = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
        pts = [add(p, (a * s, b * s * 0.857, -b * s * 0.514)) for a, b in uv]
        motes.face(pts, (mode, rnd(0, 255), h * 255), out=front, uv=uv)

    sprite((x, y + h * 0.34, z + h * 0.19), h * 1.15, 0)
    if h > 0.3:
        for _ in range(16):
            sprite((x + rnd(-0.18, 0.18), y + 0.12, z + rnd(-0.12, 0.12)), rnd(0.01, 0.027), 255)


MIST, SHAFT, SPRAY, BUBBLE, CINDERS, AURA, STAR, STEAM = range(8)


def veil(x, y, z, w, h, effect, lean=0):
    corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    pts = [(x + a * w + b * lean, y + b * h * 0.857, z - b * h * 0.514) for a, b in corners]
    motes.face(pts, (128, rnd(0, 255), effect), out=front, uv=corners)


def drifting_dust():
    corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    if crypt and variant in ("base", "boss", "altar", "ossuary"):
        for i in range(23):
            x = rnd(-1.54, 1.54)
            s = rnd(0.013, 0.036)
            motes.face(
                [(x + a * s, 1.01 + b * s, -3.11) for a, b in corners],
                (255, rnd(0, 255), 0),
                out=front,
                uv=corners,
            )
        for i in range(4):
            x = -0.76 + i * 0.51
            motes.face(
                [(x + a * 0.44, 1.51 + b * 0.58, -3.24) for a, b in corners],
                (17, rnd(0, 255), 255),
                out=front,
                uv=corners,
            )
        for i in range(9):
            x = rnd(-1.6, 1.6)
            h = rnd(0.19, 0.62)
            motes.face(
                [(x + a * 0.51, 0.97 + b * h, -3.16) for a, b in corners],
                (79, rnd(0, 255), 255),
                out=front,
                uv=corners,
            )
    elif not crypt and variant in ("base", "corridor", "stairs", "colonnades"):
        for x, w in [(-0.82, 0.62), (-0.13, 0.11), (0.71, 0.43), (0.33, 0.07)]:
            motes.face(
                [(x + a * w + b * 1.34, 2.31 + b * 2.31, -3.19) for a, b in corners],
                (30, rnd(0, 255), 255),
                out=front,
                uv=corners,
            )
    for i in range(82):
        x = rnd(-9.2, 9.2)
        y = rnd(0.15, 1.94)
        z = rnd(-3.9, -3.2)
        uv = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
        s = rnd(0.012, 0.036)
        mode = 165
        if i < 13:
            x = i * 1.53 - 9.18
            y = 0.17
            s = rnd(1.31, 2.18)
            mode = 83
        pts = [(x + a * s, y + b * s * (0.26 if mode == 83 else 1), z) for a, b in uv]
        motes.face(pts, (mode, rnd(0, 255), 0), out=front, uv=uv)
    if variant != "depth":
        if crypt:
            for x in [-7.15, -3.9, 1.05, 5.74]:
                veil(x, 0.14, -3.11, rnd(1.1, 2.6), rnd(0.18, 0.39), MIST)
            for i in range(11):
                veil(rnd(-7, 7), rnd(0.1, 0.69), -3.23, 0.037, 0.045, BUBBLE)
        elif variant in ("corridor", "stairs", "colonnades", "base", "pool"):
            for x, w in [(-0.6, 0.54), (0.14, 0.18), (0.5, 0.05), (1.15, 0.32)]:
                veil(x, 1.12, -3.35, w, 1.62, SHAFT, 1.26)
        else:
            veil(-5.43, 1.21, -3.33, 0.71, 1.67, SHAFT, 0.91)
            veil(-6.28, 1.21, -3.33, 0.14, 1.67, SHAFT, 0.91)
        for sign in [-1, 1]:
            veil(sign * 8.42, 1.28, -1.96, 1.15, 1.32, AURA)
        if variant in ("pool", "drain"):
            for i in range(24):
                veil(rnd(-0.77, 0.77), 0.07, -3.16, 0.03, 0.038, SPRAY)


def brazier(x, z, base=0):
    box(x, base, z, 0.7, 0.12, 0.69, trim)
    lathe(
        (x, base, z),
        [(0.1, 0.34), (0.2, 0.34), (0.29, 0.228), (0.67, 0.2), (0.71, 0.29), (0.77, 0.29)],
        stone,
        8,
    )
    lathe(
        (x, base, z),
        [(0.73, 0.24), (0.78, 0.185), (0.88, 0.32), (1.02, 0.36), (1.07, 0.38)],
        iron,
        10,
        METAL,
    )
    for y, r in [(0.32, 0.238), (0.65, 0.231), (0.92, 0.35), (1.04, 0.388)]:
        lathe((x, base + y, z), [(0, r), (0.04, r)], brass, 10, METAL)
    for i in range(10):
        a = tau * i / 10
        rod(
            (x + 0.29 * cos(a), base + 0.87, z + 0.29 * sin(a)),
            (x + 0.42 * cos(a), base + 1.18, z + 0.42 * sin(a)),
            0.025,
            iron,
        )
    for i in range(5):
        flame(x + rnd(-0.15, 0.15), base + 1.06, z + rnd(-0.12, 0.12), rnd(0.36, 0.62))
    flame(x, base + 1.05, z, 0.87)


def pillar(x, z, h, ruined=False):
    for y, s, d, c in [(0, 1.3, 0.15, stone), (0.15, 1.18, 0.16, trim), (0.31, 0.99, 0.18, stone)]:
        box(x, y, z, s, d, s, c, 0.047)
    lathe((x, 0.48, z), [(0, 0.54), (0.11, 0.54), (0.16, 0.47), (0.26, 0.44)], trim, 12)
    for i in range(max(1, round((h - 0.74) / 0.64))):
        count = max(1, round((h - 0.74) / 0.64))
        y = 0.74 + (h - 0.74) * i / count
        length = (h - 0.74) / count
        c = dye(trim, rnd(0.78, 1.05))
        row = ring((x, y, z), 0.431, 16)
        shoulder = ring((x, y + 0.04, z), 0.45, 16)
        join(row, shoulder, c)
        top = ring((x, y + length - 0.01, z), 0.444, 16)
        if ruined and i == count - 1:
            top = [(a, b + 0.55 * (a - x) + rnd(-0.1, 0.11), d) for a, b, d in top]
        join(shoulder, top, c)
        solid.face(top, dye(c, 1.25))
        if not ruined:
            for k in range(9):
                a = k * pi / 8
                rod(
                    (x + 0.44 * cos(a), y + 0.02, z + 0.44 * sin(a)),
                    (x + 0.44 * cos(a), y + length, z + 0.44 * sin(a)),
                    0.029,
                    dye(c, 1.11),
                    STONE,
                )
    if not ruined:
        lathe((x, h - 0.08, z), [(0, 0.47), (0.12, 0.5), (0.21, 0.58)], trim, 12)
        box(x, h + 0.13, z, 1.24, 0.19, 1.24, trim)


def foliage(x, y, z, length, wall=True):
    tip = (x, y, z)
    for i in range(int(length * 10)):
        a = i * 0.51 + x
        p = (
            (x + 0.11 * sin(a), y - i * 0.1, z + 0.034 * sin(i * 0.32))
            if wall
            else (x + 0.2 * sin(a), y + 0.14 * sin(i * 0.34), z + i * 0.074)
        )
        if i:
            rod(tip, p, 0.018, "52452a", GREEN, 4)
        tip = p
        for side in [-1, 1]:
            s = side * rnd(0.075, 0.19)
            end = add(p, (s * 1.4, rnd(-0.21, 0.025) if wall else rnd(0.06, 0.21), rnd(0.07, 0.19)))
            mid = add(mul(add(p, end), 0.5), (0, 0.025, 0.05))
            perp = (abs(s) * 0.41, s * 0.64, 0)
            c = choice(["526633", "86943c", "394b2a", "647931", "849043", "476036"])
            solid.face([p, add(mid, perp), end], c, GREEN, front)
            solid.face([p, sub(mid, perp), end], dye(c, 0.77), GREEN, front)


def standard(x, z):
    def point(u, v):
        return x + u, v, z + 0.058 * sin(u * 15) + 0.041 * cos(u * 8 + v)

    for i in range(12):
        a, b = (i - 6) * 0.08, (i - 5) * 0.08
        y = 0.39 + abs(a) * 0.82 + rnd(-0.14, 0.18)
        c = "8e2521" if i not in [1, 10] else "b18040"
        solid.face([point(a, y), point(b, y + 0.09), point(b, 3.3), point(a, 3.3)], c, CLOTH, front)
    for a in range(8):
        angle = a * pi / 4
        pt = lambda r, t: (x + r * sin(t), 1.36 + r * cos(t))
        plaque(
            [pt(0.126, angle - 0.5), pt(0.4 if a % 2 == 0 else 0.26, angle), pt(0.126, angle + 0.5)],
            z + 0.11,
            0.01,
            "e2af5c",
            0,
            CLOTH,
        )


def roots(origin, target, radius):
    a = origin
    for i in range(1, 13):
        t = i / 12
        b = add(
            add(mul(origin, 1 - t), mul(target, t)),
            (0.15 * sin(t * 10), 0.079 * sin(20 * t), 0.11 * sin(t * 7)),
        )
        rod(a, b, radius * (1.09 - t), choice(["413522", "483826", "382d21"]), GREEN)
        a = b


def colonnade():
    # The open arch looks down into a flooded lower court.
    box(0, -4.81, -10, 8, 0.12, 9, "193742")
    box(0, -5, -12.4, 9, 8, 0.3, "374d5a")
    for x, z in [(-1.07, -7.1), (1.21, -7.1), (-0.32, -9.55), (1.56, -9.55), (-1.9, -9.55)]:
        lathe(
            (x, -4.7, z),
            [
                (0, 0.4),
                (1, 0.36),
                (1.2, 0.24),
                (3.68, 0.24),
                (3.74, 0.32),
                (3.93, 0.35),
                (4.04, 0.31),
                (6, 0.27),
            ],
            stone,
            10,
        )
        box(x, -0.98, z, 0.72, 0.16, 0.72, trim)
    arch(0.07, -0.82, -6.87, 0.89, 0.27, 13, trim)
    for j in range(-3, 4):
        x = j * 0.28
        h = -1.52 - 0.18 * cos(4 * j)
        rod((x, h, -7.31), (x, -0.01, -7.31), 0.022, iron)
        lathe((x, h - 0.16, -7.31), [(0, 0.004), (0.165, 0.067), (0.19, 0.033)], iron, 5, METAL)
    box(0, -0.99, -7.29, 1.98, 0.07, 0.07, iron, 0.01)
    for i in range(8):
        box(0, -0.24 - i * 0.105, -3.44 - i * 0.4, 3.21, 0.245, 0.409, dye(trim, 0.94 - i * 0.048), 0.063)
        box(0, -0.1 - i * 0.105, -3.6 - i * 0.4, 2.91, 0.123, 0.086, dye(trim, 1.19 - i * 0.076), 0.016)
    for side in [-1, 1]:
        box(side * 5.89, -0.37, -4.74, 8.7, 0.37, 3.04, stone)
        for i in range(6):
            block(side * 1.53, -0.11 - i * 0.105, -3.26 - i * 0.44, 0.31, 0.39, 0.45, trim)
    for x in [-1.27, 1.27]:
        rod((x, -0.36, -4.88), (x, 0.2, -4.82), 0.061, iron)
        lathe((x, 0.13, -4.82), [(0, 0.093), (0.158, 0.18), (0.2, 0.17)], brass, 8, METAL)
        flame(x, 0.326, -4.82, 0.49)
    arch(0, 0.26, -4.03, 1.49, 0.47, 17, trim, True)
    for x in [-0.87, -0.64, 0.29, 0.43, 0.68]:
        foliage(x, 2.48, -4.35, rnd(0.79, 1.48))
    for x in [-1.55, -1.36, -1.08, 1.74]:
        foliage(x, 2.42, -3.95, rnd(1.0, 1.56))


def foreground():
    for side in [-1, 1]:
        x = side * 9.59
        lathe(
            (x, 0, 3.55),
            [
                (0, 0.86),
                (0.64, 0.86),
                (0.72, 0.83),
                (0.86, 0.72),
                (1.11, 0.72),
                (1.19, 0.77),
                (1.31, 0.77),
                (1.42, 0.62),
                (2.96, 0.62),
                (3.11, 0.71),
                (3.29, 0.71),
                (3.38, 0.62),
                (7.6, 0.62),
            ],
            trim,
            12,
        )
        for k in range(7):
            a = k * pi / 6
            rod(
                (x + 0.62 * cos(a), 1.39, 3.55 + 0.62 * sin(a)),
                (x + 0.62 * cos(a), 3, 3.55 + 0.62 * sin(a)),
                0.055,
                stone,
                STONE,
            )
        if crypt:
            chain((side * 9.04, 2.71, 3.88), (side * 7.62, 0.44, 4.01), 0.37)
            for j in range(7):
                pole = 8.82 - j * 0.46
                lathe(
                    (side * pole, 0, 3.89),
                    [(0, 0.079), (0.58, 0.059), (0.62, 0.114), (0.86 if j < 3 else 0.63, 0.01)],
                    iron,
                    6,
                    METAL,
                )
        else:
            for i in range(4):
                roots((x, 3.65, 4.09), (side * rnd(7.55, 8.92), 0.07, 3.89), rnd(0.075, 0.18))
                foliage(side * rnd(8.68, 9.28), rnd(3.51, 4.12), 4.21, rnd(1.22, 2.83))


def ruins():
    for sign in [-1, 1]:
        for j in range(8):
            x = 1.59
            while x < 10:
                w = rnd(0.69, 1.54)
                block(
                    sign * (x + w * 0.5),
                    j * 0.51,
                    -4.79 + rnd(-0.1, 0.06),
                    w - 0.016,
                    0.503,
                    0.66,
                    dye(stone, rnd(0.68, 1.08)),
                )
                x += w
        box(sign * 5.8, -0.07, -4.68, 8.43, 0.26, 0.57, stone)
        box(sign * 5.8, 0.19, -4.68, 8.43, 0.11, 0.7, trim)
        block(sign * 1.75, 0, -4.05, 0.55, 0.32, 0.74, trim)
        pillar(sign * 2.39, -4.24, 2.8)
        pillar(sign * 5.43, -4.16, 1.39 if sign < 0 else 1.07, True)
        pillar(sign * 8.57, -4.11, 2.74)
        if sign < 0:
            standard(-7.51, -4.44)
        else:
            for offset in [-0.25, 0, 0.21]:
                roots((7.7 + offset, 2.8, -4.18), (5.59 + offset, 0.08, -3.54), 0.2)
        for i in range(4):
            roots((sign * 2.86, 3.1, -3.99), (sign * (2.2 + i * 0.52), 0.2, -3.65), 0.13)
        brazier(sign * 8.49, -2.22, 0.19)
        box(sign * 8.52, 0, -2.22, 0.96, 0.19, 1.3, stone)
        for x in [2.05, 3.2, 4.71, 5.81, 7.92, 8.6]:
            rubble(x * sign, -3.85, rnd(0.26, 0.49), 22)
        for x in [2.55, 3.0, 4.38, 7.81, 8.35]:
            foliage(x * sign, rnd(2.1, 2.6), -3.65 if x in [1.64, 2.55, 8.35] else -4.34, rnd(0.77, 2.8))
        for x in [2.11, 2.91, 3.14, 4, 5.15, 6.3, 6.6, 7.8, 8.5]:
            foliage(sign * x, 0.11, -4.1, rnd(0.65, 1.02), False)
        for i in range(9):
            box(sign * 9.55, -0.02, -4 + i * 0.97, 1.05, 0.65, 0.96, stone)
        rubble(sign * 8.92, 2.51, 0.23, 32)
        for i in range(6):
            foliage(sign * rnd(8.38, 9.21), 0.09, rnd(1.92, 2.66), 1.11, False)
    for side in [-1, 1]:
        for x in [6.15, 7.28, 7.91, 8.3]:
            rubble(x * side, 3.72, 0.35, 14)
            foliage(x * side, 0.25, 3.21, 0.95, False)
    colonnade()
    for x in [-4.1, 5.03]:
        for j in range(3):
            box(x + j * 0.16, 0.27 * j, -3.83, 0.97, 0.32, 0.72, dye(stone, 1.03), 0.066, rnd(-0.32, 0.32))


def skull(x, y, z, s):
    p = (x, y, z)
    lathe(
        p,
        [
            (0, 0.47 * s),
            (0.42 * s, 0.59 * s),
            (0.68 * s, 0.86 * s),
            (1.24 * s, 0.93 * s),
            (1.59 * s, 0.68 * s),
            (1.75 * s, 0.36 * s),
        ],
        bone,
        9,
        ratio=0.83,
    )
    for sign in [-1, 1]:
        eye = [
            (x + s * (sign * 0.37 + 0.25 * cos(a * 0.7854)), y + s * (0.91 + 0.27 * sin(a * 0.7854)))
            for a in range(8)
        ]
        plaque(eye, z + s * 0.765, s * 0.22, "181217", 0)
    plaque(
        [(x - s * 0.12, y + s * 0.38), (x + s * 0.12, y + s * 0.38), (x, y + s * 0.77)],
        z + s * 0.78,
        s * 0.42,
        "281821",
        0,
    )
    for i in range(-2, 3):
        box(x + i * s * 0.194, y, z + s * 0.45, 0.145 * s, 0.34 * s, 0.19 * s, bone, 0)


def chain(a, b, sag):
    vec = sub(b, a)
    n = int((sqrt(dot(vec, vec)) + sag * 0.63) / 0.156)
    for i in range(n):
        t = i / (n - 1)
        p = add(add(a, mul(vec, t)), (0, -4 * t * (1 - t) * sag, 0))
        axis = norm(add(vec, (0, 4 * sag * (2 * t - 1), 0)))
        side = norm(add(cross(axis, front), mul(front, 0.22 if i % 2 else 1.88)))
        color = choice([rust, "83573c", "5d392b", "b86533"])
        loop = []
        for j in range(10):
            angle = j * tau / 10
            loop.append(add(p, add(mul(axis, 0.109 * cos(angle)), mul(side, 0.056 * sin(angle)))))
        for j in range(10):
            rod(loop[j - 1], loop[j], 0.021, color, n=4)


def candle(x, y, z, h):
    r = rnd(0.048, 0.079)
    lathe((x, y, z), [(0, r * 1.33), (0.038, r), (h, r)], "edce99", 8)
    for tilt in [1.12, 1.93, 2.68]:
        side = (x + r * cos(tilt), z + r * sin(tilt))
        drop = h * (0.43 + 0.36 * sin(x * 19 + tilt * 7))
        rod((side[0], y + h, side[1]), (side[0], y + h - drop, side[1]), 0.014, "ebd2a7", STONE, 5)
    flame(x, y + h, z, rnd(0.137, 0.249))


def candelabra(x, z):
    lathe(
        (x, 0, z),
        [
            (0, 0.31),
            (0.1, 0.31),
            (0.25, 0.13),
            (0.34, 0.09),
            (0.75, 0.066),
            (0.87, 0.16),
            (0.99, 0.082),
            (1.39, 0.06),
        ],
        brass,
        9,
        METAL,
    )
    for i in range(-1, 2):
        top = 1.39 - 0.145 * abs(i)
        a = (x, 0.73, z)
        for j in range(1, 6):
            t = j / 5
            b = (x + i * 0.274 * sin(t * pi * 0.5), 0.73 + (top - 0.73) * t * t, z)
            rod(a, b, 0.037, brass)
            a = b
        lathe(a, [(0, 0.065), (0.08, 0.133), (0.125, 0.133)], brass, 8, METAL)
        candle(a[0], top + 0.12, z, rnd(0.22, 0.41))


def tomb():
    for y, w, h, d, c in [
        (0, 3.65, 0.15, 1.68, stone),
        (0.15, 3.44, 0.13, 1.52, trim),
        (0.28, 3.21, 0.1, 1.34, brass),
        (0.38, 3.14, 0.54, 1.25, stone),
        (0.92, 3.29, 0.09, 1.35, brass),
        (1.01, 3.47, 0.15, 1.51, stone),
        (1.16, 3.21, 0.105, 1.26, stone),
        (1.265, 2.98, 0.08, 1.06, stone),
    ]:
        box(0, y, -4.06, w, h, d, c, 0.036, kind=METAL if c == brass else STONE)
    plaque([(-1.51, 0.96), (1.53, 0.96), (1.53, 1.07), (-1.51, 0.986)], -3.36, 0.06, "99ffff", 0, SOUL)
    for side in [-1, 1]:
        for x in [0.91, 1.36]:
            for i in range(3):
                box(side * x, 0.46 + i * 0.139, -3.331, 0.064, 0.082, 0.055, "99ffff", 0.01, kind=SOUL)
        chain((side * 1.27, 1.42, -4.01), (side * 1.26, 0.28, -3.19), 0.19)
    for i in range(-3, 4):
        x = i * 0.438
        plaque(
            [(x - 0.19, 0.43), (x + 0.19, 0.43), (x + 0.19, 0.72), (x, 0.89), (x - 0.19, 0.72)],
            -3.411,
            0.048,
            dark,
            0.016,
        )
        for side in [-1, 1]:
            rod((x + side * 0.19, 0.39, -3.376), (x + side * 0.19, 0.88, -3.376), 0.029, brass)
        if i:
            plaque(
                [(x - 0.055, 0.668), (x, 0.81), (x + 0.055, 0.668), (x, 0.51)],
                -3.364,
                0.042,
                brass,
                0,
                METAL,
            )
    for sign in [-1, 1]:
        for i in range(4):
            y = 0.89 - i * 0.085
            plaque(
                [
                    (sign * 0.12, y),
                    (sign * (0.93 - i * 0.152), y + 0.12),
                    (sign * (0.77 - i * 0.152), y + 0.016),
                    (sign * 0.12, y - 0.091),
                ],
                -3.305,
                0.05,
                brass,
                0.015,
                METAL,
            )
    skull(0, 0.47, -3.29, 0.272)
    # Recumbent sword, raised guard and pommel.
    prism(
        [
            (-0.68, 1.38, -4.2),
            (1, 1.38, -4.16),
            (1.39, 1.38, -4.06),
            (1, 1.38, -3.96),
            (-0.68, 1.38, -3.92),
        ],
        (0, 0.05, 0),
        "a4b6bd",
        0.025,
        METAL,
    )
    rod((-0.67, 1.39, -4.06), (1.16, 1.39, -4.06), 0.027, brass)
    rod((-1.33, 1.41, -4.06), (-0.67, 1.41, -4.06), 0.072, iron)
    rod((-0.67, 1.41, -4.47), (-0.67, 1.41, -3.65), 0.077, brass)
    for x in [-1.32, -0.67]:
        lathe((x, 1.34, -4.06), [(0, 0.119), (0.13, 0.136), (0.2, 0.056)], brass, 8, METAL)


def catacombs():
    box(0, 0, -5.6, 21, 5, 0.37, "171825")
    tomb()
    for sign in [-1, 1]:
        for i in range(4):
            x = sign * (3.43 + i * 1.64)
            for row in range(2):
                y = row * 1.89
                block(x, y, -4.46, 1.64, 0.26, 0.93, trim)
                for k in [-1, 1]:
                    block(x + k * 0.677, y + 0.26, -4.43, 0.288, 0.83, 0.97, stone)
                arch(x, y + 1.05, -4.39, 0.537, 0.254, 9, trim)
                for side in [-1, 1]:
                    plaque(
                        [
                            (x + side * 0.12, y + 1.89),
                            (x + side * 0.82, y + 1.89),
                            (x + side * 0.82, y + 1.09),
                            (x + side * 0.53, y + 1.55),
                        ],
                        -4.64,
                        0.45,
                        stone,
                    )
                for j in range(2):
                    if i in [0, 2] or row == 1:
                        if j == 0:
                            for step in range(-2, 3):
                                top = y + 1.03 + sqrt(0.537**2 - (step * 0.203) ** 2)
                                rod(
                                    (x + step * 0.203, y + 0.25, -4.53),
                                    (x + step * 0.203, top, -4.53),
                                    0.032,
                                    iron,
                                )
                            for height in [0.53, 1.02]:
                                box(x, y + height, -4.52, 1.12, 0.069, 0.067, iron, 0.01)
                        continue
                    box(x, y + 0.24 + j * 0.49, -4.879, 1.16, 0.085, 0.87, trim, 0.016)
                    for k in range(-1, 2):
                        skull(x + k * 0.32, y + 0.33 + j * 0.49, rnd(-4.91, -4.67), rnd(0.118, 0.181))
                for k in range(5 if i in [1, 3] and row == 0 else 0):
                    rod(
                        (x + rnd(-0.49, 0.1), y + 0.37, -4.56),
                        (x + rnd(0.08, 0.46), y + 0.37 + rnd(0.02, 0.16), -4.56),
                        0.033,
                        bone,
                        STONE,
                    )
            for k in range(2 if i in [1, 3] else 0):
                candle(x + rnd(-0.47, 0.47), 0.325, -4.49, rnd(0.1, 0.29))
        pillar(sign * 2.42, -4.42, 2.94)
        pillar(sign * 8.83, -4.13, 2.94)
        chain((sign * 2.38, 2.42, -3.76), (sign * 6.19, 2.57, -3.81), 1.12 if sign == 1 else 0.73)
        chain((sign * 5.97, 2.57, -3.82), (sign * 8.88, 2.34, -3.56), 1.17)
        chain((sign * 1.91, 2.72, -4.25), (sign * 1.12, 1.34, -4.26), 0.19)
        candelabra(sign * 2.18, -3.49)
        for x in [1.65, 7.95]:
            for i in range(6):
                candle(sign * (x + rnd(-0.36, 0.36)), 0, rnd(-3.88, -3.19), rnd(0.14, 0.57))
        for x in [1.9, 3.48, 5.3, 8.38]:
            rubble(sign * x, -3.55, 0.195, 11)
        for i in range(10):
            box(sign * 9.45, 0, -4 + i * 0.93, 0.94, 0.82, 0.92, stone)
        for i in range(5):
            candle(sign * rnd(8.17, 8.42), 0, rnd(1.73, 2.53), rnd(0.11, 0.65))
    for sign in [-1, 1]:
        for x in [7.51, 7.95, 8.26]:
            skull(sign * x, 0.015, 3.37, 0.19)
        for i in range(3):
            candle(sign * (7.79 + 0.14 * i), 0, 3.37, 0.37 + 0.2 * i)
    for j in range(5):
        block(0, 0.55 * j, -5, 4.2, 0.54, 0.52, stone)
    arch(0, 0.39, -4.75, 1.7, 0.24, 15, trim)


WATER = 6


def wall():
    box(0, -0.4, -4.64, 21, 0.39, 2.8, stone)
    box(0, -0.2, -5.51, 21, 4.1, 0.45, dark)
    for j in range(6):
        x = -10.3
        while x < 10:
            w = rnd(0.83, 1.73)
            block(
                x + w * 0.5,
                j * 0.48,
                -4.99 + rnd(-0.06, 0.06),
                w - 0.016,
                0.47,
                0.54,
                dye(stone, rnd(0.66, 1.08)),
            )
            x += w
    box(0, 0, -4.8, 20, 0.2, 0.5, stone)
    box(0, 0.18, -4.79, 20, 0.085, 0.56, trim)


def disc(x, y, z, r, c, kind=METAL, n=32):
    plaque(
        [(x + r * cos(tau * j / n), y + r * sin(tau * j / n)) for j in range(n)], z, 0.06, c, 0.024, kind
    )


def candles(x, y, z, count=4):
    for i in range(count):
        candle(x + (i - (count - 1) * 0.5) * 0.16, y, z + rnd(-0.08, 0.08), rnd(0.12, 0.47))


def perimeter():
    for s in [-1, 1]:
        for i in range(9):
            box(s * 9.51, 0, -4.46 + i * 0.98, 1.11, 0.63, 0.96, stone)
        if crypt:
            pillar(8.8 * s, -4.15, 2.87)
            chain((8.96 * s, 2.7, -3.58), (6.22 * s, 2.18, -4.07), 1.17)
            candles(8.35 * s, 0, 2.57, 3)
            candelabra(8.67 * s, -2.71)
            skull(8.14 * s, 0.04, -3.42, 0.22)
        else:
            brazier(s * 8.49, -2.22)
            for j in range(4):
                foliage(s * rnd(7.57, 8.85), 2.45, -3.91, rnd(1.32, 2.38))
                foliage(s * rnd(8.56, 8.9), 0.125, rnd(0.2, 2.56), 0.92, False)
        rubble(s * 8.32, -3.67, 0.33, 18)
        rubble(s * 8.93, 2.68, 0.21, 13)


def boss():
    wall()
    for i in range(3):
        box(
            0,
            i * 0.11,
            -4.12 - i * 0.105,
            4.38 - i * 0.43,
            0.11,
            1.94 - i * 0.18,
            trim if i == 1 else stone,
        )
    for s in [-1, 1]:
        for x in [2.84, 5.78, 8.16]:
            pillar(s * x, -4.09, 3.61)
        if crypt:
            for x in [3.61, 4.84, 6.96]:
                arch(s * x, 1.12, -4.37, 0.55, 0.22, 9, trim)
                for j in range(3):
                    box(s * x, j * 0.44, -4.54, 1.11, 0.082, 0.63, stone)
                    for k in [-1, 0, 1]:
                        skull(x * s + 0.331 * k, 0.086 + j * 0.44, rnd(-4.52, -4.39), rnd(0.124, 0.18))
            for x, h in [(1.95, 1.16), (4.33, 0.72), (6.84, 0.53)]:
                chain((s * (x - 0.84), 2.48, -3.78), (s * (x + 0.84), 2.46, -3.74), h)
            chain((s * 0.23, 1.66, -3.94), (s * 2.66, 2.43, -3.54), 0.86)
            candles(1.38 * s, 0.33, -3.59, 5)
            candles(s * 3.98, 0, -3.73, 5)
            candelabra(s * 2.34, -3.45)
        else:
            for x in [3.64, 4.79, 7.19]:
                standard(x * s, -4.42)
            for x in [2.87, 5.64, 6.04]:
                foliage(x * s, 2.48, -3.51, rnd(1.11, 2.19))
            brazier(s * 2.36, -3.49)
            rubble(s * 5.45, -3.78, 0.34, 14)
    if crypt:
        # Suspended bronze funeral bell and the blue flame under its lip.
        lathe(
            (0, 0.59, -3.96),
            [
                (0, 1.04),
                (0.09, 1.03),
                (0.18, 0.87),
                (0.28, 0.78),
                (0.66, 0.65),
                (0.81, 0.58),
                (0.9, 0.4),
                (0.94, 0.19),
                (1.07, 0.13),
            ],
            "89663d",
            32,
            METAL,
            0.72,
        )
        for y, r in [
            (0.6, 1.066),
            (0.73, 0.954),
            (0.87, 0.812),
            (1.27, 0.687),
            (1.35, 0.675),
            (1.49, 0.455),
        ]:
            lathe((0, y, -3.96), [(0, r), (0.039, r)], "e2ac58", 32, METAL, 0.72)
        rod((-0.24, 1.64, -3.95), (0.24, 1.64, -3.95), 0.072, brass)
        lathe((0, 0.34, -4.02), [(0, 0.81), (0.09, 0.98), (0.17, 0.87)], "81ffdc", 24, SOUL, 0.82)
        for i in range(-5, 6):
            a = i * 0.249
            x, z = 0.735 * sin(a), -3.94 + 0.54 * cos(a)
            plaque(
                [(x - 0.046, 1.08), (x, 1.19), (x + 0.046, 1.08), (x, 0.96)], z, 0.023, brass, 0.01, METAL
            )
        skull(0, 0.89, -3.36, 0.237)
        for x in [-0.74, -0.56, 0.56, 0.74]:
            flame(x, 0.44, -3.43, rnd(0.29, 0.47))
    else:
        for r, c, k, z in [
            (0.73, brass, METAL, -3.93),
            (0.665, iron, METAL, -3.86),
            (0.559, "ffae39", SOUL, -3.79),
            (0.454, "782420", METAL, -3.72),
        ]:
            disc(0, 1.04, z, r, c, k)
        for i in range(16):
            angle = tau * i / 16
            pt = lambda d, a: (cos(a) * d, 1.04 + sin(a) * d)
            plaque(
                [pt(0.31, angle - 0.14), pt(0.71 if i % 2 == 0 else 0.54, angle), pt(0.31, angle + 0.14)],
                -3.64,
                0.09,
                "ffbb52",
                0.013,
                METAL,
            )
        disc(0, 1.04, -3.57, 0.301, brass)
        disc(0, 1.04, -3.49, 0.213, "ffab41", SOUL)
        veil(0, 1.04, -3.34, 0.94, 0.86, AURA)
        for s in [-1, 1]:
            for i in range(5):
                y = 1.181 - i * 0.153
                span = 2.32 - 0.185 * i
                z = -4.03 + i * 0.039
                plaque(
                    [
                        (s * 0.57, y),
                        (s * span, y + 0.48),
                        (s * (span - 0.24), y + 0.13),
                        (s * 0.5, y - 0.18),
                    ],
                    z,
                    0.12,
                    "9f572c" if i % 2 else brass,
                    0.022,
                    METAL,
                )
                rod(
                    (s * 0.69, y - 0.038, z + 0.013),
                    (s * (span - 0.21), y + 0.335, z + 0.013),
                    0.018,
                    "ffdc88",
                )
                disc(s * 0.77, y + 0.019, z + 0.046, 0.041, "ffdd96", METAL, 8)
            for j in range(3):
                flame(s * (1.13 + j * 0.19), 0.33, -3.65, rnd(0.24, 0.49))


def lamps(x):
    for sign in [-1, 1]:
        if crypt:
            candles(sign * x, 0, -3.57, 4)
            skull(sign * (x + 0.46), 0, -3.38, 0.176)
        else:
            lathe(
                (sign * x, 0, -3.56),
                [(0, 0.23), (0.11, 0.22), (0.49, 0.097), (0.75, 0.082), (0.89, 0.25), (0.94, 0.26)],
                iron,
                8,
                METAL,
            )
            lathe((sign * x, 0.89, -3.56), [(0, 0.27), (0.05, 0.27)], brass, 8, METAL)
            flame(sign * x, 0.94, -3.56, 0.66)


def recess(x, r, h, broken=False):
    z = -4.58
    box(x, 0, z, 2 * r, h, 0.1, "15151b", 0.01)
    for j in range(14):
        a, b = j * pi / 14, (j + 1) * pi / 14
        solid.face(
            [
                (x, h, z + 0.05),
                (x + r * cos(a), h + r * sin(a), z + 0.05),
                (x + r * cos(b), h + r * sin(b), z + 0.05),
            ],
            "14151b",
            STONE,
            front,
        )
    arch(x, h, -4.11, r, 0.29, 13, trim, broken)
    for s in [-1, 1]:
        for k in range(3):
            block(x + s * (r + 0.136), k * h / 3, -4.13, 0.31, h / 3, 0.55, stone, 0.018)


DISTANT = 14


def passage(x, radius, spring, offset=0.0):
    # Forced perspective behind a doorway in the shallow orthographic set.
    # The two inner arches and the rising steps converge on a patch of light.
    fog = "5472a2" if crypt else "5589ac"
    deep = "303749" if crypt else "3a525b"
    for i, (scale, color) in enumerate([(0.91, deep), (0.58, fog)]):
        r = radius * scale
        u = x + offset * (0.57 + 0.43 * i)
        v = spring + 0.08 * i
        z = -4.49 + i * 0.088
        outline = [(u - r, 0.05), (u + r, 0.05)]
        outline.extend((u + r * cos(t * pi / 14), v + r * sin(t * pi / 14)) for t in range(15))
        plaque(outline, z, 0.023, color, 0, DISTANT)
        arch(u, v, z + 0.044, r, 0.082, 11, "454656")
        for s in [-1, 1]:
            box(u + (r + 0.045) * s, 0, z, 0.09, v, 0.084, "47474f", 0.008)
    box(x, 0, -4.301, radius * 1.81, 0.226, 0.276, dark, 0.011)
    for i in range(4):
        width = radius * (1.7 - i * 0.23)
        box(x + offset * i / 3, 0.224 + i * 0.063, -4.213 - 0.042 * i, width, 0.065, 0.063, deep, 0.008)
    for i in [-1, 0, 1]:
        u = x + offset + i * radius * 0.29
        v = spring + 0.07 + radius * (0.56 - 0.09 * abs(i))
        if variant == "corridor" and x < 0:
            rod((u, 0.46, -4.356), (u, v, -4.356), 0.022, iron)
        elif radius > 0.9:
            box(
                u - 0.08, 0.44, -4.372, 0.19, 0.15 + 0.11 * sin(i * 5 + x), 0.024, "242941", 0, kind=DISTANT
            )
            if i != -1:
                box(u, 0.44, -4.361, 0.13, 0.37 - i * 0.14, 0.028, "273e54", 0, kind=DISTANT)


def corridor():
    wall()
    for x in [-6.96, -3.45, 0, 3.45, 6.96]:
        recess(x, 1.26, 0.63, x in [0, 3.45])
        if x <= 0:
            if x != -3.45:
                passage(x, 1.15, 0.62, 0.09 if x else -0.11)
            else:
                chain((x - 1.14, 1.62, -4.03), (x + 0.91, 1.83, -4.08), 0.86)
                for i in range(5):
                    block(x - 1.1 + i * 0.43, 0.25, -4.08, 0.41, rnd(0.23, 0.61), 0.37, dark)
            for i in range(3):
                box(x, i * 0.089, -4.05 - 0.14 * i, 2.54, 0.09, 0.74 - 0.16 * i, stone)
        else:
            for i in range(4):
                block(x + rnd(-0.48, 0.41), i * 0.31, -3.84, 1.74 - 0.26 * i, 0.33, 0.58, stone)
            rubble(x, -3.65, 0.29, 27)
    for x in [-5.2, -1.72, 1.72, 5.2]:
        pillar(x, -4.19, 1.16 if x > 0 else 2.86, x > 0)
        if crypt:
            chain((x - 0.15, 2.3, -3.58), (x + 0.79, 0.39, -3.71), 0.35)
        else:
            foliage(x, 2.27, -3.54, rnd(1.5, 2.36))
    for x in [0.71, 1.57, 2.31, -4.57]:
        rubble(x, -3.74, 0.43, 25)
    lamps(2.33)


def stairs():
    wall()
    recess(0, 1.57, 0.8)
    passage(0, 1.49, 0.78)
    for i in range(8):
        z = -3.19 - i * 0.164
        step = i * 0.117
        for j in range(-2, 3):
            box(
                j * (0.98 - i * 0.036),
                step,
                z,
                0.968 - i * 0.036,
                0.119,
                0.189,
                dye(choice(["758642", "697450", "566942", "82895b"]), rnd(0.79, 1.05)),
                0.021,
            )
        for s in [-1, 1]:
            x = s * (2.5 - i * 0.088)
            box(x, step, z, 0.27, 0.27, 0.179, "607047")
            box(x, step + 0.27, z, 0.285, 0.04, 0.179, brass, 0.01, kind=METAL)
            box(s * (1.42 - i * 0.054), step + 0.118, z, 0.052, 0.009, 0.14, brass, 0, kind=METAL)
    for s in [-1, 1]:
        for j in range(3):
            x = s * (3.01 + 2.45 * j)
            pillar(x, -4.17, 2.82 if j != 1 else 1.16, j == 1)
            roots((x, 2.84, -3.61), (x - s * 0.91, 0.1, -3.63), 0.16)
            foliage(x, 2.57, -3.55, 2.27)
            rubble(x, -3.86, 0.28, 13)
        for j in range(9 if s < 0 else 6):
            foliage(s * rnd(1.69, 2.4), rnd(0.41, 2.58), -3.83, rnd(0.47, 1.4))
        for j in range(5):
            foliage(s * (3.9 + j * 0.61), 0.03, -4.09, 1.0, False)
    lamps(2.82)


def ossuary():
    wall()
    for i in range(-4, 5):
        x = i * 1.85
        recess(x, 0.67, 0.99, abs(i) == 1)
        for j in range(3):
            if abs(i) == 1 and j == 2:
                continue
            box(x, 0.08 + j * 0.44, -4.17, 1.36, 0.089, 0.64, trim)
            for k in [-1, 0, 1]:
                if random() > 0.18:
                    skull(x + k * 0.374, 0.17 + j * 0.44, -4.11, rnd(0.172, 0.214))
    for index in [-1, 1]:
        x = index * 0.78
        box(x, 0, -3.66, 1.49, 0.18, 0.99, trim)
        box(x, 0.18, -3.66, 1.38, 0.46, 0.83, stone)
        box(x, 0.64, -3.66, 1.47, 0.092, 0.91, brass, kind=METAL)
        if index < 0:
            box(x, 0.733, -3.66, 1.32, 0.014, 0.72, "151622", 0.006)
            box(x - 0.35, 0.752, -3.942, 1.42, 0.177, 0.71, trim, 0.043, -0.46)
            skull(x + 0.29, 0.75, -3.54, 0.173)
            for j in range(3):
                a = (x - 0.48 + j * 0.14, 0.759, -3.52)
                rod(a, add(a, (0.12, 0.024, 0.121)), 0.025, bone, STONE)
        else:
            box(x, 0.735, -3.66, 1.446, 0.15, 0.86, trim, 0.032)
            box(x, 0.884, -3.66, 1.29, 0.052, 0.71, stone, 0.016)
            box(x, 0.935, -3.66, 0.924, 0.037, 0.099, brass, 0.012, kind=METAL)
            box(x - 0.143, 0.936, -3.66, 0.111, 0.037, 0.423, brass, 0.012, kind=METAL)
            candles(x + 0.419, 0.94, -3.83, 3)
        for side in [-1, 1]:
            u = x + 0.514 * side
            box(u, 0.183, -3.212, 0.093, 0.454, 0.073, "856138", 0.01, kind=METAL)
            disc(u, 0.487, -3.166, 0.085, brass, METAL, 8)
            disc(u, 0.487, -3.129, 0.037, iron, METAL, 8)
        skull(x, 0.167, -3.24, 0.21)
        rubble(index * 1.96, -3.75, 0.32, 21)
        for i in range(7):
            skull(index * rnd(1.21, 2.19), rnd(0.01, 0.23), rnd(-3.79, -3.32), rnd(0.13, 0.22))
    lamps(2.65)


def spout(x, h):
    lathe(
        (x, 0, -4.08),
        [(0, 0.94), (0.12, 0.92), (0.15, 0.74), (0.39, 0.84), (0.45, 0.93), (0.52, 0.93)],
        trim,
        16,
        ratio=0.82,
    )
    lathe((x, 0.51, -4.08), [(0, 0.78), (0.023, 0.78)], "8bc6cd", 16, WATER, 0.8)
    disc(x, h, -4.42, 0.53, stone, STONE)
    disc(x, h, -4.32, 0.38, brass)
    disc(x, h, -4.22, 0.302, dark, STONE)
    for i in range(5):
        a = x + (i - 2) * 0.075

        def stream(t, a=a):
            return (a, h - 0.045 - (h - 0.55) * t * t, -4.18 + 0.45 * t)

        for j in range(7):
            rod(stream(j / 7), stream((j + 1) / 7), 0.053, "85babb", WATER, 5)
    for i in range(17):
        lathe(
            (x + rnd(-0.29, 0.29), 0.53, rnd(-3.91, -3.59)),
            [(0, 0.052), (rnd(0.036, 0.13), 0.02)],
            "a0dcda",
            6,
            WATER,
        )


def pool():
    wall()
    for x in [-5.6, 0, 5.6]:
        recess(x, 1.32, 0.71)
        spout(x, 1.34)
    for s in [-1, 1]:
        for x in [1.69, 3.98, 7.19]:
            pillar(x * s, -4.32, 2.55)
            foliage(x * s, 2.42, -3.79, rnd(0.68, 2.32))
        for i in range(7):
            foliage(s * rnd(2.72, 3.72), 0.045, -3.98, 0.82, False)
    lamps(2.29)


def colonnades():
    wall()
    for x in [-6.48, -2.52, 0.09, 5.21]:
        recess(x, 0.96, 0.59, x < 0)
        if x > 0:
            passage(x, 0.91, 0.57, -0.04)
    for i, x in enumerate([-7.5, -5.34, -3.61, -1.34, 1.62, 3.87, 6.39]):
        begin = len(solid.data[0])
        pivot = 0.48
        pillar(x, -4.11, 3.48 if i != 1 else 1.35, i == 1)
        slope = [-0.29, 0.21, 0.45, 0.36, -0.63, -0.47, 0.39][i]
        for j in range(begin, len(solid.data[0]), 3):
            for buf in solid.data[:2]:
                is_pos = buf is solid.data[0]
                u = buf[j] - (x if is_pos else 0)
                v = buf[j + 1] - (pivot if is_pos else 0)
                buf[j] = (x if is_pos else 0) + u * cos(slope) - v * sin(slope)
                buf[j + 1] = (pivot if is_pos else 0) + u * sin(slope) + v * cos(slope)
        rubble(x, -3.76, 0.39, 23)
    for i in range(4):
        rod(
            (-0.89 + i * 0.43, 0.41, -3.56),
            (-0.49 + i * 0.43, 0.43, -3.56),
            0.415,
            dye(trim, rnd(0.7, 1.0)),
            STONE,
            12,
        )
    lamps(2.38)


CINDER = 7


def library():
    wall()
    soot = "382222"
    for i in range(-3, 4):
        x = i * 2.29
        box(x, 0, -4.72, 2.22, 3, 0.21, "1e1518")
        for s in [-1, 1]:
            box(x + s * 1.08, 0, -4.44, 0.139, 3, 0.51, soot)
        for j in range(4):
            h = 0.13 + 0.59 * j
            if i == 0 and j > 0:
                break
            box(x, h, -4.39, 2.24, 0.107, 0.58, "533326", 0.018)
            k = -0.99
            while k < 0.85:
                width = rnd(0.083, 0.201)
                if random() < 0.81 and i:
                    size = rnd(0.26, 0.46)
                    c = choice(["782b25", "534232", "845633", "394541", "342421", "33262a", "613839"])
                    box(x + k + width * 0.5, h + 0.11, -4.27, width - 0.008, size, 0.39, c, 0.012)
                    if random() < 0.65:
                        for offset in [0.058, size - 0.054]:
                            box(
                                x + k + width * 0.5,
                                h + 0.11 + offset,
                                -4.064,
                                width * 0.95,
                                0.025,
                                0.022,
                                brass,
                                0,
                            )
                k += width
    for s in [-1, 1]:
        for x in [0.41, 1.98, 5.49]:
            rod((s * x, 0.12, -3.83), (s * (x + 1.76), 2.51, -3.97), 0.12, "281b19", STONE)
            rubble(s * x, -3.67, 0.221, 14)
        for i in range(22):
            x = rnd(0.51, 6.97) * s
            h = rnd(0.025, 0.17)
            box(x, h, -3.54, 0.43, 0.088, 0.3, "763621", 0.019, rnd(-0.38, 0.38))
            box(x, h + 0.066, -3.54, 0.36, 0.055, 0.31, "b69a72", 0.01)
        for i in range(38):
            x, z = rnd(0.16, 2.89) * s, rnd(-3.91, -3.19)
            box(x, rnd(0.08, 0.41), z, rnd(0.03, 0.125), 0.04, 0.074, "e46c19", 0.008, kind=CINDER)
    box(0, 0, -3.64, 1.51, 0.56, 0.73, "472a1b")
    box(0, 0.54, -3.64, 1.57, 0.078, 0.792, "89623f", 0.016)
    box(0, 0.069, -3.64, 1.538, 0.064, 0.76, brass, 0.012, kind=METAL)
    for j in range(13):
        veil(rnd(-1.69, 1.69), 0.23, -3.26, 0.025, 0.042, CINDERS)
    for x in [-4.26, -3.52, 1.93, 4.73]:
        for i in range(4):
            flame(x + rnd(-0.22, 0.22), 0.18, -3.79, rnd(0.24, 0.61))
        veil(x, 0.53, -3.35, 0.84, 0.69, AURA)
    for i in range(-3, 4):
        x = i * 0.211
        height = 1.33 - 0.47 * abs(sin(i * 2.364 + 0.31))
        box(x, height, -4.4, 0.208, 1, 0.09, "351e17", 0.009)
        if i % 3:
            box(x, height, -4.342, 0.174, 0.026, 0.032, "ae4824", 0, kind=CINDER)
    for s in [-1, 1]:
        box(s * 0.577, 0.135, -3.271, 0.069, 0.405, 0.051, brass, 0.008, kind=METAL)
        disc(s * 0.577, 0.383, -3.216, 0.064, "ce9d56", METAL, 8)
        prism(
            [(0, 0.635, -3.994), (s * 0.658, 0.753, -3.99), (s * 0.658, 0.708, -3.231), (0, 0.59, -3.216)],
            (0, 0.057, 0),
            "722c24",
            0.019,
            METAL,
        )
        for j in range(4):
            prism(
                [
                    (0, 0.656 + j * 0.011, -3.96),
                    (s * 0.586, 0.78 + j * 0.014, -3.94),
                    (s * 0.586, 0.74 + j * 0.021, -3.29),
                    (0, 0.612 + j * 0.011, -3.26),
                ],
                (0, 0.024, 0),
                "dbbb7b",
                0.01,
            )
        for j in range(6):
            rod(
                (0.09 * s, 0.729 - j * 0.007, -3.82 + j * 0.077),
                (0.452 * s, 0.813 - j * 0.007, -3.82 + j * 0.077),
                0.009,
                soot,
            )
    lamps(2.53)


def altar():
    wall()
    for j in range(3):
        box(0, 0.115 * j, -4.13, 4.2 - j * 0.39, 0.119, 1.85 - j * 0.19, trim)
    for x in [-6.7, -3.11, 3.11, 6.7]:
        pillar(x, -4.28, 2.77)
        standard(x + 0.78 if x < 0 else x - 0.78, -4.34)
    for s in [-1, 1]:
        chain((s * 2.92, 2.51, -3.74), (s * 5.81, 2.14, -3.86), 1.52)
        rubble(1.65 * s, -3.72, 0.33, 17)
        for low, high, length, c in [
            (0.345, 0.48, 1.48, trim),
            (0.48, 0.96, 1.19, stone),
            (0.96, 1.07, 1.4, brass),
            (1.07, 1.24, 1.57, trim),
        ]:

            def split(y, s=s):
                return s * 0.069 + 0.15 * sin(y * 13) + 0.077 * (y - 0.345)

            poly = [(split(low), low), (length * s, low), (length * s, high), (split(high), high)]
            plaque(poly, -3.59, 1.01, c, 0.027)
            rod((split(low), low, -3.535), (split(high), high, -3.535), 0.031, brass, SOUL)
        candles(s * 1.07, 1.24, -4.11, 3)
        candles(s * 1.7, 0.231, -3.54, 4)
        for j in range(3):
            x = s * (0.44 + 0.245 * j)
            plaque(
                [(x - 0.092, 0.721), (x, 0.924), (x + 0.092, 0.721), (x, 0.535)],
                -3.52,
                0.085,
                brass,
                0.014,
                METAL,
            )
    plaque([(-0.16, 0.353), (0.23, 0.353), (0.23, 1.222), (-0.16, 1.222)], -3.725, 0.15, trim, 0.01, SOUL)
    # A cut gem set into a split bronze mount; keep the crown below the frame.
    for s in [-1, 1]:
        rod((s * 0.583, 1.235, -3.789), (s * 0.314, 1.49, -3.761), 0.043, brass)
        rod((s * 0.314, 1.49, -3.761), (s * 0.259, 1.674, -3.736), 0.032, brass)
        candle(s * 0.764, 1.237, -3.93, 0.211)
    for r, c, k in [(0.358, brass, METAL), (0.268, "77cbc7", SOUL)]:
        y = 1.475
        plaque([(-r * 0.74, y), (0, y + r), (r * 0.74, y), (0, y - r)], -3.36 - r, 0.095, c, 0.022, k)
    for side in [-1, 1]:
        solid.face(
            [(0, 1.71, -3.61), (0.17 * side, 1.48, -3.61), (0, 1.251, -3.61), (0, 1.47, -3.498)],
            "81ece6" if side > 0 else "4585a2",
            METAL,
            front,
        )
    veil(0, 1.46, -3.36, 0.64, 0.61, AURA)
    lamps(2.34)


def drain():
    wall()
    for x in [-6.2, -3.44, 0, 3.44, 6.2]:
        r = 1.18 if x == 0 else 0.83
        recess(x, r, 0.54)
        for j in range(-4, 5):
            u = j * r * 0.208
            rod((x + u, 0.072, -4.24), (x + u, 0.54 + sqrt(r * r - u * u), -4.24), 0.041, iron)
        box(x, 0.57, -4.19, r * 1.96, 0.086, 0.097, rust, 0.01)
    for s in [-1, 1]:
        for y in [1.08, 1.61]:
            rod((s * 1.83, y, -3.94), (s * 8.25, y, -3.94), 0.174, "87432d", METAL, 12)
            for j in range(5):
                x = s * (1.86 + 1.48 * j)
                rod((x - 0.064, y, -3.94), (x + 0.064, y, -3.94), 0.232, brass, METAL, 12)
        lathe(
            (1.86 * s, 0, -3.94),
            [(0, 0.27), (0.25, 0.27), (0.28, 0.19), (1.85, 0.19), (1.92, 0.24), (2, 0.24), (2.91, 0.19)],
            rust,
            10,
            METAL,
        )
        for j in range(5):
            box(s * 1.1, 0, -3.34 - 0.29 * j, 0.31, 0.23, 0.277, trim)
            foliage(s * (2.67 + j * 1.17), 0.023, -4.16, 0.99, False)
    box(0, 0, -3.95, 1.88, 0.054, 1.56, "568895", 0.02, kind=WATER)
    lamps(2.44)


def gate():
    wall()
    recess(0, 2.17, 0.44)
    passage(0, 1.84, 0.52, -0.12)
    for i in range(-7, 8):
        x = i * 0.28
        rod((x, 0.11, -3.99), (x, 2.96, -3.99), 0.07, choice([rust, "673b28", "b26036"]), METAL, 8)
        lathe((x, 0.012, -3.99), [(0, 0.019), (0.23, 0.119), (0.29, 0.07)], iron, 5, METAL)
        for y in [0.38, 1.52]:
            disc(x, y, -3.83, 0.062, brass, METAL, 8)
    for y in [0.38, 1.52, 2.37]:
        box(0, y - 0.082, -3.95, 4.38, 0.167, 0.157, rust, 0.014, kind=METAL)
    for s in [-1, 1]:
        pillar(2.68 * s, -4.29, 2.79)
        chain((s * 2.3, 1.87, -3.68), (-s * 2.27, 0.68, -3.63), 0.27)
        chain((s * 2.21, 0.85, -3.71), (-s * 2.19, 1.68, -3.71), 0.69)
        for j in range(4):
            x = s * (3.71 + j * 1.21)
            recess(x, 0.396, 1.13)
            if (s < 0 and j in [0, 2]) or (s > 0 and j == 1):
                passage(x, 0.33, 1.09)
            for k in [-1, 0, 1]:
                rod((x + k * 0.17, 0, -4.32), (x + k * 0.17, 1.44, -4.32), 0.031, rust)
    disc(0, 1.06, -3.54, 0.441, iron)
    disc(0, 1.06, -3.45, 0.35, brass)
    disc(0, 1.13, -3.37, 0.109, dark, STONE)
    plaque([(-0.079, 0.874), (0.079, 0.874), (0, 1.183)], -3.37, 0.034, dark, 0)
    lamps(2.19)


def shield(x, y, z, tint):
    for scale, c, k, d in [(1, brass, METAL, 0), (0.88, tint, CLOTH, 0.048)]:
        plaque(
            [
                (x + a * scale, y + b * scale)
                for a, b in [
                    (-0.43, 0.37),
                    (0, 0.49),
                    (0.43, 0.37),
                    (0.38, -0.14),
                    (0, -0.59),
                    (-0.38, -0.14),
                ]
            ],
            z + d,
            0.097,
            c,
            0.017,
            k,
        )
    for a in [-1, 1]:
        rod((x + 0.31 * a, y + 0.26, z + 0.091), (x, y - 0.1, z + 0.091), 0.035, brass)
    disc(x, y + 0.05, z + 0.153, 0.118, brass, METAL, 12)


def guardroom():
    wall()
    wood = "724629"
    for s in [-1, 1]:
        for x in [1.31, 3.45, 5.43, 7.52]:
            box(x * s, 0, -4.49, 0.185, 3.39, 0.27, wood)
        box(s * 4.43, 0.76, -4.34, 6.65, 0.19, 0.26, wood)
        for i in range(6):
            x = s * (1.48 + i * 0.288)
            y = 1.105 + 0.162 * sin(0.73 * i + 0.46 * s)
            rod((x, 0.03, -3.96), (x + 0.18, y, -4.12), 0.031, wood, STONE)
            plaque(
                [(x + 0.072, y), (x + 0.177, y + 0.39), (x + 0.28, y), (x + 0.17, y - 0.13)],
                -4.05,
                0.073,
                "c6cad3",
                0.011,
                METAL,
            )
            rod((x + 0.179, y - 0.09, -4.022), (x + 0.179, y + 0.305, -4.022), 0.011, "ffdc92")
        for j in range(3 if s > 0 else 1):
            x = s * (2.86 + j * 0.87)
            lathe((x, 0, -3.83), [(0, 0.347), (0.21, 0.384), (0.58, 0.41), (0.94, 0.36)], wood, 12)
            for y, r in [(0.096, 0.38), (0.55, 0.428), (0.86, 0.396)]:
                lathe((x, y, -3.83), [(0, r), (0.08, r)], iron, 12, METAL)
            for i in range(1, 6):
                a = pi * i / 6
                edge = (x + 0.364 * cos(a), 0.86, -3.83 + 0.364 * sin(a))
                mid = (x + 0.414 * cos(a), 0.46, -3.83 + 0.414 * sin(a))
                rod(edge, mid, 0.011, "311e16", STONE, 4)
                rod(mid, (edge[0], 0.144, edge[2]), 0.011, "311e16", STONE, 4)
        for x in [2.73, 4.51, 6.28]:
            if x != 4.51 or s > 0:
                shield(x * s, 1.22, -3.71, "204b61" if crypt else "a32b23")
        box(0.96 * s, 0, -3.48, 0.138, 0.79, 0.16, wood)
        candle(0.95 * s, 0.89, -3.49, 0.25 if s > 0 else 0.39)
        plaque(
            [(-s * 0.47, 0.86), (s * 0.69, 1.445), (s * 0.895, 1.64), (s * 0.61, 1.57), (-s * 0.57, 0.99)],
            -4.081,
            0.046,
            "bfcade",
            0.014,
            METAL,
        )
        rod((-s * 0.89, 0.72, -4.06), (-s * 0.5, 0.93, -4.06), 0.061, iron)
        rod((-s * 0.687, 1.154, -4.017), (-s * 0.359, 0.71, -4.017), 0.052, brass)
        disc(-s * 0.89, 0.72, -4.006, 0.088, brass, METAL, 8)
    for i in range(2):
        x, y = -4.13 + i * 0.22, 0.492 * i
        box(x, y, -3.89, 1.36, 0.481, 0.853, "543122")
        for offset in [-0.49, 0.49]:
            box(x + offset, y, -3.89, 0.086, 0.49, 0.886, iron, 0.01, kind=METAL)
        for offset in [0.043, 0.389]:
            box(x, y + offset, -3.432, 1.39, 0.061, 0.057, brass, 0.01, kind=METAL)
        disc(x, y + 0.24, -3.394, 0.095, brass, METAL, 8)
    standard(-4.23, -4.1)
    box(0, 0.72, -3.86, 2.37, 0.17, 1.03, wood)
    box(0, 0.89, -3.83, 1.27, 0.017, 0.61, "e7ca87", 0.003, 0.19, CLOTH)
    route = [(-0.51, -3.88), (-0.26, -3.776), (-0.17, -3.919), (0.14, -3.78), (0.39, -3.603)]
    for point, end in pairwise(route):
        rod((point[0], 0.918, point[1]), (end[0], 0.918, end[1]), 0.022, "8b3926", STONE)
    for x, z in [route[0], route[-1]]:
        lathe((x, 0.91, z), [(0, 0.052), (0.115, 0.033)], "9a2720", 8)
    shield(0, 1.223, -3.967, "18345a" if crypt else "8d2721")
    lamps(2.08)


BUILDERS = {
    fn.__name__: fn
    for fn in [boss, corridor, stairs, ossuary, pool, colonnades, library, altar, drain, gate, guardroom]
}

if __name__ == "__main__":
    with TemporaryDirectory() as folder:
        tmp = Path(folder)
        rooms = []
        for variant in sys.argv[2:] or ["base", *BUILDERS]:
            for crypt, theme in enumerate(["ne_ruins", "ne_crypt"]):
                name = theme if variant == "base" else theme + "_" + variant
                rooms.append(name)
                seed(7351 + crypt + (0 if variant == "base" else sum(map(ord, variant))))
                stone, trim = ("525364", "868893") if crypt else ("73665a", "9d8870")
                solid, fire, motes = Surface(), Surface(), Surface()
                floor_tiles()
                if variant == "base":
                    (catacombs if crypt else ruins)()
                else:
                    BUILDERS[variant]()
                    perimeter()
                foreground()
                drifting_dust()
                for surface in (solid, fire):
                    pos = surface.data[0]
                    for x, y, z in zip(pos[0::3], pos[1::3], pos[2::3]):
                        if y > 0 and -7 <= x <= 8 and -3 <= z <= 3:
                            raise ValueError(f"{name} prop enters arena at {x}, {y}, {z}")
                for key, surface in zip(["stone", "fire", "motes"], [solid, fire, motes]):
                    surface.save(tmp / (name + key))
                    print(name, key, len(surface.data[-1]) // 3)
        script = tmp / "pack.gd"
        script.write_text(PACK, encoding="utf-8")
        subprocess.run(
            [
                sys.argv[1],
                "--headless",
                "--audio-driver",
                "Dummy",
                "--script",
                str(script),
                "--",
                *rooms,
            ],
            env=dict(os.environ, APPDATA=folder),
            check=True,
            timeout=60,
        )
