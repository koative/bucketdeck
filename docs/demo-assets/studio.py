"""Renders the sample bucket's pictures: product shots of a design brand that doesn't exist.

    blender -b -P studio.py -- <output-folder> [scene ...] [--draft]
    blender -b -P studio.py -- <output-folder> [object ...] --objects [--draft]

With --objects it renders what the pictures show, one thing at a time and without a background, for the website.
"""
import math
import os
import subprocess
import sys
import tempfile

import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1 :]
draft, cut_out = "--draft" in args, "--objects" in args
out, *wanted = [a for a in args if not a.startswith("--")]

COBALT, NAVY, SKY = "#1f4fe0", "#0b1a5c", "#7fb0ff"
CORAL, PINK, RED = "#ff5a47", "#ffb3b8", "#e0301e"
AMBER, SUN, SAND = "#ff9d0a", "#ffc933", "#f0dcc0"
VIOLET, LILAC, PLUM = "#7a3cf0", "#c4adff", "#3a1478"
MINT, GREEN, FOREST = "#9fe6c4", "#12a06a", "#0c5a40"
WHITE, INK = "#f4f1ec", "#14141c"


# Materials


def linear(hex):
    rgb = [int(hex[i : i + 2], 16) / 255 for i in (1, 3, 5)]
    return [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in rgb] + [1]


def paint(color, rough=0.42, **inputs):
    m = bpy.data.materials.new(color)
    m.use_nodes = True
    shader = m.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = linear(color)
    shader.inputs["Roughness"].default_value = rough
    for name, value in inputs.items():
        shader.inputs[name.replace("_", " ")].default_value = value
    return m


def gloss(color):
    return paint(color, 0.18, Coat_Weight=0.6, Coat_Roughness=0.05)


def glass(color, rough=0.02):
    return paint(color, rough, Transmission_Weight=1.0, IOR=1.3)


def metal(color="#d8d8dc", rough=0.22):
    return paint(color, rough, Metallic=1.0)


def glow(color, strength):
    return paint(color, Emission_Color=linear(color), Emission_Strength=strength)


def fabric(color, scale=26, depth=0.5):
    m = paint(color, 0.9, Sheen_Weight=0.4)
    t = m.node_tree
    where, loops, bump = (t.nodes.new(k) for k in ("ShaderNodeTexCoord", "ShaderNodeTexVoronoi", "ShaderNodeBump"))
    loops.inputs["Scale"].default_value = scale
    bump.inputs["Strength"].default_value, bump.inputs["Distance"].default_value = depth, 0.05
    t.links.new(where.outputs["Object"], loops.inputs["Vector"])
    t.links.new(loops.outputs["Distance"], bump.inputs["Height"])
    t.links.new(bump.outputs[0], t.nodes["Principled BSDF"].inputs["Normal"])
    return m


def tinted(color):
    """Coloured acrylic: light passes straight through, so it throws a coloured shadow."""
    m = bpy.data.materials.new(color)
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()
    through, shine, mix, facing, end = (t.nodes.new(k) for k in ("ShaderNodeBsdfTransparent", "ShaderNodeBsdfGlossy",
        "ShaderNodeMixShader", "ShaderNodeFresnel", "ShaderNodeOutputMaterial"))
    through.inputs[0].default_value, shine.inputs[1].default_value = linear(color), 0.05
    facing.inputs[0].default_value = 1.35
    # The far side of a sheet would reflect itself black.
    side, front = t.nodes.new("ShaderNodeNewGeometry"), t.nodes.new("ShaderNodeMath")
    front.operation, front.use_clamp = "SUBTRACT", True
    t.links.new(facing.outputs[0], front.inputs[0])
    t.links.new(side.outputs["Backfacing"], front.inputs[1])
    t.links.new(front.outputs[0], mix.inputs[0])
    t.links.new(through.outputs[0], mix.inputs[1])
    t.links.new(shine.outputs[0], mix.inputs[2])
    t.links.new(mix.outputs[0], end.inputs[0])
    return m


def grille(color, hole, count, flat=False):
    """A sheet with round holes punched in rows; `flat` for panels, otherwise around a cylinder."""
    m = paint(color, 0.5)
    t = m.node_tree
    n, link = t.nodes, t.links
    uv = n.new("ShaderNodeUVMap")
    size = n.new("ShaderNodeMapping")
    size.inputs["Scale"].default_value = (count[0], count[1], 1)
    split = n.new("ShaderNodeSeparateXYZ")
    link.new(uv.outputs[0], size.inputs[0])
    link.new(size.outputs[0], split.inputs[0])

    def math_node(op, a, b=None):
        node = n.new("ShaderNodeMath")
        node.operation = op
        for i, v in enumerate((a, b)):
            if v is None:
                continue
            if isinstance(v, (int, float)):
                node.inputs[i].default_value = v
            else:
                link.new(v, node.inputs[i])
        return node.outputs[0]

    row = math_node("FLOOR", split.outputs[1])
    shift = math_node("MULTIPLY", math_node("MODULO", row, 2), 0.5)
    x = math_node("SUBTRACT", math_node("FRACT", math_node("ADD", split.outputs[0], shift)), 0.5)
    y = math_node("SUBTRACT", math_node("FRACT", split.outputs[1]), 0.5)
    far = math_node("SQRT", math_node("ADD", math_node("MULTIPLY", x, x), math_node("MULTIPLY", y, y)))
    inside = math_node("LESS_THAN", far, 0.3)
    mix = n.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.inputs["A"].default_value = linear(color)
    mix.inputs["B"].default_value = linear(hole)
    link.new(inside, mix.inputs["Factor"])
    link.new(mix.outputs["Result"], n["Principled BSDF"].inputs["Base Color"])
    return m


# Shapes


def add(mesh_or_curve, material, at=(0, 0, 0), turn=(0, 0, 0), name="part"):
    o = bpy.data.objects.new(name, mesh_or_curve)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(material)
    o.location, o.rotation_euler = at, [math.radians(a) for a in turn]
    return o


def finish(o, material, bevel=0.0, turn=(0, 0, 0), segments=6):
    o.data.materials.append(material)
    o.rotation_euler = [math.radians(a) for a in turn]
    if bevel:
        b = o.modifiers.new("edge", "BEVEL")
        b.width, b.segments, b.limit_method = bevel, segments, "ANGLE"
    for p in o.data.polygons:
        p.use_smooth = True
    o.data.set_sharp_from_angle(angle=math.radians(40))
    s = o.modifiers.new("normals", "WEIGHTED_NORMAL")
    s.keep_sharp = True
    return o


def box(size, at, material, bevel=0.05, turn=(0, 0, 0), segments=6):
    """`at` is the middle of the bottom face."""
    bpy.ops.mesh.primitive_cube_add(size=1, location=(at[0], at[1], at[2] + size[2] / 2))
    o = bpy.context.object
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return finish(o, material, bevel, turn, segments)


def drum(radius, height, at, material, bevel=0.05, turn=(0, 0, 0)):
    bpy.ops.mesh.primitive_cylinder_add(
        radius=radius, depth=height, vertices=160, location=(at[0], at[1], at[2] + height / 2))
    return finish(bpy.context.object, material, bevel, turn)


def ball(radius, at, material):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=radius, segments=96, ring_count=48, location=(at[0], at[1], at[2] + radius))
    return finish(bpy.context.object, material)


def ring(radius, thick, at, material, turn=(0, 0, 0)):
    bpy.ops.mesh.primitive_torus_add(
        major_radius=radius, minor_radius=thick, major_segments=160, minor_segments=40, location=at)
    return finish(bpy.context.object, material, 0, turn)


def curve(points, steps=14):
    """A smooth line through the points."""
    p = [Vector(points[0]) * 2 - Vector(points[1])] + [Vector(q) for q in points]
    p.append(p[-1] * 2 - p[-2])
    line = []
    for i in range(1, len(p) - 2):
        for s in range(steps):
            t = s / steps
            line.append(0.5 * (2 * p[i] + (p[i + 1] - p[i - 1]) * t
                + (2 * p[i - 1] - 5 * p[i] + 4 * p[i + 1] - p[i + 2]) * t * t
                + (3 * p[i] - p[i - 1] - 3 * p[i + 1] + p[i + 2]) * t ** 3))
    return line + [p[-2]]


def turned(outline, at, material, wall=0.0, turn=(0, 0, 0)):
    """A pot thrown on a wheel: `outline` runs from the bottom up as (radius, height)."""
    line, around = curve([(r, 0, z) for r, z in outline]), 160
    verts = [(max(p.x, 0) * math.cos(a), max(p.x, 0) * math.sin(a), p.z)
        for p in line for a in (2 * math.pi * k / around for k in range(around))]
    faces = [(i * around + k, i * around + (k + 1) % around, (i + 1) * around + (k + 1) % around, (i + 1) * around + k)
        for i in range(len(line) - 1) for k in range(around)]
    mesh = bpy.data.meshes.new("pot")
    mesh.from_pydata(verts, [], faces)
    o = add(mesh, material, at, turn)
    for f in mesh.polygons:
        f.use_smooth = True
    if wall:
        s = o.modifiers.new("wall", "SOLIDIFY")
        s.thickness, s.offset = wall, -1
        b = o.modifiers.new("lip", "BEVEL")
        b.width, b.segments, b.limit_method = wall * 0.45, 4, "ANGLE"
    return o


def tube(points, radius, material, at=(0, 0, 0), turn=(0, 0, 0), flat=1.0):
    c = bpy.data.curves.new("tube", "CURVE")
    c.dimensions, c.bevel_depth, c.bevel_resolution, c.use_fill_caps = "3D", radius, 12, True
    s = c.splines.new("POLY")
    line = curve(points)
    s.points.add(len(line) - 1)
    for point, p in zip(s.points, line):
        point.co = (*p, 1)
    s.use_smooth = True
    return add(c, material, at, turn)


def panel(outline, depth, at, material, turn=(90, 0, 0), bevel=0.03):
    """A flat shape cut from a thick sheet, standing up."""
    c = bpy.data.curves.new("panel", "CURVE")
    c.dimensions, c.fill_mode, c.extrude, c.bevel_depth, c.bevel_resolution = "2D", "BOTH", depth / 2, bevel, 5
    s = c.splines.new("POLY")
    s.points.add(len(outline) - 1)
    for point, (x, y) in zip(s.points, outline):
        point.co = (x, y, 0, 1)
    s.use_cyclic_u = True
    return add(c, material, at, turn)


def half_circle(radius, height, steps=64):
    return [(radius * math.cos(math.pi * k / steps), height + radius * math.sin(math.pi * k / steps)) for k in range(steps + 1)]


def arch(width, height, depth, wall, at, material, turn=0):
    """A doorway with a round top; `height` includes the round part."""
    outer = [(width / 2, 0)] + half_circle(width / 2, height - width / 2) + [(-width / 2, 0)]
    inner = width / 2 - wall
    hole = [(inner, 0)] + half_circle(inner, height - width / 2) + [(-inner, 0)]
    return panel(outer + hole[::-1], depth, at, material, (90, 0, turn))


def steps(count, size, at, material, turn=0):
    w, run, rise = size
    corner = [(0, 0)]
    for k in range(count):
        corner += [(k * run, (k + 1) * rise), ((k + 1) * run, (k + 1) * rise)]
    corner += [(count * run, 0)]
    return panel(corner, w, at, material, (90, 0, turn), 0.02)


# Products


def lamp(at, color, size=1.0, light=60, stem=WHITE, warm="#ffb765"):
    x, y, z = at
    s = size
    foot = gloss(color)
    turned([(0, 0), (0.62 * s, 0.0), (0.66 * s, 0.05 * s), (0.6 * s, 0.12 * s), (0.2 * s, 0.24 * s), (0.11 * s, 0.6 * s),
        (0.1 * s, 1.3 * s), (0.14 * s, 1.75 * s)], at, foot)
    turned([(1.14 * s, 0), (1.13 * s, 0.16 * s), (1.02 * s, 0.5 * s), (0.78 * s, 0.82 * s), (0.42 * s, 1.03 * s), (0, 1.1 * s)],
        (x, y, z + 1.42 * s), foot, wall=0.045 * s)
    ball(0.24 * s, (x, y, z + 1.55 * s), glow(warm, 9))
    drum(1.07 * s, 0.02 * s, (x, y, z + 1.47 * s), glow(warm, 2.2), 0)
    bulb = bpy.data.lights.new("bulb", "POINT")
    bulb.energy, bulb.color, bulb.shadow_soft_size = light * s * s, linear(warm)[:3], 0.35 * s
    o = bpy.data.objects.new("bulb", bulb)
    o.location = (x, y, z + 1.3 * s)
    bpy.context.collection.objects.link(o)


def speaker(at, color, size=1.0, turn=0, cap=WHITE, strap=INK):
    x, y, z = at
    s = size
    drum(0.7 * s, 0.16 * s, at, gloss(color), 0.05 * s)
    drum(0.7 * s, 1.5 * s, (x, y, z + 0.13 * s), grille(color, INK, (96, 34)), 0)
    drum(0.71 * s, 0.16 * s, (x, y, z + 1.6 * s), gloss(color), 0.06 * s)
    drum(0.5 * s, 0.05 * s, (x, y, z + 1.745 * s), paint(cap), 0.02 * s)
    drum(0.07 * s, 0.05 * s, (x + 0.24 * s, y, z + 1.775 * s), gloss(color), 0.015 * s)
    a = math.radians(turn)
    side = Vector((math.cos(a), math.sin(a), 0))
    middle = Vector((x, y, z + 1.68 * s))
    tube([middle - side * 0.72 * s, middle - side * 0.76 * s + Vector((0, 0, 0.35 * s)), middle + Vector((0, 0, 0.72 * s)),
        middle + side * 0.76 * s + Vector((0, 0, 0.35 * s)), middle + side * 0.72 * s], 0.055 * s, paint(strap, 0.6))


def radio(at, color, size=1.0, turn=0, face=WHITE):
    a = math.radians(turn)

    def place(px, py, pz):
        return (at[0] + (px * math.cos(a) - py * math.sin(a)) * size, at[1] + (px * math.sin(a) + py * math.cos(a)) * size, at[2] + pz * size)

    s = size
    box((2.6 * s, 0.9 * s, 1.5 * s), place(0, 0, 0.08), gloss(color), 0.26 * s, (0, 0, turn), 12)
    for px in (-0.9, 0.9):
        drum(0.09 * s, 0.12 * s, place(px, 0, 0), paint(INK), 0.02 * s)
    front = (90, 0, turn)

    def disc(r, h, px, pz, material, bevel):
        o = drum(r * s, h * s, (0, 0, 0), material, bevel * s, front)
        o.location = place(px, -0.45 - h / 2 + 0.01, pz)
        return o

    disc(0.56, 0.05, -0.58, 0.83, paint(face), 0.02)
    disc(0.5, 0.07, -0.58, 0.83, dots(face, INK), 0.0)
    disc(0.36, 0.16, 0.62, 0.98, paint(face), 0.05)
    disc(0.05, 0.19, 0.62, 1.2, gloss(RED), 0.01)
    for px in (0.34, 0.62, 0.9):
        disc(0.09, 0.1, px, 0.38, paint(face), 0.03)
    tube([place(-0.95, 0, 1.5), place(-0.92, 0, 1.86), place(0, 0, 1.98), place(0.92, 0, 1.86), place(0.95, 0, 1.5)], 0.06 * s, metal())


def dots(color, hole):
    """Holes on a round face; a cylinder's own map would bend them."""
    m = paint(color, 0.5)
    t = m.node_tree
    where = t.nodes.new("ShaderNodeTexCoord")
    grid = t.nodes.new("ShaderNodeTexVoronoi")
    grid.inputs["Scale"].default_value, grid.inputs["Randomness"].default_value = 15, 0
    ramp = t.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.interpolation = "CONSTANT"
    ramp.color_ramp.elements[0].color, ramp.color_ramp.elements[1].color = linear(hole), linear(color)
    ramp.color_ramp.elements[1].position = 0.32
    flat = t.nodes.new("ShaderNodeMapping")
    flat.inputs["Scale"].default_value = (1, 1, 0)
    t.links.new(where.outputs["Generated"], flat.inputs[0])
    t.links.new(flat.outputs[0], grid.inputs["Vector"])
    t.links.new(grid.outputs["Distance"], ramp.inputs[0])
    t.links.new(ramp.outputs[0], t.nodes["Principled BSDF"].inputs["Base Color"])
    return m


# The set


def begin(world="#ffffff", strength=0.5):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.world = bpy.data.worlds.new("world")
    scene.world.use_nodes = True
    back = scene.world.node_tree.nodes["Background"]
    back.inputs[0].default_value, back.inputs[1].default_value = linear(world), strength
    scene.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    prefs.compute_device_type = "METAL"
    prefs.get_devices()
    for d in prefs.devices:
        d.use = d.type == "METAL"
    scene.cycles.device = "GPU"
    scene.cycles.samples = 48 if draft else 256
    scene.cycles.use_denoising = scene.cycles.denoising_use_gpu = True
    scene.cycles.caustics_refractive = scene.cycles.caustics_reflective = False
    scene.cycles.max_bounces = 10
    scene.cycles.transparent_max_bounces = 32
    scene.render.resolution_x, scene.render.resolution_y = (768, 512) if draft else (2160, 1440)
    scene.view_settings.view_transform = "Khronos PBR Neutral"
    scene.render.image_settings.file_format = "JPEG"
    scene.render.image_settings.quality = 88
    return scene


def sweep(floor, wall=None, back=6.0, bend=2.5):
    """Paper that rolls from the floor up the wall without a corner."""
    line = [(-40, 0), (back - bend, 0)] + [
        (back - bend + bend * math.sin(a), bend - bend * math.cos(a)) for a in (math.pi / 2 * k / 24 for k in range(1, 25))
    ] + [(back, 60)]
    mesh = bpy.data.meshes.new("sweep")
    mesh.from_pydata([(x, y, z) for y, z in line for x in (-60, 60)], [], [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(len(line) - 1)])
    for f in mesh.polygons:
        f.use_smooth = True
    return add(mesh, paint(floor, 0.75))


def softbox(at, to, size, power, color="#ffffff"):
    light = bpy.data.lights.new("softbox", "AREA")
    light.energy, light.size, light.color = power, size, linear(color)[:3]
    o = bpy.data.objects.new("softbox", light)
    o.location = at
    o.rotation_euler = (Vector(to) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(o)
    return o


def shoot(at, to, lens=60, fstop=5.6, focus=None):
    camera = bpy.data.cameras.new("camera")
    camera.lens, camera.dof.use_dof, camera.dof.aperture_fstop = lens, True, fstop / 10
    o = bpy.data.objects.new("camera", camera)
    o.location = at
    o.rotation_euler = (Vector(to) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    camera.dof.focus_distance = (Vector(focus or to) - Vector(at)).length
    bpy.context.collection.objects.link(o)
    bpy.context.scene.camera = o
    return o


# Pictures


def headphones(at, color, size=1.0, turn=0, lean=0, band=INK, pads=WHITE):
    """Around a head of radius 1, whose middle is `at`."""
    hub = bpy.data.objects.new("headphones", None)
    bpy.context.collection.objects.link(hub)
    parts = []
    for side in (-1, 1):
        for radius, thick, x, m in ((0.62, 0.3, 1.32, gloss(color)), (0.4, 0.06, 1.5, paint(pads)), (0.13, 0.05, 1.54, gloss(color))):
            o = drum(radius, thick, (0, 0, 0), m, thick * 0.35, (0, 90, 0))
            o.location = (side * x, 0, 0)
            parts.append(o)
        parts.append(ring(0.42, 0.17, (side * 1.1, 0, 0), fabric(pads, 40, 0.2), (0, 90, 0)))
        parts.append(tube([(side * 1.34, 0, 0.5), (side * 1.36, 0, 0.95), (side * 1.26, 0, 1.2)], 0.05, metal()))
    arc = [(1.33 * math.cos(math.pi * k / 12), 0, 0.72 + 0.86 * math.sin(math.pi * k / 12)) for k in range(1, 12)]
    parts.append(tube(arc, 0.13, gloss(color)))
    parts.append(tube([(p[0] * 0.9, 0, p[2] - 0.11) for p in arc[2:-2]], 0.12, fabric(pads, 40, 0.2)))
    for o in parts:
        o.parent = hub
    hub.location, hub.scale = at, (size,) * 3
    hub.rotation_euler = (math.radians(lean), 0, math.radians(turn))
    return hub


def chair(at, color, size=1.0, turn=0):
    hub = bpy.data.objects.new("chair", None)
    bpy.context.collection.objects.link(hub)
    cloth = fabric(color, 60, 0.35)
    parts = [drum(1.25, 0.62, (0, 0, 0.42), cloth, 0.28)]
    back = [(1.2 * math.cos(math.radians(a)), 1.2 * math.sin(math.radians(a)), 1.28 + 0.16 * math.sin(math.radians(a))) for a in range(-28, 209, 12)]
    parts.append(tube(back, 0.44, cloth))
    for end in (back[0], back[-1]):
        parts.append(ball(0.44, (end[0], end[1], end[2] - 0.44), cloth))
    for a in (45, 135, 225, 315):
        parts.append(drum(0.11, 0.5, (0.85 * math.cos(math.radians(a)), 0.85 * math.sin(math.radians(a)), 0), gloss(INK), 0.02))
    for o in parts:
        o.parent = hub
    hub.location, hub.scale = at, (size,) * 3
    hub.rotation_euler = (0, 0, math.radians(turn))
    return hub


def palm(at, to, size=1.0):
    """Leaves between the light and the set, only for their shadow."""
    hub = bpy.data.objects.new("palm", None)
    bpy.context.collection.objects.link(hub)
    for k in range(-5, 6):
        a = math.radians(k * 17)
        leaf = [(0, 0), (0.16, 0.9), (0.2, 1.7), (0.1, 2.7), (0, 3.3), (-0.1, 2.7), (-0.2, 1.7), (-0.16, 0.9)]
        o = panel([(x * math.cos(a) + y * math.sin(a), -x * math.sin(a) + y * math.cos(a)) for x, y in leaf], 0.01, (0, 0, 0), paint(FOREST), (0, 0, 0), 0)
        o.parent = hub
    hub.location, hub.scale = at, (size,) * 3
    hub.rotation_euler = (Vector(to) - Vector(at)).to_track_quat("Z", "Y").to_euler()
    hub.rotation_euler.rotate_axis("Z", math.radians(-60))


def sun(at, to, power, color="#fff0dc", soft=0.6):
    light = bpy.data.lights.new("sun", "SUN")
    light.energy, light.angle, light.color = power, math.radians(soft), linear(color)[:3]
    o = bpy.data.objects.new("sun", light)
    o.rotation_euler = (Vector(to) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(o)


def set_group():
    begin(SKY, 0.5)
    sweep(COBALT, back=5)
    arch(3.6, 4.7, 0.9, 0.75, (-2.6, 2.6, 0), paint(CORAL, 0.6))
    drum(1.4, 6, (3.7, 3.4, 0), paint(COBALT, 0.6))
    steps(4, (1.8, 0.62, 0.5), (1.5, 1.3, 0), paint(AMBER, 0.6))
    drum(1.35, 0.7, (-2.6, 0.5, 0), paint(PINK, 0.6))
    lamp((-2.6, 0.5, 0.7), SUN, 1.0, 60)
    speaker((0.3, -0.9, 0), VIOLET, 1.0, 20)
    radio((3.3, 1.3, 2.0), MINT, 0.66, -12)
    ball(0.42, (-1.1, -1.7, 0), gloss(CORAL))
    ball(0.26, (1.75, -1.4, 0), gloss(PINK))
    softbox((-3, -9, 11), (0, 1, 1), 1.8, 3000, "#fff1dd")
    softbox((9, -6, 5), (0, 1, 1), 7, 700, "#dfe9ff")
    return shoot((0.3, -15.6, 4.0), (0.45, 0.6, 2.15), 59, 5.6, (0, -0.4, 1.5))


def lamp_amber():
    begin(SUN, 0.42)
    sweep(AMBER, back=4)
    drum(1.7, 0.5, (0.9, 0, 0), paint(SUN, 0.6))
    lamp((0.9, 0, 0.5), RED, 1.25, 120)
    drum(0.5, 3.0, (-2.6, 1.6, 0), paint(SUN, 0.6))
    ball(0.5, (-2.6, 1.6, 3.0), gloss(CORAL))
    ball(0.34, (-0.95, -1.2, 0), gloss(WHITE))
    softbox((-6, -7, 8), (0, 0, 1), 1.4, 1250, "#fff4e4")
    shoot((0, -13, 2.7), (0, 0, 1.95), 62, 4)


def speaker_coral():
    begin(PINK, 0.5)
    sweep(PINK, back=4)
    drum(0.95, 0.9, (-2.7, 1.5, 0), paint(PINK, 0.6))
    drum(1.3, 0.35, (0.9, -0.4, 0), paint(WHITE, 0.6))
    speaker((0.9, -0.4, 0.35), CORAL, 1.45, 12, strap=RED)
    ball(0.5, (-2.7, 1.5, 0.9), gloss(SUN))
    ball(0.3, (-1.35, -1.0, 0), gloss(WHITE))
    arch(2.2, 3.4, 0.6, 0.5, (3.6, 1.8, 0), paint(CORAL, 0.6), -14)
    softbox((-7, -7, 8), (0, 0, 1), 1.4, 1500, "#fff6ee")
    shoot((0, -13, 3.0), (0.25, 0, 1.75), 62, 4)


def headphones_violet():
    begin(LILAC, 0.55)
    sweep(LILAC, back=4)
    drum(1.35, 1.0, (0.2, 0, 0), paint(VIOLET, 0.6))
    drum(0.5, 0.3, (0.2, 0, 1.0), paint(WHITE, 0.6))
    ball(1.12, (0.2, 0, 1.2), paint(WHITE, 0.5))
    headphones((0.2, 0, 2.32), VIOLET, 1.05, 28, -6)
    box((1.5, 1.5, 0.6), (3.2, 1.4, 0), paint(SUN, 0.6), 0.04, (0, 0, 20))
    ball(0.5, (3.2, 1.4, 0.6), gloss(CORAL))
    ring(0.62, 0.2, (-2.9, 0.2, 0.82), gloss(SUN), (90, 0, 24))
    softbox((-6, -8, 8), (0, 0, 1.5), 1.5, 1600, "#fff8f0")
    shoot((0, -13, 3.3), (0.15, 0, 2.1), 62, 4, (0.2, -1, 2.3))


def radio_mint():
    begin(MINT, 0.5)
    sweep(MINT, back=4)
    box((4.6, 2.2, 0.5), (0.2, 0, 0), paint(GREEN, 0.6), 0.05)
    box((3.5, 1.7, 0.5), (0.65, 0.05, 0.5), paint(MINT, 0.6), 0.05)
    radio((0.45, 0, 1.0), GREEN, 1.28, 10)
    ball(0.34, (-1.6, -0.5, 0.5), gloss(CORAL))
    drum(0.55, 3.4, (3.7, 1.7, 0), paint(FOREST, 0.6))
    ball(0.3, (2.95, -0.9, 0), gloss(SUN))
    softbox((-6, -7, 8), (0, 0, 1), 1.4, 1500, "#fffaf0")
    shoot((0, -13, 3.4), (0.35, 0, 1.75), 62, 4, (0, -0.8, 1.8))


def chair_window():
    begin(SKY, 0.95)
    box((60, 0.4, 30), (0, 3.4, 0), paint(SKY, 0.8), 0)
    box((60, 40, 0.4), (0, -5, -0.4), paint(COBALT, 0.5), 0)
    box((60, 0.12, 0.35), (0, 3.14, 0), paint(WHITE, 0.6), 0.02)
    chair((0.7, 0.4, 0), SUN, 1.25, 24)
    drum(0.7, 0.08, (-2.9, 0.9, 1.35), gloss(WHITE), 0.03)
    drum(0.07, 1.35, (-2.9, 0.9, 0), gloss(WHITE), 0.01)
    drum(0.5, 0.06, (-2.9, 0.9, 0), gloss(WHITE), 0.02)
    turned([(0, 0), (0.24, 0.02), (0.3, 0.3), (0.13, 0.62), (0.16, 0.8)], (-2.9, 0.9, 1.43), gloss(CORAL), 0.03)
    # The frame of a window behind the camera.
    dark = paint(INK)
    for x in (-9.2, -7.15, -5.1):
        box((0.25, 0.1, 9), (x, -9, 2.4), dark, 0)
    for z in (3.0, 5.6, 8.2):
        box((5, 0.1, 0.25), (-7.1, -9, z), dark, 0)
    box((14, 0.1, 30), (-16.3, -9, -5), dark, 0)
    box((40, 0.1, 30), (15, -9, -5), dark, 0)
    box((60, 0.1, 20), (0, -9, 8.3), dark, 0)
    box((60, 0.1, 8), (0, -9, -5), dark, 0)
    sun((-7.1, -9, 5.6), (0.7, 1.2, 1.5), 8)
    softbox((6, -6, 7), (0, 1, 1), 6, 420, "#dfe9ff")
    shoot((0, -8.8, 2.5), (-0.4, 0, 1.9), 42, 8)


def vases_sand():
    begin("#ffe9d2", 0.55)
    sweep("#f3cfa4", back=2.6, bend=0.3)
    turned([(0, 0), (0.6, 0), (0.95, 0.5), (0.9, 1.2), (0.4, 1.85), (0.26, 2.3), (0.36, 2.6)], (-1.5, 0.2, 0), paint(WHITE, 0.7), 0.06)
    turned([(0, 0), (0.5, 0), (0.62, 0.3), (0.42, 0.75), (0.68, 1.3), (0.44, 1.85), (0.62, 2.4), (0.34, 2.95), (0.34, 3.4)], (0.45, 0.6, 0), paint(CORAL, 0.6), 0.06)
    turned([(0, 0), (0.7, 0.02), (1.02, 0.55), (0.86, 1.05), (0.5, 1.2)], (2.3, 0, 0), gloss(COBALT), 0.06)
    ball(0.26, (1.15, -1.1, 0), paint(SUN, 0.5))
    palm((-5.5, -6.5, 6.5), (0, 1, 1.6), 1.5)
    sun((-7.5, -9, 8), (0, 1, 1.6), 6.5, "#ffe8c8", 1.2)
    shoot((0.2, -13, 2.6), (0.2, 0, 1.75), 66, 5.6)


def glass_discs(turn=0.0):
    begin("#ffffff", 0.62)
    box((200, 200, 0.4), (0, 0, -0.4), paint("#f7f4ef", 0.8), 0)
    colors = ("#ff8a78", "#ffd766", "#7fe3c0", "#86b0ff", "#c09cff", "#ffa3cc")
    for k, color in enumerate(colors):
        o = drum(1.35 - (k % 3) * 0.16, 0.09, (0, 0, 0), tinted(color), 0.02, (90, 0, 0))
        r = 1.35 - (k % 3) * 0.16
        o.location = (-2.7 + k * 1.15, (k % 2) * 0.9 - 0.45, r)
        o.rotation_euler = (math.radians(90), 0, math.radians(38 + (k % 3) * 14) + turn * (1 if k % 2 else -1))
    sun((-3, 7, 6.5), (0, 0, 0), 4.2, "#fff6ea", 0.5)
    softbox((0, -8, 9), (0, 0, 1), 6, 200)
    return shoot((0.15, -13.6, 6.0), (0.15, -0.9, 0.55), 56, 8)


def arches_sky():
    begin(SKY, 0.95)
    box((80, 60, 0.4), (0, 10, -0.4), paint(PINK, 0.8), 0)
    box((80, 0.2, 60), (0, 24, -5), glow("#6aa5ff", 0.35), 0)
    for k, (w, h, color) in enumerate(((7.6, 9.2, CORAL), (5.6, 7.0, PINK), (3.8, 5.0, SUN))):
        arch(w, h, 1.3, 0.95, (0.6, 2.0 + k * 3.4, 0), paint(color, 0.7))
    steps(5, (2.4, 0.7, 0.42), (-6.9, 1.4, 0), paint(WHITE, 0.7))
    ball(1.15, (0.6, 14.5, 1.6), glow("#fff0c0", 1.6))
    ball(0.6, (3.1, -0.8, 0), gloss(COBALT))
    drum(0.8, 2.6, (5.9, 1.4, 0), paint(COBALT, 0.6))
    drum(0.8, 1.4, (7.4, 0.4, 0), paint(CORAL, 0.6))
    sun((-9, -10, 11), (0, 3, 0), 5, "#fff0dc", 0.8)
    shoot((0.4, -18, 3.4), (0.35, 2, 4.3), 41, 11)


def lamp_night():
    begin(NAVY, 0.35)
    sweep("#2430b0", back=4)
    box((3.4, 2.4, 0.8), (-1.2, 0, 0), paint(VIOLET, 0.6), 0.05)
    lamp((-1.2, 0, 0.8), CORAL, 1.2, 620, warm="#ffa95c")
    ball(1.0, (3.0, 2.0, 2.7), glow("#ffd9a0", 1.1))
    steps(4, (2.0, 0.6, 0.45), (1.7, 1.0, 0), paint(COBALT, 0.6))
    ball(0.34, (1.0, -1.1, 0), gloss(CORAL))
    softbox((8, -6, 7), (1, 0, 1), 3, 800, "#8ea6ff")
    softbox((-8, 2, 6), (-1, 0, 2), 2, 420, "#ff7a9c")
    shoot((0, -13, 1.7), (0.35, 0, 2.25), 60, 4)


def flat_lay():
    begin("#ffffff", 0.6)
    box((60, 60, 0.4), (0, 0, -0.4), paint(SUN, 0.7), 0)
    headphones((-2.6, 0.75, 0.62), COBALT, 0.92, 0, -90)
    speaker((0.55, 1.35, 0), CORAL, 0.95, 0)
    box((1.7, 2.3, 0.16), (2.9, 1.0, 0), paint(COBALT, 0.6), 0.05)
    box((1.5, 2.1, 0.06), (2.96, 1.0, 0.16), paint(WHITE, 0.8), 0.02)
    for k, color in enumerate((CORAL, VIOLET, GREEN)):
        o = drum(0.085, 2.4, (0, 0, 0), gloss(color), 0.01, (0, 90, 0))
        o.location = (0.2, -0.55 - k * 0.36, 0.09)
        turned([(0.085, 0), (0.02, 0.3), (0, 0.32)], (1.4, -0.55 - k * 0.36, 0.09), paint(SAND), 0, (0, 90, 0))
    for k, color in enumerate((PINK, VIOLET, MINT, CORAL)):
        box((0.62, 0.62, 0.1), (2.36 + (k % 2) * 0.82, -0.85 - (k // 2) * 0.82, 0), paint(color, 0.5), 0.06)
    ring(0.42, 0.13, (-0.65, 0.35, 0.13), gloss(WHITE))
    turned([(0.0, 0), (0.42, 0), (0.5, 0.5), (0.52, 0.62)], (-3.3, -1.4, 0), gloss(WHITE), 0.05)
    drum(0.44, 0.02, (-3.3, -1.4, 0.45), paint("#3a1d10", 0.1), 0)
    ball(0.26, (-1.75, -1.5, 0), gloss(CORAL))
    sun((-7, 6, 9), (0, 0, 0), 3.6, "#fff4e2", 1.4)
    shoot((-0.1, -0.02, 15.2), (-0.1, 0, 0), 60, 11)


def swatches():
    begin("#ffffff", 0.7)
    box((60, 60, 0.4), (0, 0, -0.4), paint(WHITE, 0.7), 0)
    colors = (COBALT, SKY, VIOLET, LILAC, CORAL, PINK, RED, AMBER, SUN, SAND, MINT, GREEN, FOREST, NAVY)
    for row in range(-4, 5):
        for column in range(-6, 7):
            pick = (column * 5 + row * 3) % len(colors)
            height = 0.12 + 0.2 * ((column * 7 + row * 11) % 4)
            box((0.92, 0.92, height), (column, row, 0), paint(colors[pick], 0.4), 0.09)
            if (column * 3 + row * 5) % 13 == 0:
                ball(0.3, (column, row, height), gloss(WHITE))
    sun((-7, 5, 8), (0, 0, 0), 4.4, "#fff4e2", 1.0)
    shoot((3.2, -7.5, 9.4), (0.1, -0.1, 0), 62, 5.6)


def set_walk():
    """From close on the radio, back until the whole set is in view."""
    camera = set_group()
    near, far = (Vector((6.2, -7.6, 3.4)), Vector((2.9, 0.9, 1.95))), (Vector((-2.4, -15.2, 4.3)), Vector((0.25, 0.6, 2.1)))

    def pose(t):
        t = t * t * (3 - 2 * t)
        # Around the set rather than through it.
        camera.location = near[0].lerp(far[0], t) + Vector((0.6, -2.2, 0)) * math.sin(math.pi * t)
        look = near[1].lerp(far[1], t) - camera.location
        camera.rotation_euler = look.to_track_quat("-Z", "Y").to_euler()
        camera.data.dof.focus_distance = look.length - 0.8

    return pose


def glass_turn():
    glass_discs()
    discs = [(o, o.rotation_euler.z) for o in bpy.data.objects if o.name.startswith("Cylinder")]

    def pose(t):
        # Half a turn looks like none, so the film loops. It starts a third of the way in, unlike the still.
        for k, (disc, start) in enumerate(discs):
            disc.rotation_euler.z = start + math.pi * (t + 1 / 3) * (1 if k % 2 else -1)

    return pose


def film(name, build, seconds):
    pose, scene = build(), bpy.context.scene
    scene.render.use_persistent_data = True
    scene.cycles.samples = 16 if draft else 32
    scene.render.resolution_x, scene.render.resolution_y = (480, 320) if draft else (1280, 854)
    scene.render.image_settings.quality = 96
    count = seconds * (6 if draft else 30)
    with tempfile.TemporaryDirectory() as frames:
        for k in range(count):
            pose(k / count)
            scene.render.filepath = os.path.join(frames, f"{k:04d}.jpg")
            bpy.ops.render.render(write_still=True)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-framerate", str(count // seconds), "-i", os.path.join(frames, "%04d.jpg"),
            "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", "-preset", "slow", "-movflags", "+faststart",
            os.path.join(out, name + ".mp4")], check=True)


# The things in the pictures, for the website


def pencils():
    turned([(0, 0), (0.6, 0), (0.62, 0.1), (0.62, 1.3)], (0, 0, 0), gloss(WHITE), 0.06)
    for k, (color, x, y, lean, side) in enumerate(((CORAL, -0.3, 0.1, -13, 6), (SUN, 0.0, 0.25, 2, 9), (VIOLET, 0.3, 0.05, 12, 5), (GREEN, 0.05, -0.2, -3, -7))):
        hub = bpy.data.objects.new("pencil", None)
        bpy.context.collection.objects.link(hub)
        long = 1.75 + 0.14 * (k % 3)
        for o in (drum(0.13, long, (0, 0, 0), gloss(color), 0.01), turned([(0.13, 0), (0.05, 0.3), (0, 0.4)], (0, 0, long), paint(SAND)),
            turned([(0.052, 0), (0.02, 0.09), (0, 0.12)], (0, 0, long + 0.29), paint(color))):
            o.parent = hub
        hub.location, hub.rotation_euler = (x, y, 0.12), (math.radians(side), math.radians(lean), 0)


def cine_camera():
    box((2.3, 0.9, 1.35), (0, 0, 0), gloss(VIOLET), 0.16)
    for x, r in ((-0.62, 0.62), (0.6, 0.52)):
        for radius, thick, m, y in ((r, 0.34, gloss(VIOLET), 0), (r * 0.72, 0.4, paint(LILAC), 0), (r * 0.2, 0.46, gloss(SUN), 0)):
            o = drum(radius, thick, (0, 0, 0), m, 0.05, (90, 0, 0))
            o.location = (x, y, 1.3 + r * 0.93)
    for radius, long, x, m in ((0.34, 0.5, 1.3, gloss(INK)), (0.46, 0.34, 1.62, gloss(SUN)), (0.34, 0.36, 1.64, paint("#1b2350", 0.08))):
        o = drum(radius, long, (0, 0, 0), m, 0.05, (0, 90, 0))
        o.location = (x, 0, 0.68)
    for x, color in ((-0.75, CORAL), (-0.4, SUN)):
        o = drum(0.11, 0.1, (0, 0, 0), gloss(color), 0.03, (90, 0, 0))
        o.location = (x, -0.47, 0.98)
    box((0.95, 0.06, 0.3), (-0.52, -0.45, 0.3), paint(LILAC), 0.03)


def color_discs(colors, gap, turn):
    for k, color in enumerate(colors):
        r = 1.1 - 0.13 * (k % 3)
        o = drum(r, 0.2, (0, 0, 0), gloss(color), 0.08, (90, 0, turn))
        o.location = ((k - (len(colors) - 1) / 2) * gap, 0, r)


def swatch_blocks():
    for k, (color, high) in enumerate(((CORAL, 0.9), (SUN, 0.5), (MINT, 1.3), (LILAC, 0.6), (GREEN, 1.0), (PINK, 0.5), (AMBER, 0.45), (VIOLET, 0.8), (WHITE, 0.4))):
        box((0.92, 0.92, high), (k % 3 - 1, 1 - k // 3, 0), paint(color, 0.4), 0.1)
    ball(0.32, (1, -1, 0.4), gloss(CORAL))


def nested_arches():
    for w, h, color, y in ((3.0, 3.5, CORAL, 0), (2.06, 2.55, PINK, -0.12), (1.16, 1.66, SUN, -0.24)):
        arch(w, h, 0.9, 0.42, (0, y, 0), paint(color, 0.45))


def stair_ball():
    steps(4, (1.7, 0.62, 0.5), (-1.2, 0, 0), paint(AMBER, 0.45))
    ball(0.46, (-0.28, -0.1, 0.98), gloss(CORAL))


def night_lamp():
    box((1.9, 1.5, 0.7), (0, 0, 0), gloss(VIOLET), 0.12)
    lamp((0, 0, 0.7), SUN, 0.9, 90)


def head_phones():
    drum(0.55, 0.3, (0, 0, 0), gloss(SUN), 0.06)
    ball(1.12, (0, 0, 0.2), paint(WHITE, 0.45))
    headphones((0, 0, 1.32), VIOLET, 1.05, 24, -6)


def two_vases():
    turned([(0, 0), (0.6, 0), (0.95, 0.5), (0.9, 1.2), (0.4, 1.85), (0.26, 2.3), (0.36, 2.6)], (-0.55, 0.3, 0), paint(WHITE, 0.55), 0.06)
    turned([(0, 0), (0.42, 0), (0.55, 0.26), (0.36, 0.62), (0.58, 1.08), (0.36, 1.5), (0.52, 1.9), (0.42, 2.1)], (0.62, -0.35, 0), gloss(CORAL), 0.05)


def padlock():
    box((2.3, 0.95, 1.9), (0, 0, 0), gloss(VIOLET), 0.36, segments=12)
    tube([(-0.72, 0, 1.6), (-0.72, 0, 2.3), (-0.5, 0, 2.86), (0, 0, 3.08), (0.5, 0, 2.86), (0.72, 0, 2.3), (0.72, 0, 1.6)], 0.2, metal("#e6e6ee", 0.16))
    front = drum(0.46, 0.1, (0, 0, 0), gloss(SUN), 0.04, (90, 0, 0))
    front.location = (0, -0.49, 0.98)
    hole = drum(0.13, 0.12, (0, 0, 0), paint(PLUM), 0.0, (90, 0, 0))
    hole.location = (0, -0.5, 1.07)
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
        words = bpy.data.curves.new("legend", "FONT")
        words.body, words.size, words.extrude, words.align_x, words.align_y = legend, 0.56 if len(legend) == 1 else 0.38, 0.006, "CENTER", "CENTER"
        words.font = bpy.data.fonts.load(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../site/src/assets/fonts/funnel-display-800.ttf"))
        parts.append(add(words, paint(ink, 0.5), (0, 0, 0.625)))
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
                o = drum(r, w, (0, 0, 0), m, 0.05, (90, 0, 0))
                o.location = (x, y, 0.38)
    for y in (-0.42, 0.42):
        o = drum(0.11, 0.06, (0, 0, 0), glow(SUN, 1.5), 0.02, (0, 90, 0))
        o.location = (1.67, y, 0.62)


def clock():
    """An alarm clock with two bells."""
    face = (90, 0, 0)

    def disc(r, w, x, y, z, m, bevel=0.03):
        o = drum(r, w, (0, 0, 0), m, bevel, face)
        o.location = (x, y, z)

    disc(1.0, 0.62, 0, 0, 1.22, gloss(MINT), 0.14)
    disc(0.82, 0.05, 0, -0.32, 1.22, paint(WHITE, 0.4))
    for k in range(12):
        a = math.radians(30 * k)
        disc(0.05 if k % 3 else 0.075, 0.03, 0.66 * math.sin(a), -0.35, 1.22 + 0.66 * math.cos(a), paint(VIOLET, 0.4), 0.005)
    for long, a, thick in ((0.36, -58, 0.055), (0.54, 34, 0.042)):
        a = math.radians(a)
        tube([(0, -0.38, 1.22), (long * math.sin(a), -0.38, 1.22 + long * math.cos(a))], thick, paint(INK, 0.4))
    disc(0.09, 0.08, 0, -0.38, 1.22, gloss(CORAL), 0.02)
    for side in (-1, 1):
        turned([(0.44, 0), (0.42, 0.14), (0.28, 0.33), (0, 0.4)], (side * 0.56, 0, 2.14), gloss(SUN), 0.04, (0, side * 32, 0))
        tube([(side * 0.5, 0, 0.4), (side * 0.78, 0, 0)], 0.11, gloss(SUN))
    tube([(-0.3, 0, 2.5), (-0.24, 0, 2.86), (0.24, 0, 2.86), (0.3, 0, 2.5)], 0.06, metal())


# What each picture is about, and from which side it is seen.
objects = {
    "aw26-arches": (nested_arches, 16), "aw26-chair": (lambda: chair((0, 0, 0), SUN, 1, 16), 0), "aw26-flat-lay": (pencils, 0),
    "aw26-glass-turn": (lambda: color_discs((MINT, VIOLET, SUN), 1.0, -44), 0), "aw26-glass": (lambda: color_discs((CORAL, SUN, MINT, LILAC, PINK), 0.72, -56), 0),
    "aw26-headphones": (head_phones, 0), "aw26-hero": (stair_ball, 20), "aw26-lamp-night": (night_lamp, 18),
    "aw26-lamp": (lambda: lamp((0, 0, 0), RED, 1, 60), 0), "aw26-radio": (lambda: radio((0, 0, 0), GREEN, 1, 14), 0), "aw26-set-walk": (cine_camera, -20),
    "aw26-speaker": (lambda: speaker((0, 0, 0), MINT, 1, 14, strap=CORAL), 0), "aw26-swatches": (swatch_blocks, 32), "aw26-vases": (two_vases, 0),
    # And two that are in no picture.
    "lock": (padlock, 26, 1100, 0.14),
    # What Pro does.
    "coins": (coins, 14), "chain": (chain, 0), "van": (van, 24), "clock": (clock, 20),
}


def cut(name, build, side, pixels=720, height=0.1):
    """One thing on nothing: `side` degrees round it, seen from a little above."""
    scene = begin("#e6edff", 0.55)
    build()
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
    camera = shoot(round_it(0, -4.6, 4.6 * height), middle, 160, 64)
    camera.data.sensor_width = 36
    scene.render.film_transparent = True
    scene.render.resolution_x = scene.render.resolution_y = pixels // 2 if draft else pixels
    scene.render.image_settings.file_format, scene.render.image_settings.color_mode = "PNG", "RGBA"
    scene.render.filepath = os.path.join(out, name + ".png")
    bpy.ops.render.render(write_still=True)


stills = {
    "aw26-arches": arches_sky, "aw26-chair": chair_window, "aw26-flat-lay": flat_lay, "aw26-glass": glass_discs,
    "aw26-headphones": headphones_violet, "aw26-hero": set_group, "aw26-lamp": lamp_amber, "aw26-lamp-night": lamp_night,
    "aw26-radio": radio_mint, "aw26-speaker": speaker_coral, "aw26-swatches": swatches, "aw26-vases": vases_sand,
}
films = {"aw26-glass-turn": (glass_turn, 4), "aw26-set-walk": (set_walk, 5)}

if __name__ == "__main__":
    out = os.path.abspath(out)
    if cut_out:
        for name in wanted or objects:
            cut(name, *objects[name])
        sys.exit()
    for name in wanted or [*stills, *films]:
        if name in films:
            film(name, *films[name])
            continue
        stills[name]()
        bpy.context.scene.render.filepath = os.path.join(out, name + ".jpg")
        bpy.ops.render.render(write_still=True)
