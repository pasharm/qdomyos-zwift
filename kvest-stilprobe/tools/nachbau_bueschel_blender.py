"""Renders the leaf clusters of Baum A in Blender (5.2, no window), see tools/nachbau_bueschel.py.

  blender -b --factory-startup --python-exit-code 1 --python tools/nachbau_bueschel_blender.py -- \
      <scan>_Color.png <blaetter.json> <renders>

Each leaf is a flat face of its scanned outline (blaetter.json), textured with the scan; twigs are thin curves. A cluster
fills a square of 2.2 m like a leaf card in the game. Four clusters: 0 and 1 dense (eleven or twelve clumps of leaves on
twigs), 2 a loose spray of three or four twigs for the rim of the crown, 3 dense and seen more from below.
For each, an orthographic camera renders two pictures with Cycles:
  farbe_<n>.png   the colour of the leaves times their ambient occlusion (darker deep inside the cluster)
  normal_<n>.png  the normals seen from the camera (x right, y up, z towards the camera; 0.5 + 0.5 n)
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

CARD = 2.2          # the size of a leaf card in the game (kit.gd, hero), in metres
RES = 1024          # pixels per cluster; tools/nachbau_bueschel.py paints and halves them
LIMIT = 0.98        # leaves stay inside this half width, so the cards do not show straight edges
TWIG = (0.07, 0.05, 0.035)


def args():
    a = sys.argv[sys.argv.index("--") + 1:]
    return a[0], a[1], a[2]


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
                print("Cycles auf", kind)
                break
        except TypeError:
            continue
    sc.cycles.samples = 96
    sc.cycles.use_denoising = False
    sc.cycles.seed = 0
    sc.render.film_transparent = True
    sc.render.resolution_x = RES
    sc.render.resolution_y = RES
    sc.render.resolution_percentage = 100
    sc.render.dither_intensity = 0.0
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.render.image_settings.color_depth = "8"
    cam_data = bpy.data.cameras.new("kamera")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = CARD
    cam = bpy.data.objects.new("kamera", cam_data)
    # looks along +y: x is right in the picture, z is up
    cam.location = (0.0, -6.0, 0.0)
    cam.rotation_euler = (math.pi / 2, 0.0, 0.0)
    sc.collection.objects.link(cam)
    sc.camera = cam
    return sc


def sock(sockets, name, kind="RGBA"):
    """The socket of that name and type (the mix node has an A and a B for numbers, vectors and colours)."""
    return next(x for x in sockets if x.name == name and x.type == kind)


def node(nt, kind, x, y):
    n = nt.nodes.new(kind)
    n.location = (x, y)
    return n


def colour_materials(scan_path):
    """Leaves: scan colour times a per-leaf brightness (colour attribute) times ambient occlusion, as emission, so the
    picture holds the colour and the occlusion without any light. Twigs the same in dark brown."""
    img = bpy.data.images.load(scan_path)
    mats = {}
    for name in ("blatt", "zweig"):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        nt = m.node_tree
        nt.nodes.clear()
        out = node(nt, "ShaderNodeOutputMaterial", 600, 0)
        em = node(nt, "ShaderNodeEmission", 400, 0)
        ao = node(nt, "ShaderNodeAmbientOcclusion", 200, 0)
        ao.samples = 32
        ao.inputs["Distance"].default_value = 0.5
        mul = node(nt, "ShaderNodeMix", 0, 0)
        mul.data_type = "RGBA"
        mul.blend_type = "MULTIPLY"
        sock(mul.inputs, "Factor", "VALUE").default_value = 1.0
        if name == "blatt":
            tex = node(nt, "ShaderNodeTexImage", -400, 0)
            tex.image = img
            tex.interpolation = "Cubic"
            attr = node(nt, "ShaderNodeVertexColor", -400, -250)
            attr.layer_name = "hell"
            nt.links.new(tex.outputs["Color"], sock(mul.inputs, "A"))
            nt.links.new(attr.outputs["Color"], sock(mul.inputs, "B"))
        else:
            sock(mul.inputs, "A").default_value = (*TWIG, 1.0)
            sock(mul.inputs, "B").default_value = (1.0, 1.0, 1.0, 1.0)
        nt.links.new(sock(mul.outputs, "Result"), ao.inputs["Color"])
        nt.links.new(ao.outputs["Color"], em.inputs["Color"])
        nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
        mats[name] = m
    return mats


def normal_material():
    """The normal seen from the camera, written as colour (the picture is saved without any colour transform)."""
    m = bpy.data.materials.new("normale")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = node(nt, "ShaderNodeOutputMaterial", 800, 0)
    em = node(nt, "ShaderNodeEmission", 600, 0)
    geo = node(nt, "ShaderNodeNewGeometry", -200, 0)
    vt = node(nt, "ShaderNodeVectorTransform", 0, 0)
    vt.vector_type = "NORMAL"
    vt.convert_from = "WORLD"
    vt.convert_to = "CAMERA"
    scale = node(nt, "ShaderNodeVectorMath", 200, 0)
    scale.operation = "MULTIPLY_ADD"
    scale.inputs[1].default_value = (0.5, 0.5, 0.5)
    scale.inputs[2].default_value = (0.5, 0.5, 0.5)
    nt.links.new(geo.outputs["Normal"], vt.inputs["Vector"])
    nt.links.new(vt.outputs["Vector"], scale.inputs[0])
    nt.links.new(scale.outputs["Vector"], em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    return m


class Cluster:
    """Collects leaves and twigs of one cluster in one mesh and a few curves."""

    def __init__(self, leaves, rng):
        self.leaves = leaves
        self.rng = rng
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.col = self.bm.loops.layers.float_color.new("hell")
        self.twigs = []

    def leaf(self, pos, normal, tip, length):
        """A leaf at pos, its face turned to normal, its tip towards tip; length in metres. Leaves that would reach
        out of the card are left out."""
        n = normal.normalized()
        t = (tip - n * tip.dot(n)).normalized()
        s = n.cross(t)
        if abs(pos.x) + length * 0.5 > LIMIT or abs(pos.z) + length * 0.5 > LIMIT:
            return False
        lf = self.leaves[self.rng.randrange(len(self.leaves))]
        bx, by, bw, bh = lf["box"]
        cx, cy = bx + bw * 0.5, by + bh * 0.5
        bend = self.rng.uniform(0.0, 0.25)
        verts = []
        uvs = []
        for u, v in lf["outline"]:
            lx = (u - cx) / bh * length
            ly = (v - cy) / bh * length
            # the leaf bends back a little along its length
            p = pos + s * lx + t * ly - n * bend * (ly / length) ** 2 * length
            verts.append(self.bm.verts.new(p))
            uvs.append((u, v))
        try:
            face = self.bm.faces.new(verts)
        except ValueError:
            return False
        shade = self.rng.uniform(0.78, 1.1) * (1.0 - 0.35 * min(1.0, max(0.0, (pos.y + 0.25) / 0.5)))
        warm = self.rng.uniform(-0.06, 0.06)
        for loop, uv in zip(face.loops, uvs):
            loop[self.uv].uv = uv
            loop[self.col] = (shade * (1 + warm), shade, shade * (1 - warm), 1.0)
        return True

    def twig(self, points, r0, r1):
        self.twigs.append((points, r0, r1))

    def build(self, name, mats):
        mesh = bpy.data.meshes.new(name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        obj = bpy.data.objects.new(name, mesh)
        mesh.materials.append(mats["blatt"])
        bpy.context.scene.collection.objects.link(obj)
        objs = [obj]
        for k, (pts, r0, r1) in enumerate(self.twigs):
            cu = bpy.data.curves.new("%s_zweig_%d" % (name, k), "CURVE")
            cu.dimensions = "3D"
            cu.bevel_depth = 1.0
            cu.bevel_resolution = 2
            sp = cu.splines.new("POLY")
            sp.points.add(len(pts) - 1)
            for i, p in enumerate(pts):
                sp.points[i].co = (p.x, p.y, p.z, 1.0)
                sp.points[i].radius = r0 + (r1 - r0) * i / max(1, len(pts) - 1)
            cu.materials.append(mats["zweig"])
            co = bpy.data.objects.new(cu.name, cu)
            bpy.context.scene.collection.objects.link(co)
            objs.append(co)
        return objs


def rand_in(rng, r):
    while True:
        v = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))
        if v.length <= 1.0:
            return Vector((v.x * r.x, v.y * r.y, v.z * r.z))


def dense(c, rng, below):
    """Eleven or twelve clumps of leaves on twigs from low in the middle of the cluster, filling a round blob; the twigs
    show only between the clumps. below: the leaves turn more downwards and away, as seen from below."""
    base = Vector((rng.uniform(-0.1, 0.1), 0.15, -0.72))
    centres = []
    want = rng.randint(11, 12)
    tries = 0
    while len(centres) < want and tries < 2000:
        tries += 1
        p = Vector((rng.uniform(-0.78, 0.78), rng.uniform(-0.22, 0.22), rng.uniform(-0.62, 0.72)))
        if (p.x / 0.8) ** 2 + ((p.z - 0.05) / 0.68) ** 2 > 1.0:
            continue
        if all((p - q).length > 0.28 for q in centres):
            centres.append(p)
    face = Vector((0.0, -1.0, -0.45 if below else 0.45))
    for cc in centres:
        mid = base.lerp(cc, 0.55) + Vector((rng.uniform(-0.1, 0.1), 0.0, 0.06))
        c.twig([base, mid, cc], 0.022, 0.008)
        rc = rng.uniform(0.34, 0.44)
        for _ in range(rng.randint(28, 32)):
            p = cc + rand_in(rng, Vector((rc, rc * 0.7, rc)))
            out = (p - cc).normalized() if (p - cc).length > 1e-3 else Vector((0, 0, 1))
            n = out * 0.9 + face.normalized() * 0.8 + Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * 0.45
            tip = (p - cc) + Vector((rng.uniform(-0.1, 0.1), 0.0, rng.uniform(-0.05, 0.15)))
            c.leaf(p, n, tip, rng.uniform(0.15, 0.21))


def spray(c, rng):
    """Three or four twigs fanning out from low on the left, with leaves on both sides: an open, ragged outline."""
    base = Vector((-0.2, 0.0, -0.9))
    count = rng.randint(3, 4)
    for k in range(count):
        a = math.radians(45 + 90 * (k + rng.uniform(0.2, 0.8)) / count)
        length = rng.uniform(1.1, 1.45)
        d = Vector((math.cos(a), rng.uniform(-0.15, 0.15), math.sin(a)))
        pts = [base]
        p = base.copy()
        for i in range(4):
            d = (d + Vector((rng.uniform(-0.25, 0.25), 0.0, rng.uniform(-0.1, 0.25)))).normalized()
            p = p + d * length / 4
            pts.append(p.copy())
        c.twig(pts, 0.018, 0.005)
        # leaves along the outer two thirds of the twig, alternating sides, the tip with a small tuft
        steps = rng.randint(13, 16)
        for i in range(steps):
            t = 0.15 + 0.85 * i / steps
            seg = min(3, int(t * 4))
            q = pts[seg].lerp(pts[seg + 1], t * 4 - seg)
            along = (pts[seg + 1] - pts[seg]).normalized()
            side = along.cross(Vector((0, -1, 0))).normalized() * (1 if i % 2 == 0 else -1)
            tip = along * 0.6 + side
            n = Vector((rng.uniform(-0.5, 0.5), -1.0, rng.uniform(0.0, 0.7)))
            c.leaf(q + side * 0.06, n, tip, rng.uniform(0.19, 0.26))
        for _ in range(3):
            c.leaf(pts[-1] + Vector((rng.uniform(-0.06, 0.06), 0, rng.uniform(-0.04, 0.06))),
                   Vector((rng.uniform(-0.5, 0.5), -1.0, 0.3)), along + Vector((rng.uniform(-0.6, 0.6), 0, 0)), rng.uniform(0.18, 0.24))


def render(sc, path, raw):
    sc.view_settings.view_transform = "Raw" if raw else "Standard"
    sc.view_settings.look = "None"
    sc.view_settings.exposure = 0.0
    sc.view_settings.gamma = 1.0
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def main():
    scan, json_path, out_dir = args()
    # Blender takes a relative output path from the root of the drive, not from the working folder
    out_dir = os.path.abspath(out_dir)
    os.makedirs(out_dir, exist_ok=True)
    with open(json_path) as f:
        leaves = json.load(f)["leaves"]
    sc = setup_scene()
    mats = colour_materials(os.path.abspath(scan))
    nmat = normal_material()
    for n in range(4):
        rng = random.Random(40 + n)
        c = Cluster(leaves, rng)
        if n == 2:
            spray(c, rng)
        else:
            dense(c, rng, n == 3)
        objs = c.build("bueschel_%d" % n, mats)
        print("Büschel %d: %d Blätter" % (n, len(objs[0].data.polygons)))
        render(sc, os.path.join(out_dir, "farbe_%d.png" % n), False)
        saved = []
        for o in objs:
            saved.append(list(o.data.materials))
            for i in range(len(o.data.materials)):
                o.data.materials[i] = nmat
        render(sc, os.path.join(out_dir, "normal_%d.png" % n), True)
        for o in objs:
            bpy.data.objects.remove(o, do_unlink=True)


main()
