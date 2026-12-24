"""Renders the website's sets: the glass bucket with the sample's files in it, lit and in the dark.

    blender -b -P stage.py -- <output-folder> <shot ...> [--draft]
"""
import math
import os
import re
import sys

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import studio
from studio import *

R, NECK, WALL = 5.0, 1.15, 0.16
RIM = R + NECK
FOOT = 0.42


def clear(color="#eaf2ff"):
    """Glass that lets the light through to what's in it: Cycles would shade it black without caustics."""
    m = paint(color, 0.0, Transmission_Weight=1.0, IOR=1.42)
    t = m.node_tree
    end, body = t.nodes["Material Output"], t.nodes["Principled BSDF"]
    way, through, mix = (t.nodes.new(k) for k in ("ShaderNodeLightPath", "ShaderNodeBsdfTransparent", "ShaderNodeMixShader"))
    through.inputs[0].default_value = linear("#f2f7ff")
    t.links.new(way.outputs["Is Shadow Ray"], mix.inputs[0])
    t.links.new(body.outputs[0], mix.inputs[1])
    t.links.new(through.outputs[0], mix.inputs[2])
    t.links.new(mix.outputs[0], end.inputs[0])
    return m


def group(build, at, turn=0, size=1.0):
    """Builds a thing and takes it to its place."""
    before = set(bpy.data.objects)
    build()
    hub = bpy.data.objects.new("hub", None)
    bpy.context.collection.objects.link(hub)
    for o in set(bpy.data.objects) - before - {hub}:
        if o.parent is None:
            o.parent = hub
    hub.location, hub.scale, hub.rotation_euler = at, (size,) * 3, (0, 0, math.radians(turn))
    return hub


def vessel():
    m = clear()
    steps_ = 40
    outer = [((R + WALL) * math.sin(a), R - (R + WALL) * math.cos(a)) for a in (math.pi / 2 * k / steps_ for k in range(steps_ + 1))] + [(R + WALL, RIM - 0.1), (R + WALL * 0.8, RIM)]
    inner = [(R * 0.995, RIM), (R, RIM - 0.1)] + [(R * math.sin(a), R - R * math.cos(a)) for a in (math.pi / 2 * k / steps_ for k in range(steps_, -1, -1))]
    line, around = outer + inner, 192
    verts = [(max(r, 1e-4) * math.cos(a), max(r, 1e-4) * math.sin(a), z) for r, z in line for a in (2 * math.pi * k / around for k in range(around))]
    faces = [(i * around + k, i * around + (k + 1) % around, (i + 1) * around + (k + 1) % around, (i + 1) * around + k) for i in range(len(line) - 1) for k in range(around)]
    mesh = bpy.data.meshes.new("vessel")
    mesh.from_pydata(verts, [], faces)
    for f in mesh.polygons:
        f.use_smooth = True
    o = add(mesh, m, (0, 0, FOOT))
    ring(R + WALL * 0.6, 0.13, (0, 0, FOOT + RIM), gloss(WHITE))
    return o


# How many of the sample's other files are of each kind, from the bottom up: site/src/story/bucket.ts.
kinds = (("video", 88), ("audio", 4), ("archive", 7), ("other", 1), ("document", 4), ("image", 238))
hues = {"video": (CORAL, "#ff6f5c", "#f2503f"), "audio": (AMBER,), "archive": (GREEN,), "other": (SKY,), "document": (WHITE,), "image": (LILAC, "#b79bff", "#d3c2ff")}


def stack():
    """Where the blocks go, one for each file: a grid that follows the glass and ends in two steps. Then its pitch and the steps' heights."""
    many = sum(n for _, n in kinds)
    top = RIM - 0.3

    def spots(pitch):
        out, layers = [], int((top - 0.35) / pitch)
        for layer in range(layers + 2):
            z = top - (layers - layer) * pitch
            reach = R - (0.1 if layer < layers else 0.45) if z >= R else math.sqrt(max(0, (R - 0.1) ** 2 - (R - z) ** 2))
            side, front = int(reach / pitch) + 1, {layers: 0, layers + 1: 2}.get(layer, -99)
            out.append([(x * pitch, y * pitch, z) for y in range(max(-side, front), side + 1) for x in range(-side, side + 1)
                if math.hypot((abs(x) + 0.5) * pitch, (abs(y) + 0.5) * pitch) <= reach])
        return out

    pitch = 1.4
    while sum(map(len, spots(pitch))) < many:
        pitch *= 0.998
    rows = spots(pitch)
    # What's too many is left out where nobody sees it: inside.
    inside = sorted(rows[len(rows) // 2], key=lambda s: math.hypot(s[0], s[1]))[: sum(map(len, rows)) - many]
    flat = [s for row in rows for s in row if s not in inside]
    return flat, pitch, [top + FOOT - pitch * 0.06 + step * pitch for step in range(3)]


def blocks():
    flat, pitch, _ = stack()
    paints = {c: paint(c, 0.32, Coat_Weight=0.35, Coat_Roughness=0.1) for all_ in hues.values() for c in all_}
    at = 0
    for kind, n in kinds:
        for k in range(n):
            x, y, z = flat[at]
            box((pitch * 0.94, pitch * 0.94, pitch * 0.94), (x, y, z + FOOT), paints[hues[kind][(at * 7 + at // 3) % len(hues[kind])]], 0.09, segments=3)
            at += 1


# The campaign's things on the blocks: which step, where, how far round, how large. Back to front.
things = {
    "aw26-lamp": (lambda: lamp((0, 0, 0), RED, 1, 260), 2, (-2.75, 2.7), 0, 1.22),
    "aw26-arches": (nested_arches, 2, (0.1, 3.1), -6, 1.16),
    "aw26-lamp-night": (night_lamp, 2, (2.85, 2.6), -12, 1.05),
    "aw26-hero": (stair_ball, 1, (-3.75, 0.55), -16, 0.95),
    "aw26-speaker": (lambda: speaker((0, 0, 0), MINT, 1, 14, strap=CORAL), 1, (-1.55, 0.6), 0, 1.02),
    "aw26-vases": (two_vases, 1, (0.45, 0.65), 0, 0.98),
    "aw26-flat-lay": (pencils, 1, (2.2, 0.4), 0, 0.9),
    "aw26-glass": (lambda: color_discs((CORAL, SUN, MINT, LILAC, PINK), 0.72, -56), 1, (3.85, 0.35), 20, 0.72),
    "aw26-chair": (lambda: chair((0, 0, 0), SUN, 1, 16), 0, (-3.2, -1.95), 0, 0.82),
    "aw26-radio": (lambda: radio((0, 0, 0), GREEN, 1, 14), 0, (-0.8, -1.95), -4, 0.88),
    "aw26-headphones": (head_phones, 0, (1.35, -1.75), 0, 0.8),
    "aw26-set-walk": (cine_camera, 0, (3.35, -1.85), 24, 0.68),
    "aw26-glass-turn": (lambda: color_discs((MINT, VIOLET, SUN), 1.0, -44), 0, (-1.75, -3.55), 0, 0.5),
    "aw26-swatches": (swatch_blocks, 0, (0.45, -3.55), -24, 0.6),
}


def bail(tilt):
    """The bucket's handle."""
    r, high = R + 0.42, 1.24
    hub = bpy.data.objects.new("bail", None)
    bpy.context.collection.objects.link(hub)
    arc = [(r * math.cos(math.pi * k / 24), 0, r * high * math.sin(math.pi * k / 24)) for k in range(25)]
    wire = tube(arc, 0.1, metal("#eef2ff", 0.12))
    grip = tube([p for p in arc[9:16]], 0.27, gloss(VIOLET))
    ears = [drum(0.3, 0.34, (0, 0, 0), gloss(WHITE), 0.08, (0, 90, 0)) for _ in range(2)]
    for side, ear in zip((-1, 1), ears):
        ear.location = (side * (R + 0.34), 0, 0)
    for o in (wire, grip, *ears):
        o.parent = hub
    hub.location, hub.rotation_euler = (0, 0, FOOT + RIM - 0.35), (math.radians(tilt), 0, 0)


def bucket(dark=False, empty=False, alone=False):
    scene = begin("#9db4ff" if dark else SKY, 0.13 if dark else 0.42)
    # These come out as the page's own deep and blue.
    backdrop = sweep("#4189e2" if dark else "#0a5fe0", back=12, bend=8)
    ring(R * 0.5, 0.36, (0, 0, 0.36), gloss(WHITE))
    vessel()
    blocks()
    tops = stack()[2]
    if not empty:
        for name, (build, step, (x, y), turn, size) in things.items():
            group(build, (x, y, tops[step]), turn, size)
    bail(BAIL)
    if dark:
        for o in list(bpy.data.objects):
            if o.type == "LIGHT":
                bpy.data.objects.remove(o)
        for m in bpy.data.materials:
            m.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 0
        # The rims draw the outlines; the paper stays as dark as the page.
        lit_by_rims = bpy.data.collections.new("things")
        for o in bpy.data.objects:
            if o.type in ("MESH", "CURVE") and o is not backdrop:
                lit_by_rims.objects.link(o)
        for at, power in (((-13, 7, 13), 900), ((14, 6, 11), 500)):
            rim = softbox(at, (0, 0, 7), 2.5, power, "#6f92ff")
            rim.light_linking.receiver_collection = lit_by_rims
    else:
        lights()
    if alone:
        # Without its paper, so something can stand behind the glass.
        backdrop.visible_camera = backdrop.visible_transmission = False
        scene.render.film_transparent = scene.cycles.film_transparent_glass = True
    shoot((0, -58, 19), (0, 0, 6.3), 112, 40)
    scene.render.resolution_x = scene.render.resolution_y = 800 if studio.draft else 2000
    return scene


def lights():
    softbox((-12, -15, 18), (0, 0, 4), 3, 6800, "#fff1dd")
    softbox((17, -11, 9), (0, 0, 5), 10, 1700, "#dfe9ff")
    softbox((-18, -10, 6), (0, 0, 4), 2.4, 1500, "#ffffff")
    softbox((2, 6, 17), (0, 0, 6), 3, 900, "#ffffff")


def turning(folder):
    """Each thing where it stands in the bucket, alone and without a background, and then once round."""
    os.makedirs(folder, exist_ok=True)
    tops = stack()[2]
    for name, (build, step, (x, y), turn, size) in things.items():
        if studio.wanted[1:] and name not in studio.wanted[1:]:
            continue
        scene = begin(SKY, 0.42)
        sweep("#0a5fe0", back=12, bend=8).visible_camera = False
        hub = group(build, (x, y, tops[step]), turn, size)
        lights()
        camera = shoot((0, -58, 19), (0, 0, 6.3), 112, 40)
        scene.render.resolution_x = scene.render.resolution_y = 1500
        scene.render.film_transparent = scene.render.use_border = scene.render.use_crop_to_border = True
        scene.render.use_persistent_data = True
        scene.cycles.samples = 24 if studio.draft else 96
        scene.render.image_settings.file_format, scene.render.image_settings.color_mode = "PNG", "RGBA"
        # The smallest square that holds it whichever way it faces.
        bpy.context.view_layer.update()
        parts = [o for o in hub.children_recursive if o.type in ("MESH", "CURVE")]
        corners = [o.matrix_world @ Vector(c) for o in parts for c in o.bound_box]
        reach = max(math.hypot(c.x - x, c.y - y) for c in corners)
        low, high = min(c.z for c in corners), max(c.z for c in corners)
        seen = [world_to_camera_view(scene, camera, Vector((x + a * reach, y + b * reach, z))) for a in (-1, 1) for b in (-1, 1) for z in (low, high)]
        left, right = min(p.x for p in seen), max(p.x for p in seen)
        under, over = min(p.y for p in seen), max(p.y for p in seen)
        side, cx, cy = max(right - left, over - under), (left + right) / 2, (under + over) / 2
        r = scene.render
        r.border_min_x, r.border_max_x, r.border_min_y, r.border_max_y = cx - side / 2, cx + side / 2, cy - side / 2, cy + side / 2
        for k in range(1 if name in round_things else TURNS):
            hub.rotation_euler.z = math.radians(turn + 360 * k / TURNS)
            r.filepath = os.path.join(folder, f"{name[5:]}-{k:02d}.png")
            bpy.ops.render.render(write_still=True)
        # Where the square lies in the picture, from its top left corner.
        print("PLACE", name[5:], round(cx - side / 2, 5), round(1 - cy - side / 2, 5), round(side, 5))


# Pro


def price():
    """The price the site asks, so the picture can't say another."""
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../site/src/data/pro.ts")) as f:
        return re.search(r"price = (\d+)", f.read()).group(1)


def figure(text, at, height, turn=0, on=True):
    """A digit as a sign: a box with a face that lights up."""
    hub = bpy.data.objects.new("figure", None)
    bpy.context.collection.objects.link(hub)
    font = bpy.data.fonts.load(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../site/src/assets/fonts/funnel-display-800.ttf"))
    for depth, y, offset, m in ((0.62, 0, 0, gloss(AMBER)), (0.05, -0.65, -0.075, glow("#ffbe3d", 2.6) if on else paint("#6d45b8", 0.3))):
        words = bpy.data.curves.new("figure", "FONT")
        words.body, words.size, words.extrude, words.offset, words.font, words.align_x = text, height / 0.7, depth, offset, font, "CENTER"
        words.bevel_depth, words.bevel_resolution = (0.05, 5) if depth > 0.1 else (0, 0)
        words.resolution_u = 24
        part = add(words, m, (0, y, 0.05), (90, 0, 0))
        part.parent = hub
        bpy.context.view_layer.update()
        # A dollar sign reaches below the line; it stands on the floor all the same.
        floor = min((part.matrix_world @ Vector(c)).z for c in part.bound_box) if depth > 0.1 else floor
        part.location.z -= floor
    hub.location, hub.rotation_euler = at, (0, 0, math.radians(turn))


def pro(on=True):
    scene = begin("#d3b8ff", 0.1)
    sweep("#8a2fd6", back=7, bend=5)
    for text, x, y, turn in zip("$" + price(), (-3.1, 0.05, 3.2), (0.1, 0, 0.1), (5, 0, -5)):
        figure(text, (x, y, 0), 4.4, turn, on)
    for build, at, turn, size in ((coins, (-5.3, -1.0, 0), 0, 0.95), (chain, (-1.5, -2.9, 0), 20, 0.62), (van, (1.75, -3.0, 0), -24, 0.68), (clock, (5.4, -1.2, 0), -14, 0.95)):
        group(build, at, turn, size)
    if on:
        # What the signs throw on the floor: their faces alone would light it unevenly.
        softbox((0, -1.6, 2.6), (0, -6, 0), 5, 260, "#ffb84d")
    softbox((-9, -11, 13), (0, 0, 2), 3, 1500 if on else 520, "#e9dcff")
    softbox((11, -7, 7), (0, 0, 2), 6, 420 if on else 160, "#b9a2ff")
    softbox((0, 1.5, 11), (0, 0.4, 0), 6, 900 if on else 200, "#ffd9a0")
    softbox((0, 5, 12), (0, 0, 3), 4, 700 if on else 260, "#c9b4ff")
    shoot((0, -34, 6.6), (0, 0, 2.3), 75, 90)
    scene.render.resolution_x, scene.render.resolution_y = (900, 540) if studio.draft else (2400, 1440)
    return scene


# The keyboard's keys, one picture each. All stand in the same place, so they share a scale.

caps = {
    "command": (1.25, VIOLET, "command", WHITE), "k": (1, WHITE, "K", INK), "space": (3.1, SUN, "space", INK), "f": (1, CORAL, "F", WHITE),
    "option": (1.25, MINT, "option", INK), "i": (1, COBALT, "I", WHITE), "up": (1, PINK, "up", INK), "link": (2.1, INK, "s3://", WHITE),
}


def keys(folder):
    os.makedirs(folder, exist_ok=True)
    for name, (wide, color, legend, ink) in caps.items():
        if studio.wanted[1:] and name not in studio.wanted[1:]:
            continue
        scene = begin("#e6edff", 0.6)
        key(wide, (0, 0, 0), color, legend, ink)
        softbox((-4, -5, 8), (0, 0, 0), 2.4, 620, "#fff3e2")
        softbox((6, -3, 3), (0, 0, 0), 4, 160, "#dfe9ff")
        shoot((0, -7.4, 12.4), (0, 0, 0.3), 140, 90)
        scene.render.resolution_x, scene.render.resolution_y = (440, 180) if studio.draft else (1320, 540)
        scene.render.film_transparent = True
        scene.render.image_settings.file_format, scene.render.image_settings.color_mode = "PNG", "RGBA"
        scene.render.filepath = os.path.join(folder, name + ".png")
        bpy.ops.render.render(write_still=True)


BAIL, TURNS = -9, 16
round_things = ("aw26-lamp", "aw26-speaker", "aw26-vases")
stills = {
    "lit": lambda: bucket(), "dark": lambda: bucket(dark=True), "empty": lambda: bucket(empty=True), "alone": lambda: bucket(empty=True, alone=True),
    "pro-on": lambda: pro(), "pro-off": lambda: pro(on=False),
}

if __name__ == "__main__":
    folder = os.path.abspath(studio.out)
    if studio.wanted[0] in ("things", "keys"):
        {"things": turning, "keys": keys}[studio.wanted[0]](os.path.join(folder, studio.wanted[0]))
        sys.exit()
    for name in studio.wanted:
        scene = stills[name]()
        scene.render.image_settings.file_format, scene.render.image_settings.color_mode = "PNG", "RGBA"
        scene.render.filepath = os.path.join(folder, name + ".png")
        bpy.ops.render.render(write_still=True)
