"""Builds the crown of Baum A in Blender (5.2, no window): flat, broad tiers and the leaf cards on them.

  blender -b --factory-startup --python-exit-code 1 --python tools/nachbau_krone_blender.py -- <out folder> <picture folder> <seed> [<seed> ...]

For each seed it writes <out folder>/baum_<seed>.json (read by Kit.hero_tiers) and <picture folder>/baum_<seed>_koerper.png
(a picture of the bodies; not into the Godot project, which would import it as a texture). The crown is four to six tiers: layers broader than high (9 to 14 m across, 3 to 4 m high), bumpy on top and
flatter below, their middles from 6 m to 10.6 m: so close that they are pushed into each other; below them 1 to 2 m of limbs
show. They lie round the trunk
as well as above each other and lean to one side. Leaf cards are spread over the surface of each body by
its area and set a little into it; cards deep inside another body are left out. Each card gets
  - a normal: 70 % from its pad (the cards of a layer are split into 3 to 7 pads, the clumps of foliage; the normal points
    away from the middle of the pad, leaning up a little) and 30 % from the smooth surface of its layer, so every pad is
    lit on top and dark below, and not the crown as a whole;
  - a shade: darker the deeper it sits in its body and the less sky it sees past the other bodies (inside darker);
  - a picture of the leaf atlas (0, 1 dense; 2 loose for the outer rim; 3 for the underside), a size and a sway;
  - how high in its small tuft it sits (0 bottom, 1 top; the tufts are about 2 m across), for the shader;
  - whether it is on the underside of its layer (1: its surface faces down), where the shader gives no light from above.
One wreath of hanging cards round the lower rim of the crown ("hang"), spaced so they barely overlap.
A second set of fewer, bigger cards is the version for the distance. Coordinates in the file are Godot's (y up).
Fixed seeds: every run builds the same tiers and nearly the same cards. Blender computes some steps in threads, so a card
right at the border of another tier may be kept in one run and left out in the next; the game reads the files and is
always the same.
"""
import json
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree

DENSITY = 2.8        # cards per square metre of body surface (close version), before hidden ones are left out
DENSITY_LOW = 0.55   # and for the distance
MAX_CARDS = 850      # at most this many cards on a tree near by (2 triangles each; with bark, limbs and the hanging
                     # cards below 3000)
MAX_LOW = 300        # and for the distance
HANG = 1.4           # size of the hanging cards; the wreath sets them 0.85 of that apart, so they barely overlap
SKY = [Vector(d).normalized() for d in [(0, 0, 1), (0.6, 0, 0.8), (-0.6, 0, 0.8), (0, 0.6, 0.8), (0, -0.6, 0.8),
                                        (0.67, 0.55, 0.5), (-0.67, 0.55, 0.5), (0.67, -0.55, 0.5), (-0.67, -0.55, 0.5),
                                        (0.95, 0, 0.3), (-0.95, 0, 0.3), (0, 0.95, 0.3), (0, -0.95, 0.3)]]


def godot(v):
    """Blender (z up) -> Godot (y up)."""
    return [round(v.x, 3), round(v.z, 3), round(-v.y, 3)]


def tiers(rng):
    """The tiers of one tree in Blender coordinates: [centre, radii (x, y, z), turn]. heavy: the side the crown leans to."""
    lean = rng.uniform(0, 2 * math.pi)
    heavy = Vector((math.cos(lean), -math.sin(lean), 0.0))   # Godot (cos, 0, sin) in Blender
    side = Vector((-heavy.y, heavy.x, 0.0))
    n = rng.randint(4, 6)
    out = []
    a0 = rng.uniform(0, 2 * math.pi)
    for k in range(n):
        t = k / (n - 1)
        # thick layers (3 to 4 m) whose middles lie only 1 to 1.6 m apart: they are pushed into each other, as in the
        # still, and no sky shows between them
        h = 6.0 + 4.6 * t + rng.uniform(-0.25, 0.25)
        # round the trunk in the golden angle, 1.2 to 2.2 m out (the top one near the middle), all drawn towards the
        # heavy side
        a = a0 + 2.4 * k
        d = Vector((math.cos(a), math.sin(a), 0.0)) * rng.uniform(1.2, 2.2) * (1.0 - 0.6 * t) + heavy * (1.2 + rng.uniform(-0.4, 0.4))
        rx = (6.4 - 2.2 * t) * rng.uniform(0.9, 1.1)
        out.append([Vector((d.x, d.y, h)), Vector((rx, rx * rng.uniform(0.75, 0.92), rng.uniform(1.8, 2.2))),
                    rng.uniform(0, math.pi)])
    return lean, out


def body(name, centre, radii, turn, rng):
    """A flat, broad body: a sphere scaled to the radii, flatter below, bumpy on top, smoothed."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=40, v_segments=20, radius=1.0)
    off = Vector((rng.uniform(0, 100), rng.uniform(0, 100), rng.uniform(0, 100)))
    ca, sa = math.cos(turn), math.sin(turn)
    for v in bm.verts:
        p = v.co.copy()
        if p.z < 0.0:
            p.z *= 0.75
        bump = noise.noise(p * 1.6 + off) * 0.3 + noise.noise(p * 3.5 + off) * 0.1
        p *= 1.0 + bump * (0.6 + 0.4 * max(p.z, 0.0))
        p = Vector((p.x * radii.x, p.y * radii.y, p.z * radii.z))
        v.co = Vector((p.x * ca - p.y * sa, p.x * sa + p.y * ca, p.z)) + centre
    for f in bm.faces:
        f.smooth = True
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def surface(obj):
    """Triangles of the body with corner positions and smooth corner normals, and their areas."""
    mesh = obj.data
    mesh.calc_loop_triangles()
    tris = []
    for lt in mesh.loop_triangles:
        ps = [mesh.vertices[i].co.copy() for i in lt.vertices]
        # rounded: Blender computes the normals in threads, and the last digits change from run to run
        ns = [Vector([round(c, 4) for c in mesh.vertices[i].normal]) for i in lt.vertices]
        tris.append((ps, ns, lt.area))
    # Blender hands out the triangles in a different order in each run; sorted, the same seed picks the same places
    tris.sort(key=lambda t: tuple(round(c, 4) for c in (t[0][0] + t[0][1] + t[0][2])))
    return tris


def sample(tris, rng):
    total = sum(t[2] for t in tris)
    pick = rng.uniform(0, total)
    for ps, ns, a in tris:
        pick -= a
        if pick <= 0:
            break
    r1, r2 = rng.random(), rng.random()
    if r1 + r2 > 1:
        r1, r2 = 1 - r1, 1 - r2
    w = (1 - r1 - r2, r1, r2)
    p = ps[0] * w[0] + ps[1] * w[1] + ps[2] * w[2]
    n = (ns[0] * w[0] + ns[1] * w[1] + ns[2] * w[2]).normalized()
    return p, n


def inside_other(p, trees, own):
    """How deep p lies inside another body (0: not inside)."""
    deepest = 0.0
    for j, tree in enumerate(trees):
        if j == own:
            continue
        loc, nrm, _, dist = tree.find_nearest(p)
        if loc is not None and (p - loc).dot(nrm) < 0.0:
            deepest = max(deepest, dist)
    return deepest


def sky(p, trees, own):
    open_rays = 0
    for d in SKY:
        hit = False
        for j, tree in enumerate(trees):
            if j == own:
                continue
            if tree.ray_cast(p + d * 0.05, d)[0] is not None:
                hit = True
                break
        open_rays += 0 if hit else 1
    return open_rays / len(SKY)


def pads(points, area, rng, size=30.0, least=3, most=7):
    """Splits the cards of one layer into pads (k-means, one per size square metres of the layer, between least and most,
    heights count 1.6 times): the clumps of foliage the layer is made of. Returns for each point its pad: [middle,
    horizontal radius, vertical radius]."""
    k = max(least, min(most, round(area / size)))
    k = min(k, len(points))
    w = Vector((1.0, 1.0, 1.6))

    def dist(a, b):
        d = a - b
        return (d.x * w.x) ** 2 + (d.y * w.y) ** 2 + (d.z * w.z) ** 2
    order = list(range(len(points)))
    rng.shuffle(order)
    centres = [points[i].copy() for i in order[:k]]
    owner = [0] * len(points)
    for _ in range(12):
        for i, p in enumerate(points):
            owner[i] = min(range(k), key=lambda j: dist(p, centres[j]))
        for j in range(k):
            mine = [points[i] for i in range(len(points)) if owner[i] == j]
            if mine:
                centres[j] = sum(mine, Vector()) / len(mine)
    shape = []
    for j in range(k):
        mine = [points[i] for i in range(len(points)) if owner[i] == j]
        if not mine:
            shape.append((1.0, 0.6))
            continue
        rh = max(0.8, (sum(((p.x - centres[j].x) ** 2 + (p.y - centres[j].y) ** 2) for p in mine) / len(mine)) ** 0.5 * 1.4)
        rv = max(0.5, (sum((p.z - centres[j].z) ** 2 for p in mine) / len(mine)) ** 0.5 * 1.4)
        shape.append((rh, rv))
    return [[centres[owner[i]], shape[owner[i]][0], shape[owner[i]][1]] for i in range(len(points))]


PAD_SHARE = 0.7      # how much of a card's normal comes from its pad (the rest from its layer)
PAD_UP = 0.25        # the pad normals lean up a little: the top of each pad faces the sky
BUSCHEL = 4.0        # square metres of layer surface per small tuft (about 2 m across)


def cards(tier_objs, trees, rng, density, size_range, crown_c, most):
    out = []
    all_tris = [surface(obj) for obj in tier_objs]
    total = sum(t[2] for tris in all_tris for t in tris)
    density = min(density, most / total)
    for i, obj in enumerate(tier_objs):
        tris = all_tris[i]
        area = sum(t[2] for t in tris)
        zs = [v.co.z for v in obj.data.vertices]
        z_lo, z_hi = min(zs), max(zs)
        layer_cards = []
        for _ in range(int(area * density)):
            p, n = sample(tris, rng)
            push = rng.uniform(0.3, 0.8)
            c = p - n * push
            if inside_other(c, trees, i) > 0.35:
                continue
            open_sky = sky(c, trees, i)
            shade = (1.0 - 0.3 * min(1.0, (push - 0.3) / 0.5)) * (0.5 + 0.5 * open_sky)
            cell = rng.randrange(2)
            horiz = Vector((n.x, n.y, 0.0))
            outward = Vector((c.x - crown_c.x, c.y - crown_c.y, 0.0))
            if n.z < -0.45:
                cell = 3
            elif horiz.length > 0.7 and outward.length > 0.1 and horiz.normalized().dot(outward.normalized()) > 0.6 and rng.random() < 0.3:
                cell = 2
            sway = min(1.0, max(0.15, Vector((c.x, c.y)).length / 9.0)) * min(1.0, max(0.2, c.z / 12.0))
            # how high in its layer the card sits (0 at the bottom, 1 at the top): the shader darkens the layer towards
            # its bottom
            height = min(1.0, max(0.0, (c.z - z_lo) / max(z_hi - z_lo, 0.1)))
            # on the underside of its layer (its surface faces down): no light from above there
            under = min(1.0, max(0.0, (-n.z - 0.2) / 0.3))
            layer_cards.append([c, n, round(rng.uniform(*size_range), 2), cell, round(shade, 3), round(sway, 3), round(height, 3),
                                round(under, 3)])
        # each card takes most of its normal from its pad, so every pad is lit on top and dark below
        if layer_cards:
            owner = pads([lc[0] for lc in layer_cards], area, rng)
            for lc, (pc, rh, rv) in zip(layer_cards, owner):
                d = lc[0] - pc
                pn = Vector((d.x / rh, d.y / rh, d.z / rv + PAD_UP))
                pn = pn.normalized() if pn.length > 1e-4 else Vector((0.0, 0.0, 1.0))
                nn = (pn * PAD_SHARE + lc[1] * (1.0 - PAD_SHARE)).normalized()
                lc[1] = nn
            # small tufts of about 2 m inside the layer (k-means again, one per 4 square metres): every card stores how
            # high it sits in its tuft (0 bottom, 1 top), as the camera sees it. The shader lights the top of every tuft
            # and darkens its bottom, also on the underside of the crown, which is what one sees from below.
            tufts = pads([lc[0] for lc in layer_cards], area, rng, BUSCHEL, 6, 60)
            for lc, (tc, rh, rv) in zip(layer_cards, tufts):
                lc[6] = round(min(1.0, max(0.0, 0.5 + 0.5 * (lc[0].z - tc.z) / max(rv, 0.3))), 3)
                out.append(godot(lc[0]) + godot(lc[1]) + lc[2:])
    return out


def wreath(layout, trees, rng, crown_c):
    """One wreath of hanging cards round the lower rim of the crown. Round the trunk, rays come in level from far out at
    the height of the bottom of each layer; the hit furthest out is the rim there. A card hangs from it, its upper part
    tucked into the layer, facing outwards and mostly down (the sun from above does not reach it). The cards stand 0.85 of their size apart along the rim,
    and a card that lies deep inside another layer (hidden anyway) is left out."""
    out = []
    rims = []
    for a in [i * 2 * math.pi / 120 for i in range(120)]:
        d = Vector((math.cos(a), math.sin(a), 0.0))
        best = None
        for j, (c, r, _) in enumerate(layout):
            z = c.z - r.z * 0.75 + 0.35
            origin = Vector((crown_c.x, crown_c.y, z)) + d * 30.0
            hit = trees[j].ray_cast(origin, -d)
            if hit[0] is not None:
                rad = (Vector((hit[0].x, hit[0].y, 0.0)) - Vector((crown_c.x, crown_c.y, 0.0))).length
                if best is None or rad > best[0]:
                    best = (rad, hit[0], j)
        if best is not None:
            rims.append((best[1], d, best[2]))
    last = None
    for p, d, j in rims:
        c = p - d * 0.3 - Vector((0.0, 0.0, HANG * 0.3))
        if last is not None and (c - last).length < HANG * 0.85:
            continue
        if inside_other(c, trees, -1) > 0.6:
            continue
        # facing outwards but mostly down: the underside of the crown, which the sun from above does not reach
        n = (d * 0.5 + Vector((0.0, 0.0, -0.85))).normalized()
        sway = min(1.0, max(0.15, Vector((c.x, c.y)).length / 9.0)) * min(1.0, max(0.2, c.z / 12.0))
        out.append(godot(c) + godot(n) + [round(HANG * rng.uniform(0.9, 1.1), 2), 2, 0.75, round(sway, 3), 0.0, 1.0])
        last = c
    return out


def picture(path, tier_objs):
    """A plain picture of the bodies from the side, for the documents."""
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x = 960
    sc.render.resolution_y = 540
    sc.render.film_transparent = False
    # a grey world: it lights the undersides, which were as black as the background and made the layers look thin
    if sc.world is None:
        sc.world = bpy.data.worlds.new("welt")
    sc.world.color = (0.18, 0.2, 0.24)
    mat = bpy.data.materials.get("koerper") or bpy.data.materials.new("koerper")
    mat.diffuse_color = (0.35, 0.45, 0.15, 1.0)
    for o in tier_objs:
        o.data.materials.clear()
        o.data.materials.append(mat)
    if sc.camera is None:
        cam = bpy.data.objects.new("kamera", bpy.data.cameras.new("kamera"))
        sc.collection.objects.link(cam)
        sc.camera = cam
        sun = bpy.data.objects.new("sonne", bpy.data.lights.new("sonne", "SUN"))
        sun.rotation_euler = (math.radians(50), 0, math.radians(40))
        sc.collection.objects.link(sun)
    # straight from the side, without perspective, the whole tree
    sc.camera.data.type = "ORTHO"
    sc.camera.data.ortho_scale = 26.0
    sc.camera.location = (0.0, -40.0, 7.0)
    sc.camera.rotation_euler = (math.radians(90), 0.0, 0.0)
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def main():
    a = sys.argv[sys.argv.index("--") + 1:]
    out_dir = os.path.abspath(a[0])
    pic_dir = os.path.abspath(a[1])
    os.makedirs(out_dir, exist_ok=True)
    os.makedirs(pic_dir, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for seed in [int(s) for s in a[2:]]:
        rng = random.Random(seed)
        lean, layout = tiers(rng)
        objs = [body("etage_%d" % k, c, r, turn, rng) for k, (c, r, turn) in enumerate(layout)]
        trees = [BVHTree.FromObject(o, bpy.context.evaluated_depsgraph_get()) for o in objs]
        crown_c = sum((c for c, _, _ in layout), Vector()) / len(layout)
        high = cards(objs, trees, random.Random(seed * 7 + 1), DENSITY, (1.2, 1.6), crown_c, MAX_CARDS)
        low = cards(objs, trees, random.Random(seed * 7 + 2), DENSITY_LOW, (2.8, 3.4), crown_c, MAX_LOW)
        hang = wreath(layout, trees, random.Random(seed * 7 + 3), crown_c)
        data = {
            "seed": seed,
            "lean": round(lean, 4),
            "tiers": [{"c": godot(c), "r": [round(r.x, 2), round(r.z, 2), round(r.y, 2)], "turn": round(t, 3)} for c, r, t in layout],
            "cards": high,
            "cards_low": low,
            "hang": hang,
        }
        with open(os.path.join(out_dir, "baum_%d.json" % seed), "w") as f:
            json.dump(data, f)
        print("Baum %d: %d Etagen, %d Karten, fern %d, Kranz %d" % (seed, len(layout), len(high), len(low), len(hang)))
        picture(os.path.join(pic_dir, "baum_%d_koerper.png" % seed), objs)
        for o in objs:
            bpy.data.objects.remove(o, do_unlink=True)


main()
