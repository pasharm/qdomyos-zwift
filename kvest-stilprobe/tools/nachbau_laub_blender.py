"""Renders the neutral leaf pictures of Baum A in Blender (5.2, no window): many tiny leaves, no light painted in.

  blender -b --factory-startup --python-exit-code 1 --python tools/nachbau_laub_blender.py -- \
      <scan>_Color.png <blaetter.json> <renders>

Each leaf is a flat face of its scanned outline (blaetter.json from tools/nachbau_bueschel.py umriss, ambientCG LeafSet024,
CC0), textured with the scan and tinted in one of a few greens. A patch fills a square of 2 m like a leaf card in the
game: a ragged patch that fills most of the card (no round ball), of about 800 small leaves (10 to 16 cm) in two layers:
dark leaves behind that show as dark gaps, leaves in a few greens in front, thinning out in some open places and in a
finely frayed fringe. The picture holds only the colour of the leaves: no occlusion, no light from any side (the shader
of Baum A does the light). Four patches;
for each an orthographic camera renders
  laub_<n>.png    the colour (emission only)
  normal_<n>.png  the normals seen from the camera (Cycles: z points into the picture)
Fixed seeds: every run renders the same pictures.
"""
import json
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector

CARD = 2.0
RES = 1024
LIMIT = 0.97
# a few greens (linear), from yellowish to bluish; each leaf takes one and a brightness of its own
GREENS = [(0.48, 0.67, 0.16), (0.58, 0.72, 0.14), (0.42, 0.61, 0.19), (0.53, 0.64, 0.22), (0.64, 0.74, 0.19)]


def args():
    a = sys.argv[sys.argv.index("--") + 1:]
    return a[0], a[1], os.path.abspath(a[2])


def setup_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    for kind in ("OPTIX", "CUDA"):
        try:
            prefs.compute_device_type = kind
            prefs.get_devices()
            if any(d.type == kind for d in prefs.devices):
                for d in prefs.devices:
                    d.use = d.type == kind
                sc.cycles.device = "GPU"
                break
        except TypeError:
            continue
    sc.cycles.samples = 32
    sc.cycles.use_denoising = False
    sc.cycles.seed = 0
    sc.render.film_transparent = True
    sc.render.resolution_x = RES
    sc.render.resolution_y = RES
    sc.render.resolution_percentage = 100
    sc.render.dither_intensity = 0.0
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    cam_data = bpy.data.cameras.new("kamera")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = CARD
    cam = bpy.data.objects.new("kamera", cam_data)
    cam.location = (0.0, -6.0, 0.0)
    cam.rotation_euler = (math.pi / 2, 0.0, 0.0)
    sc.collection.objects.link(cam)
    sc.camera = cam
    return sc


def sock(sockets, name, kind="RGBA"):
    return next(x for x in sockets if x.name == name and x.type == kind)


def leaf_material(scan_path):
    """The scan, multiplied by the green of each leaf (colour attribute), as emission: colour without any light."""
    m = bpy.data.materials.new("blatt")
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(scan_path)
    tex.interpolation = "Cubic"
    # the scan's own green is taken out (grey), the leaf's colour attribute brings the green
    grey = nt.nodes.new("ShaderNodeRGBToBW")
    attr = nt.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "gruen"
    mul = nt.nodes.new("ShaderNodeMix")
    mul.data_type = "RGBA"
    mul.blend_type = "MULTIPLY"
    sock(mul.inputs, "Factor", "VALUE").default_value = 1.0
    nt.links.new(tex.outputs["Color"], grey.inputs["Color"])
    nt.links.new(grey.outputs["Val"], sock(mul.inputs, "A"))
    nt.links.new(attr.outputs["Color"], sock(mul.inputs, "B"))
    nt.links.new(sock(mul.outputs, "Result"), em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    return m


def normal_material():
    m = bpy.data.materials.new("normale")
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    vt = nt.nodes.new("ShaderNodeVectorTransform")
    vt.vector_type = "NORMAL"
    vt.convert_from = "WORLD"
    vt.convert_to = "CAMERA"
    scale = nt.nodes.new("ShaderNodeVectorMath")
    scale.operation = "MULTIPLY_ADD"
    scale.inputs[1].default_value = (0.5, 0.5, 0.5)
    scale.inputs[2].default_value = (0.5, 0.5, 0.5)
    nt.links.new(geo.outputs["Normal"], vt.inputs["Vector"])
    nt.links.new(vt.outputs["Vector"], scale.inputs[0])
    nt.links.new(scale.outputs["Vector"], em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    return m


def outline(rng):
    """A ragged outline that fills most of the card, not a round ball: its radius over the angle is a sum of waves with
    random phases (3 to 13 bumps round the patch), between 0.55 and 0.95 of the half card."""
    waves = [(f, rng.uniform(0, 2 * math.pi), amp) for f, amp in ((2, 0.1), (3, 0.12), (5, 0.08), (8, 0.05), (13, 0.035))]

    def radius(a):
        return 0.8 + sum(amp * math.sin(f * a + ph) for f, ph, amp in waves)
    return radius


def holes(rng):
    """Where the leaves thin out inside the patch: a few soft waves across it (0 dense .. 1 open)."""
    waves = [(rng.uniform(4, 7), rng.uniform(4, 7), rng.uniform(0, 2 * math.pi)) for _ in range(3)]

    def open_at(x, z):
        v = sum(math.sin(fx * x + ph) * math.sin(fz * z + ph * 0.7) for fx, fz, ph in waves) / 3.0
        return max(0.0, v)
    return open_at


def leaf(bm, uv_layer, col_layer, leaves, rng, x, y, z, length, colour):
    lf = leaves[rng.randrange(len(leaves))]
    bx, by, bw, bh = lf["box"]
    cx, cy = bx + bw * 0.5, by + bh * 0.5
    pos = Vector((x, y, z))
    # each leaf faces the camera, tilted up to 50 degrees, pointing every way
    n = Vector((rng.uniform(-0.8, 0.8), -1.0, rng.uniform(-0.6, 0.9))).normalized()
    a = rng.uniform(0, 2 * math.pi)
    tip = Vector((math.cos(a), 0.0, math.sin(a)))
    t = (tip - n * tip.dot(n)).normalized()
    s = n.cross(t)
    verts = []
    uvs = []
    for u, v in lf["outline"]:
        lx = (u - cx) / bh * length
        ly = (v - cy) / bh * length
        verts.append(bm.verts.new(pos + s * lx + t * ly))
        uvs.append((u, v))
    try:
        face = bm.faces.new(verts)
    except ValueError:
        return False
    for loop, uv in zip(face.loops, uvs):
        loop[uv_layer].uv = uv
        loop[col_layer] = colour
    return True


def build(leaves, rng, sparse):
    """Two layers of leaves: behind, dark leaves that show as dark gaps between those in front (no light: they only stand
    for the inside of the foliage); in front, leaves in the greens, thinning out in a few open places and in a frayed
    fringe at the ragged outline."""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    col_layer = bm.loops.layers.float_color.new("gruen")
    radius = outline(rng)
    open_at = holes(rng)
    placed = 0
    for layer, want in (("hinten", 170 if sparse else 380), ("vorn", 240 if sparse else 430)):
        count = 0
        tries = 0
        while count < want and tries < want * 40:
            tries += 1
            x, z = rng.uniform(-LIMIT, LIMIT), rng.uniform(-LIMIT, LIMIT)
            r = math.hypot(x, z) / max(radius(math.atan2(z, x)), 0.1)
            # 1 well inside, 0 at the outline, below 0 outside
            depth = 1.0 - r
            if layer == "hinten":
                keep = 1.0 if depth > 0.12 else 0.0
            else:
                # at the rim the leaves thin out to single ones that can be told apart
                keep = 1.0 if depth > 0.15 else (0.2 + depth * 5.3 if depth > 0.0 else 0.2 * (1.0 + depth / 0.15))
                keep *= 1.0 - 0.75 * open_at(x, z)
            if sparse:
                keep *= 0.55
            if rng.random() > keep:
                continue
            length = rng.uniform(0.105, 0.155)
            if abs(x) + length * 0.6 > LIMIT or abs(z) + length * 0.6 > LIMIT:
                continue
            g = GREENS[rng.randrange(len(GREENS))]
            # more contrast from leaf to leaf than before, so the patch does not read as felt
            k = rng.uniform(0.62, 1.3) * (rng.uniform(0.28, 0.4) if layer == "hinten" else 1.0)
            y = rng.uniform(0.18, 0.3) if layer == "hinten" else rng.uniform(-0.1, 0.1)
            if leaf(bm, uv_layer, col_layer, leaves, rng, x, y, z, length, (g[0] * k, g[1] * k, g[2] * k, 1.0)):
                count += 1
        placed += count
    mesh = bpy.data.meshes.new("laub")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("laub", mesh)
    bpy.context.scene.collection.objects.link(obj)
    print("Blätter:", placed)
    return obj


def render(sc, path, raw):
    sc.view_settings.view_transform = "Raw" if raw else "Standard"
    sc.view_settings.look = "None"
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def main():
    scan, json_path, out_dir = args()
    os.makedirs(out_dir, exist_ok=True)
    with open(json_path) as f:
        leaves = json.load(f)["leaves"]
    sc = setup_scene()
    mat = leaf_material(os.path.abspath(scan))
    nmat = normal_material()
    for n in range(4):
        rng = random.Random(70 + n)
        obj = build(leaves, rng, n == 2)
        obj.data.materials.append(mat)
        render(sc, os.path.join(out_dir, "laub_%d.png" % n), False)
        obj.data.materials[0] = nmat
        render(sc, os.path.join(out_dir, "normal_%d.png" % n), True)
        bpy.data.objects.remove(obj, do_unlink=True)


main()
