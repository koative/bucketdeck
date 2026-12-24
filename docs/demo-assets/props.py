"""Renders the website's props, one thing at a time and without a background.

    blender -b -P props.py -- <output-folder> [name ...] [--draft]
"""
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import studio
from studio import *


def disc(radius, thick, at, material, bevel=0.03):
    """A drum that faces the front; `at` is its middle."""
    o = drum(radius, thick, (0, 0, 0), material, bevel, (90, 0, 0))
    o.location = at
    return o


def sign(text, size, at, material, depth, bevel=0.0, turn=(90, 0, 0), middle=False):
    """Letters in the site's own face, standing up."""
    words = bpy.data.curves.new("sign", "FONT")
    words.body, words.size, words.extrude, words.align_x = text, size, depth, "CENTER"
    words.bevel_depth, words.bevel_resolution, words.resolution_u = bevel, 5, 24
    words.font = bpy.data.fonts.load(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../site/src/assets/fonts/funnel-display-800.ttf"))
    if middle:
        words.align_y = "CENTER"
    return add(words, material, at, turn)


def shackle():
    tube([(-0.72, 0, 0.9), (-0.72, 0, 2.3), (-0.5, 0, 2.86), (0, 0, 3.08), (0.5, 0, 2.86), (0.72, 0, 2.3), (0.72, 0, 0.9)], 0.2, metal("#e6e6ee", 0.16))


def lock():
    box((2.3, 0.95, 1.9), (0, 0, 0), gloss(VIOLET), 0.36, segments=12)
    disc(0.46, 0.1, (0, -0.49, 0.98), gloss(SUN), 0.04)
    disc(0.13, 0.12, (0, -0.5, 1.07), paint(PLUM), 0)
    box((0.12, 0.12, 0.3), (0, -0.5, 0.74), paint(PLUM), 0.0)


def key(wide, at, color, legend, ink, turn=0):
    """A keycap: narrower at the top, its legend standing out a little."""
    o = box((wide, 1, 0.62), (0, 0, 0), gloss(color), 0)
    for v in o.data.vertices:
        if v.co.z > 0:
            v.co.x, v.co.y = v.co.x - math.copysign(0.11, v.co.x), v.co.y - math.copysign(0.11, v.co.y)
    o.modifiers.clear()
    edge = o.modifiers.new("edge", "BEVEL")
    edge.width, edge.segments = 0.13, 10
    hub = bpy.data.objects.new("key", None)
    bpy.context.collection.objects.link(hub)
    parts = [o]
    if legend == "command":
        line, half, r, low = paint(ink, 0.5), 0.074, 0.06, -0.045
        for x in (-half, half):
            for y in (-half, half):
                parts.append(ring(r, 0.021, (x + math.copysign(r, x), low + y + math.copysign(r, y), 0.63), line))
            parts.append(tube([(x, low - half - r, 0.63), (x, low + half + r, 0.63)], 0.021, line))
        for y in (-half, half):
            parts.append(tube([(-half - r, low + y, 0.63), (half + r, low + y, 0.63)], 0.021, line))
    elif legend == "option":
        for stroke in ([(-0.24, 0.13, 0.63), (-0.1, 0.13, 0.63), (0.09, -0.14, 0.63), (0.24, -0.14, 0.63)], [(0.06, 0.13, 0.63), (0.24, 0.13, 0.63)]):
            for a, b in zip(stroke, stroke[1:]):
                parts.append(tube([a, b], 0.03, paint(ink, 0.5)))
    elif legend == "up":
        for a, b in (((0, -0.21), (0, 0.11)), ((0, 0.11), (-0.13, -0.02)), ((0, 0.11), (0.13, -0.02))):
            parts.append(tube([(*a, 0.63), (*b, 0.63)], 0.032, paint(ink, 0.5)))
    elif legend:
        parts.append(sign(legend, 0.56 if len(legend) == 1 else 0.38, (0, 0, 0.625), paint(ink, 0.5), 0.006, turn=(0, 0, 0), middle=True))
    for part in parts:
        part.parent = hub
    hub.location, hub.rotation_euler = at, (0, 0, math.radians(turn))


def coins():
    """Three piles, each higher than the last."""
    for x, y, count, color in ((-0.95, 0.1, 3, SUN), (0.05, -0.25, 6, AMBER), (1.05, 0.1, 10, SUN)):
        for k in range(count):
            slip = 0.035 * math.sin(k * 2.4 + x)
            drum(0.5, 0.17, (x + slip, y - slip, k * 0.18), gloss(color), 0.035)
        drum(0.34, 0.03, (x + slip, y - slip, count * 0.18 - 0.02), paint(CORAL if count == 10 else color, 0.35), 0.012)


def chain():
    """Two links through each other."""
    for color, at, turn in ((CORAL, (-0.62, 0, 0.98), (90, 24, 0)), (PINK, (0.66, 0, 0.9), (62, -20, 0))):
        long, r = 0.42, 0.58
        loop = [(long * s + r * math.cos(a), r * math.sin(a), 0) for s, first in ((1, -90), (-1, 90)) for a in (math.radians(first + 15 * k) for k in range(13))]
        o = tube(loop, 0.24, gloss(color), at, turn)
        o.data.splines[0].use_cyclic_u = True


def van():
    """A small removal van, on its way to the right."""
    box((2.35, 1.35, 1.5), (-0.5, 0, 0.34), gloss(WHITE), 0.16)
    box((1.05, 1.3, 1.02), (1.14, 0, 0.34), gloss(CORAL), 0.2)
    box((0.62, 1.12, 0.46), (1.4, 0, 0.8), paint("#1b2350", 0.08), 0.1)
    box((2.36, 1.37, 0.26), (-0.5, 0, 0.62), gloss(CORAL), 0.02)
    for x in (-1.05, 1.02):
        for y in (-0.6, 0.6):
            for r, w, m in ((0.38, 0.26, paint(INK, 0.6)), (0.2, 0.3, gloss(SUN))):
                disc(r, w, (x, y, 0.38), m, 0.05)
    for y in (-0.42, 0.42):
        o = drum(0.11, 0.06, (0, 0, 0), glow(SUN, 1.5), 0.02, (0, 90, 0))
        o.location = (1.67, y, 0.62)


def clock():
    """An alarm clock with two bells."""
    disc(1.0, 0.62, (0, 0, 1.22), gloss(MINT), 0.14)
    disc(0.82, 0.05, (0, -0.32, 1.22), paint(WHITE, 0.4))
    for k in range(12):
        a = math.radians(30 * k)
        disc(0.05 if k % 3 else 0.075, 0.03, (0.66 * math.sin(a), -0.35, 1.22 + 0.66 * math.cos(a)), paint(VIOLET, 0.4), 0.005)
    for long, a, thick in ((0.36, -58, 0.055), (0.54, 34, 0.042)):
        a = math.radians(a)
        tube([(0, -0.38, 1.22), (long * math.sin(a), -0.38, 1.22 + long * math.cos(a))], thick, paint(INK, 0.4))
    disc(0.09, 0.08, (0, -0.38, 1.22), gloss(CORAL), 0.02)
    for side in (-1, 1):
        turned([(0.44, 0), (0.42, 0.14), (0.28, 0.33), (0, 0.4)], (side * 0.56, 0, 2.14), gloss(SUN), 0.04, (0, side * 32, 0))
        tube([(side * 0.5, 0, 0.4), (side * 0.78, 0, 0)], 0.11, gloss(SUN))
    tube([(-0.3, 0, 2.5), (-0.24, 0, 2.86), (0.24, 0, 2.86), (0.3, 0, 2.5)], 0.06, metal())


# On the free app's windows


def lifebuoy():
    turn, r, red, white = (90, 0, 0), 1.0, gloss(CORAL), gloss(WHITE)
    for k in range(4):
        for first, last, m, thick in ((-21, 21, red, 0.4), (21, 69, white, 0.37)):
            arc = [(r * math.cos(a), r * math.sin(a), 0) for a in (math.radians(45 + 90 * k + first + (last - first) * s / 12) for s in range(13))]
            tube(arc, thick, m, (0, 0, 1.4), turn)
        a, b = math.radians(45 + 90 * k), math.radians(135 + 90 * k)
        rope = [(1.42 * math.cos(a), 1.42 * math.sin(a), 0), (1.62 * math.cos((a + b) / 2), 1.62 * math.sin((a + b) / 2), 0), (1.42 * math.cos(b), 1.42 * math.sin(b), 0)]
        # Under the ring it lies on the floor.
        tube([(x, max(y, -1.36), z) for x, y, z in rope], 0.05, paint(SAND, 0.8), (0, 0, 1.4), turn)


def hourglass():
    for z in (0, 2.94):
        drum(1.02, 0.24, (0, 0, z), gloss(VIOLET), 0.08)
    for k in range(3):
        a = math.radians(30 + 120 * k)
        tube([(0.88 * math.cos(a), 0.88 * math.sin(a), 0.2), (0.88 * math.cos(a), 0.88 * math.sin(a), 3)], 0.07, gloss(SUN))
    turned([(0.7, 0), (0.78, 0.35), (0.62, 0.95), (0.12, 1.35), (0.62, 1.75), (0.78, 2.35), (0.7, 2.7)], (0, 0, 0.24), clear())
    sand = paint(CORAL, 0.7)
    turned([(0.66, 0), (0.66, 0.2), (0.32, 0.56), (0, 0.74)], (0, 0, 0.27), sand)
    turned([(0.05, 1.42), (0.46, 1.72), (0.6, 1.96), (0.3, 1.99), (0, 1.93)], (0, 0, 0.24), sand)
    tube([(0, 0, 0.9), (0, 0, 1.7)], 0.025, sand)


def scales():
    drum(0.92, 0.24, (0, 0, 0), gloss(GREEN), 0.09)
    turned([(0.4, 0), (0.17, 0.3), (0.12, 1.2), (0.12, 2.6)], (0, 0, 0.2), gloss(GREEN))
    ball(0.21, (0, 0, 2.72), gloss(SUN))
    tube([(-1.5, 0, 2.72), (0, 0, 2.82), (1.5, 0, 2.72)], 0.085, gloss(SUN))
    for x in (-1.5, 1.5):
        ball(0.12, (x, 0, 2.6), gloss(SUN))
        for a in (math.radians(90 + 120 * k) for k in range(3)):
            tube([(x, 0, 2.66), (x + 0.64 * math.cos(a), 0.64 * math.sin(a), 1.02)], 0.02, metal())
        turned([(0, 0), (0.4, 0.05), (0.72, 0.3)], (x, 0, 0.74), gloss(MINT), 0.05)
        box((0.62, 0.62, 0.62), (x, 0, 0.82), gloss(VIOLET), 0.07, (0, 0, 18))


def magnifier():
    box((1.25, 1.25, 1.25), (-0.95, 0.1, 0), gloss(COBALT), 0.13)
    tilt = math.radians(52)
    along = Vector((-math.cos(tilt), 0, math.sin(tilt)))
    foot = Vector((1.75, -0.1, 0.16))
    middle = foot + along * 2.75
    tube([foot, foot + along * 1.35], 0.19, gloss(CORAL))
    tube([foot + along * 1.3, foot + along * 1.8], 0.09, metal())
    ring(0.98, 0.15, middle, gloss(WHITE), (90, 0, 0))
    lens = ball(0.94, (0, 0, 0), clear())
    lens.location, lens.scale = middle, (1, 0.12, 1)


# On Pro's three steps


def switch():
    box((1.75, 0.34, 2.4), (0, 0, 0.1), gloss(WHITE), 0.16, segments=10)
    box((1.15, 0.8, 0.2), (0, 0, 0), gloss(WHITE), 0.08)
    box((0.92, 0.12, 1.5), (0, -0.15, 0.55), paint("#cfd3e6", 0.4), 0.05)
    box((0.8, 0.3, 1.36), (0, -0.2, 0.62), gloss(SUN), 0.08, (9, 0, 0))


def coin():
    disc(1.25, 0.34, (0, 0, 1.25), gloss(SUN), 0.07)
    ring(1.06, 0.06, (0, -0.17, 1.25), gloss(AMBER), (90, 0, 0))
    sign("1", 1.75, (-0.05, -0.18, 1.25), gloss(AMBER), 0.05, 0.03, middle=True)


def doorkey():
    gold = gloss(SUN)
    drum(0.95, 0.3, (0, 0, 0), gloss(WHITE), 0.1)
    tube([(0, 0, 0.2), (0, 0, 2.6)], 0.16, gold)
    for z in (2.3, 2.52):
        drum(0.27, 0.13, (0, 0, z), gold, 0.05)
    ring(0.6, 0.17, (0, 0, 3.34), gold, (90, 0, 0))
    for z, wide in ((0.62, 0.62), (1.02, 0.46)):
        box((wide, 0.2, 0.26), (0.1 + wide / 2, 0, z), gold, 0.05)


# In the home page's other sections


def barrier():
    """Not through yet."""
    wide, high, stripe = 5.6, 0.92, 0.7
    box((wide, 0.24, high), (0, 0, 1.25), gloss(WHITE), 0.08)
    for k in range(int(wide / stripe / 2)):
        x = -wide / 2 + 0.12 + k * stripe * 2
        panel([(x, 0), (x + stripe, 0), (x + stripe + 0.5, high - 0.06), (x + 0.5, high - 0.06)], 0.02, (0, -0.125, 1.28), gloss(CORAL), bevel=0.012)
    for x in (-1.95, 1.95):
        box((0.24, 0.24, 2.5), (x, 0.24, 0.12), gloss(WHITE), 0.05)
        box((0.42, 1.7, 0.2), (x, 0.24, 0), gloss(COBALT), 0.08)
        drum(0.2, 0.12, (x, 0.24, 2.62), paint(INK), 0.03)
        ball(0.27, (x, 0.24, 2.68), glow(AMBER, 1.6))


def stamp():
    box((2.3, 1.3, 0.16), (0, 0, 0), paint(CORAL, 0.6), 0.03)
    box((2.4, 1.4, 0.46), (0, 0, 0.14), gloss(COBALT), 0.12)
    turned([(0.5, 0), (0.34, 0.16), (0.2, 0.62), (0.36, 1.1), (0.52, 1.5), (0.4, 1.9), (0, 2.02)], (0, 0, 0.58), gloss(SUN))


# The free tools


def calculator():
    box((2.1, 0.62, 2.85), (0, 0, 0), gloss(VIOLET), 0.2, segments=10)
    box((1.62, 0.1, 0.6), (0, -0.3, 2.0), paint(MINT, 0.25), 0.04)
    for row in range(4):
        for column in range(4):
            tall = column == 3 and row == 0
            if column == 3 and row == 1:
                continue
            color = CORAL if tall else SUN if column == 3 else WHITE
            box((0.32, 0.16, 0.72 if tall else 0.32), ((column - 1.5) * 0.42, -0.32, 0.22 + row * 0.41), gloss(color), 0.05)


def signpost():
    drum(0.72, 0.22, (0, 0, 0), gloss(GREEN), 0.08)
    tube([(0, 0, 0.1), (0, 0, 3.3)], 0.11, gloss(WHITE))
    ball(0.17, (0, 0, 3.26), gloss(WHITE))
    for z, side, long, color in ((2.35, 1, 1.75, SUN), (1.45, -1, 1.55, CORAL)):
        board = [(-0.5 * side, 0), (long * side - 0.36 * side, 0), (long * side, 0.33), (long * side - 0.36 * side, 0.66), (-0.5 * side, 0.66)]
        panel(board, 0.16, (0, -0.14, z), gloss(color), bevel=0.05)


def envelope():
    box((2.9, 0.26, 1.9), (0, 0, 0), gloss(WHITE), 0.07)
    panel([(-1.3, 1.82), (0, 0.78), (1.3, 1.82)], 0.05, (0, -0.14, 0), gloss(PINK), bevel=0.03)
    disc(0.36, 0.14, (0, -0.2, 0.86), gloss(CORAL), 0.05)
    disc(0.22, 0.04, (0, -0.27, 0.86), gloss(RED), 0.02)


def door():
    arch(2.3, 3.3, 0.5, 0.26, (0, 0, 0), gloss(VIOLET))
    box((2.5, 0.8, 0.14), (0, 0, -0.14), gloss(WHITE), 0.05)
    # Hung on its left side, a little open.
    leaf = [(0, 0.03), (1.72, 0.03)] + [(0.86 + 0.86 * math.cos(math.pi * k / 48), 2.12 + 0.86 * math.sin(math.pi * k / 48)) for k in range(49)]
    turn = -38
    panel(leaf, 0.12, (-0.86, -0.1, 0), gloss(SUN), (90, 0, turn))
    a = math.radians(turn)
    ball(0.12, (-0.86 + 1.46 * math.cos(a) + 0.14 * math.sin(a), -0.1 + 1.46 * math.sin(a) - 0.14 * math.cos(a), 1.24), gloss(CORAL))


def bridge():
    top = [(2.5 - 5.0 * k / 40, 1.5 + 0.42 * math.sin(math.pi * k / 40)) for k in range(41)]
    panel([(-2.5, 0), (-1.25, 0)] + half_circle(1.25, 0.02)[::-1] + [(1.25, 0), (2.5, 0)] + top, 1.3, (0, 0, 0), gloss(CORAL), bevel=0.06)
    for y in (-0.6, 0.6):
        tube([(x, y, z + 0.5) for x, z in top[::4]], 0.07, gloss(WHITE))
        for x, z in top[2::6]:
            tube([(x, y, z), (x, y, z + 0.5)], 0.05, gloss(WHITE))


def calendar():
    box((2.5, 0.5, 2.3), (0, 0, 0), gloss(WHITE), 0.12)
    box((2.54, 0.54, 0.66), (0, 0, 1.68), gloss(CORAL), 0.12)
    for x in (-0.7, 0.7):
        ring(0.2, 0.06, (x, 0, 2.36), metal(), (0, 90, 0))
    sign("30", 1.35, (0, -0.25, 0.86), paint(VIOLET, 0.35), 0.02, 0.01, middle=True)


def tag():
    lean = (90, 0, 0)
    panel([(-0.95, 0), (0.95, 0), (0.95, 2.1), (0.45, 2.75), (-0.45, 2.75), (-0.95, 2.1)], 0.22, (0, 0, 0.06), gloss(SUN), lean, 0.06)
    disc(0.17, 0.3, (0, 0, 2.3), paint(INK), 0)
    ring(0.2, 0.06, (0, -0.16, 2.3), metal(), lean)
    tube([(0, -0.24, 2.3), (0.2, -0.3, 2.85), (0.85, -0.1, 3.25), (1.25, 0.1, 2.7), (1.1, 0.15, 2.0), (1.35, 0.1, 1.5)], 0.05, paint(CORAL, 0.7))
    sign("#", 1.5, (0, -0.17, 1.02), paint(VIOLET, 0.35), 0.02, 0.01, middle=True)


# On the other pages


def plug():
    box((1.5, 1.05, 1.35), (0, 0, 0.5), gloss(GREEN), 0.24, segments=10)
    drum(0.36, 0.42, (0, 0, 0.14), gloss(FOREST), 0.08)
    for x in (-0.38, 0.38):
        box((0.17, 0.34, 0.95), (x, 0, 1.8), metal(), 0.05)
    tube([(0, 0, 0.3), (0.05, -0.05, 0.13), (0.7, -0.35, 0.12), (1.7, -0.25, 0.12), (2.1, 0.4, 0.12), (1.5, 0.85, 0.12), (0.6, 1.2, 0.12), (-0.6, 1.5, 0.12), (-1.9, 1.2, 0.12)], 0.12, paint(INK, 0.5))


def parcels():
    z = 0
    for (w, d, h), turn, color, tape in (((2.7, 1.9, 1.35), 0, "#e8b77a", CORAL), ((1.9, 1.5, 1.05), 14, SUN, VIOLET), ((1.15, 1.0, 0.8), -12, LILAC, CORAL)):
        box((w, d, h), (0, 0, z), paint(color, 0.5), 0.05, (0, 0, turn))
        box((0.34, d + 0.02, h + 0.02), (0, 0, z - 0.005), gloss(tape), 0.05, (0, 0, turn))
        z += h


def pen():
    drum(1.0, 0.34, (0, 0, 0), gloss(COBALT), 0.12)
    ball(0.32, (0, 0, 0.2), gloss(COBALT))
    line = Vector((0.36, 0.05, 0.93)).normalized()
    foot = Vector((0.02, 0, 0.5))
    for start, end, r, m in ((0, 0.7, 0.13, metal(SUN, 0.2)), (0.55, 2.0, 0.21, gloss(VIOLET)), (1.95, 2.15, 0.235, metal(SUN, 0.2)), (2.1, 3.5, 0.23, gloss(VIOLET))):
        tube([foot + line * start, foot + line * end], r, m)
    side = Vector((0.93, 0, -0.36)).normalized() * 0.27
    tube([foot + line * 3.35 + side, foot + line * 2.35 + side], 0.05, metal(SUN, 0.2))


def safe():
    box((2.6, 2.1, 2.6), (0, 0, 0.18), gloss(COBALT), 0.24, segments=10)
    for x in (-0.95, 0.95):
        for y in (-0.7, 0.7):
            drum(0.2, 0.24, (x, y, 0), paint(INK), 0.04)
    box((2.0, 0.16, 2.0), (0, -1.05, 0.48), gloss(SKY), 0.1)
    disc(0.42, 0.16, (-0.35, -1.16, 1.48), gloss(WHITE), 0.05)
    disc(0.2, 0.3, (-0.35, -1.2, 1.48), gloss(CORAL), 0.04)
    for k in range(3):
        a = math.radians(90 + 120 * k)
        tube([(0.52, -1.28, 1.48), (0.52 + 0.3 * math.cos(a), -1.28, 1.48 + 0.3 * math.sin(a))], 0.05, metal())
    disc(0.09, 0.34, (0.52, -1.22, 1.48), metal(), 0.02)
    ring(0.32, 0.06, (0.52, -1.28, 1.48), metal(), (90, 0, 0))


def telephone():
    panel([(-1.45, 0), (1.45, 0), (1.2, 0.62), (0.72, 1.36), (-0.72, 1.36), (-1.2, 0.62)], 1.35, (0, 0, 0.12), gloss(CORAL), bevel=0.14)
    disc(0.56, 0.1, (0, -0.84, 0.72), gloss(WHITE), 0.03)
    for k in range(10):
        a = math.radians(-40 + 29 * k)
        disc(0.078, 0.05, (0.4 * math.cos(a), -0.88, 0.72 + 0.4 * math.sin(a)), paint(PLUM), 0.01)
    disc(0.2, 0.14, (0, -0.88, 0.72), gloss(SUN), 0.04)
    for x in (-0.5, 0.5):
        box((0.22, 0.7, 0.36), (x, 0, 1.5), gloss(CORAL), 0.08)
    tube([(-1.35, 0, 1.92), (-0.8, 0, 2.12), (0, 0, 2.18), (0.8, 0, 2.12), (1.35, 0, 1.92)], 0.2, gloss(CORAL))
    for x in (-1.38, 1.38):
        drum(0.44, 0.36, (x, 0, 1.56), gloss(CORAL), 0.12)


def cut(name, build, side, pixels=960, rest=None):
    """One thing on nothing: `side` degrees round it, seen from a little above. `rest` belongs to it and is in another picture."""
    scene = begin("#e6edff", 0.55)
    build()
    shown = set(bpy.data.objects)
    if rest:
        rest()
        for o in set(bpy.data.objects) - shown:
            o.hide_render = True
    parts = [o for o in bpy.data.objects if o.type in ("MESH", "CURVE", "FONT")]
    bpy.context.view_layer.update()
    corners = [o.matrix_world @ Vector(c) for o in parts for c in o.bound_box]
    low, high = (Vector(f(c[i] for c in corners) for i in range(3)) for f in (min, max))
    middle, reach = (low + high) / 2, (high - low).length
    a = math.radians(side)

    def round_it(x, y, z):
        return middle + Vector((x * math.cos(a) + y * math.sin(a), -x * math.sin(a) + y * math.cos(a), z)) * reach

    softbox(round_it(-1.6, -1.9, 2.3), middle, reach * 0.8, 430 * reach ** 2 / 5, "#fff3e2")
    softbox(round_it(2.4, -1.2, 0.9), middle, reach * 1.6, 110 * reach ** 2 / 5, "#dfe9ff")
    softbox(round_it(0.8, 2.2, 1.8), middle, reach, 170 * reach ** 2 / 5)
    camera = shoot(round_it(0, -4.6, 0.55), middle, 160, 64)
    camera.data.sensor_width = 36
    scene.render.film_transparent = scene.cycles.film_transparent_glass = True
    scene.render.resolution_x = scene.render.resolution_y = pixels // 2 if studio.draft else pixels
    scene.render.image_settings.file_format, scene.render.image_settings.color_mode = "PNG", "RGBA"
    scene.render.filepath = os.path.join(os.path.abspath(studio.out), name + ".png")
    bpy.ops.render.render(write_still=True)


# Each prop and the side it is seen from.
props = {
    "coins": (coins, 14), "chain": (chain, 0), "van": (van, 24), "clock": (clock, 20),
    "lifebuoy": (lifebuoy, 24), "hourglass": (hourglass, 0), "scales": (scales, 14), "magnifier": (magnifier, 12),
    "switch": (switch, 24), "coin": (coin, 28), "doorkey": (doorkey, -18),
    "barrier": (barrier, 0, 1600), "stamp": (stamp, 22), "lock": (lock, 26, 1200, shackle), "shackle": (shackle, 26, 1200, lock),
    "calculator": (calculator, 24), "signpost": (signpost, 14), "envelope": (envelope, 20), "door": (door, -18), "bridge": (bridge, 26),
    "calendar": (calendar, 24), "tag": (tag, -16),
    "plug": (plug, 18), "parcels": (parcels, 26), "pen": (pen, 0), "safe": (safe, 26), "telephone": (telephone, 22),
}

if __name__ == "__main__":
    for name in studio.wanted or props:
        cut(name, *props[name])
