class_name Kit
extends RefCounted
## Builds the meshes of the style test in code: the grass clump, broadleaf trees and bushes made of
## leaf-cluster cards, spruces and firs of branch cards, pines, junipers and mountain pines of needle tufts,
## and rocks. Every tree is one surface (see shaders/nature.gdshader).

## The rocks stay at the end: World treats every kind from ROCK_A on as a rock. LOG is a fallen trunk beside the path,
## ROOT a few roots across it.
enum { BEECH, BIRCH, OAK, MAPLE, ROWAN, BUSH, SPRUCE, FIR, PINE, JUNIPER, WILLOW, MUGO, LOG, ROOT, ROCK_A, ROCK_B, ROCK_C, COUNT }

## Cells of textures/leaves.png (2 x 6): 0-1 oval leaves, 2-3 small leaves, 4-5 fir branches, 6-7 maple leaves,
## 8 long pine needles, 9 short dense needles, 10-11 willow leaves.
const ATLAS_ROWS := 6.0

## Crown centre height, radii, sub-crowns, clusters per sub-crown, card size, leaf cells, bark, trunk radius, stems,
## ridges (depth of the furrows in the bark), roots (size of the root buttresses at the foot) and hang (willows:
## cards that hang below each sub-crown).
const SPECIES := {
	BEECH: {"cy": 5.6, "rx": 4.0, "ry": 3.5, "lobes": 8, "per": 5, "size": 1.75, "cells": [0, 1], "bark": Color(0.25, 0.245, 0.215, 0.0), "trunk": 0.34, "stems": 1, "ridges": 0.0, "roots": 0.45},
	BIRCH: {"cy": 6.6, "rx": 2.3, "ry": 3.8, "lobes": 7, "per": 4, "size": 1.45, "cells": [2, 3], "bark": Color(0.8, 0.78, 0.71, 0.0), "trunk": 0.2, "stems": 1, "ridges": 0.0, "roots": 0.2},
	OAK: {"cy": 5.6, "rx": 5.0, "ry": 2.9, "lobes": 9, "per": 5, "size": 1.8, "cells": [0, 1], "bark": Color(0.11, 0.08, 0.045, 0.0), "trunk": 0.42, "stems": 1, "ridges": 0.22, "roots": 0.45},
	MAPLE: {"cy": 5.2, "rx": 3.8, "ry": 3.6, "lobes": 9, "per": 6, "size": 1.75, "cells": [6, 7], "bark": Color(0.15, 0.1, 0.05, 0.0), "trunk": 0.3, "stems": 1, "ridges": 0.14, "roots": 0.4},
	ROWAN: {"cy": 3.9, "rx": 2.4, "ry": 2.2, "lobes": 6, "per": 4, "size": 1.3, "cells": [2, 3], "bark": Color(0.19, 0.175, 0.14, 0.0), "trunk": 0.15, "stems": 3, "ridges": 0.0, "roots": 0.15},
	BUSH: {"cy": 0.85, "rx": 1.55, "ry": 1.0, "lobes": 3, "per": 5, "size": 1.15, "cells": [0, 1, 2, 3], "bark": Color(0.3, 0.25, 0.2, 0.0), "trunk": 0.0, "stems": 0, "ridges": 0.0, "roots": 0.0},
	WILLOW: {"cy": 6.0, "rx": 4.4, "ry": 3.2, "lobes": 9, "per": 5, "size": 1.6, "cells": [10, 11], "bark": Color(0.15, 0.13, 0.1, 0.0), "trunk": 0.36, "stems": 2, "ridges": 0.22, "roots": 0.35, "hang": 2},
}

## Baum A of the reconstruction lab (hero_b): rows of its own atlas textures/leaves_b.png (2 x 2 tufts of leaves).
const HERO_ROWS := 2.0

## Birch branches, the dark dashes in birch bark, and the moss at the foot of the trunks.
const BIRCH_BRANCH := Color(0.55, 0.52, 0.47, 0.0)
const BIRCH_MARK := Color(0.035, 0.032, 0.03, 0.0)
const MOSS := Color(0.075, 0.11, 0.03, 0.0)
## Pine bark: grey and furrowed at the foot, thin and orange-red higher up; the bark of the mountain pine.
const PINE_BARK := Color(0.12, 0.085, 0.06, 0.0)
const PINE_BARK_TOP := Color(0.42, 0.13, 0.04, 0.0)
const MUGO_BARK := Color(0.09, 0.065, 0.045, 0.0)
## Fallen trunks: weathered bark, moss on the upper side, the wood of the broken foot.
const LOG_BARK := Color(0.12, 0.1, 0.075, 0.0)
const LOG_MOSS := Color(0.06, 0.1, 0.025, 0.0)
const LOG_WOOD := Color(0.3, 0.2, 0.11, 0.0)
## Roots across the path: red-brown bark, worn lighter on top by hooves, wheels and feet.
const ROOT_BARK := Color(0.2, 0.12, 0.07, 0.0)
const ROOT_WORN := Color(0.36, 0.25, 0.16, 0.0)
## An icosahedron, the start of the rocks: its corners (not yet of length 1) and faces.
const ICO_VERTS := [Vector3(-1, 1.618, 0), Vector3(1, 1.618, 0), Vector3(-1, -1.618, 0), Vector3(1, -1.618, 0),
	Vector3(0, -1, 1.618), Vector3(0, 1, 1.618), Vector3(0, -1, -1.618), Vector3(0, 1, -1.618),
	Vector3(1.618, 0, -1), Vector3(1.618, 0, 1), Vector3(-1.618, 0, -1), Vector3(-1.618, 0, 1)]
const ICO_FACES := [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
	[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]


class Builder:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var tg := PackedFloat32Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	# leaf cards of Baum A (hero_b): per vertex 0, 0, 1 and the first number of the normal of the whole crown (see
	# crown_normal and nature_toon.gdshader); empty for all other meshes
	var custom := PackedFloat32Array()

	func vert(p: Vector3, nn: Vector3, tangent: Vector3, col: Color, t: Vector2, sway: float) -> int:
		v.append(p)
		n.append(nn)
		tg.append(tangent.x)
		tg.append(tangent.y)
		tg.append(tangent.z)
		tg.append(1.0)
		c.append(col)
		uv.append(t)
		uv2.append(Vector2(sway, 0.0))
		return v.size() - 1

	## Gives vertex i of a card the normal of the whole crown as well (nature_toon.gdshader turns to it in the distance),
	## folded flat (octahedral) into the fourth number of CUSTOM0 and UV2.y; the third number (1) marks the card.
	func crown_normal(i: int, nn: Vector3) -> void:
		var a := nn / maxf(absf(nn.x) + absf(nn.y) + absf(nn.z), 0.0001)
		var e := Vector2(a.x, a.y)
		if a.z < 0.0:
			e = Vector2((1.0 - absf(a.y)) * signf(a.x), (1.0 - absf(a.x)) * signf(a.y))
		if custom.size() < (i + 1) * 4:
			custom.resize((i + 1) * 4)
		custom[i * 4 + 2] = 1.0
		custom[i * 4 + 3] = e.x
		uv2[i] = Vector2(uv2[i].x, e.y)

	func tri(a: int, b: int, d: int) -> void:
		idx.append(a)
		idx.append(b)
		idx.append(d)

	func to_mesh(material: Material) -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TANGENT] = tg
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_TEX_UV2] = uv2
		arr[Mesh.ARRAY_INDEX] = idx
		var flags := 0
		if not custom.is_empty():
			custom.resize(v.size() * 4)
			arr[Mesh.ARRAY_CUSTOM0] = custom
			flags = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
		m.surface_set_material(0, material)
		return m

	## A tapered trunk or branch along the points, carved in flat faces: every face between two rings has
	## its own normal and its own shade, so the bark catches the light face by face. The faces wind slowly
	## around the tube and its corners lie unevenly. ridges sets every other corner deeper (furrowed bark),
	## roots adds three root buttresses at the foot. marks: for each segment, the chance of a dark dash
	## (birch bark). top: a second bark colour that takes over between the heights top_from and top_to (pines).
	## contrast scales how much the shade changes from face to face (1: as built); moss: how much moss at the foot.
	func bark(points: Array, radii: Array, sides: int, col: Color, sway_from: float, sway_to: float,
			rng: RandomNumberGenerator, ridges := 0.0, roots := 0.0, marks: Array = [],
			top := Color(-1.0, 0.0, 0.0, 0.0), top_from := 0.0, top_to := 0.0, contrast := 1.0, moss := 0.6) -> void:
		var count := points.size()
		# how far the faces wind around the tube per metre
		var twist := rng.randf_range(0.06, 0.14) * (1.0 if rng.randf() < 0.5 else -1.0)
		var along := 0.0
		var lobes := rng.randf() * TAU
		# an uneven cross-section that stays the same all the way up, so the faces run on in long strips
		var shape := []
		for s in sides:
			shape.append(rng.randf_range(0.88, 1.08))
		var rings := []
		var dirs := []
		var side := Vector3.ZERO
		for i in count:
			var p: Vector3 = points[i]
			var ahead: Vector3 = points[mini(i + 1, count - 1)]
			var behind: Vector3 = points[maxi(i - 1, 0)]
			var dir := (ahead - behind).normalized()
			if i == 0:
				side = dir.cross(Vector3.FORWARD)
				if side.length() < 0.1:
					side = dir.cross(Vector3.RIGHT)
			# the frame travels along the tube, so the faces do not wind where it bends
			side = (side - dir * side.dot(dir)).normalized()
			var side2 := dir.cross(side)
			if i > 0:
				along += p.distance_to(points[i - 1])
			var foot := pow(1.0 - clampf(p.y / 0.9, 0.0, 1.0), 2.0)
			var ring := []
			for s in sides:
				var a0 := TAU * s / sides
				var a := a0 + twist * along
				var r: float = radii[i] * float(shape[s]) * rng.randf_range(0.98, 1.02)
				if s % 2 == 1:
					r *= 1.0 - ridges
				r *= 1.0 + roots * foot * maxf(0.0, cos(3.0 * a0 + lobes))
				ring.append(p + (side * cos(a) + side2 * sin(a)) * r)
			rings.append(ring)
			dirs.append(dir)
		# streaks running up the bark: every side of the tube a little lighter or darker
		var streaks := []
		for s in sides:
			streaks.append(rng.randf_range(0.8, 1.12))
		for i in count - 1:
			var sway_a := lerpf(sway_from, sway_to, float(i) / float(count - 1))
			var sway_b := lerpf(sway_from, sway_to, float(i + 1) / float(count - 1))
			var centre: Vector3 = ((points[i] as Vector3) + (points[i + 1] as Vector3)) * 0.5
			var chance: float = marks[i] if i < marks.size() else 0.0
			var dash := false
			for s in sides:
				var a: Vector3 = rings[i][s]
				var b: Vector3 = rings[i][(s + 1) % sides]
				var d: Vector3 = rings[i + 1][s]
				var e: Vector3 = rings[i + 1][(s + 1) % sides]
				var nn := (e - a).cross(b - d)
				if nn.dot((a + b + d + e) * 0.25 - centre) < 0.0:
					nn = -nn
				nn = nn.normalized()
				var y := (a.y + b.y + d.y + e.y) * 0.25
				var f: float = streaks[s] * rng.randf_range(0.9, 1.1) * lerpf(0.7, 1.0, smoothstep(-0.2, 0.9, y))
				f = 1.0 + (f - 1.0) * contrast
				var base := col
				if top.r >= 0.0:
					base = col.lerp(top, smoothstep(top_from, top_to, y))
				var c := Color(base.r * f, base.g * f, base.b * f, 0.0)
				if roots > 0.0:
					# moss on the shady side of the foot
					c = c.lerp(MOSS, clampf(nn.z * 1.4, 0.0, 1.0) * (1.0 - smoothstep(0.1, 1.3, y)) * moss)
				# dashes are wider than high: a dark face often continues on the next side
				dash = rng.randf() < (maxf(chance, 0.55) if dash else chance)
				if dash:
					c = BIRCH_MARK
				var up: Vector3 = dirs[i]
				var ia := vert(a, nn, up, c, Vector2.ZERO, sway_a)
				var ib := vert(b, nn, up, c, Vector2.ZERO, sway_a)
				var id := vert(d, nn, up, c, Vector2.ZERO, sway_b)
				var ie := vert(e, nn, up, c, Vector2.ZERO, sway_b)
				tri(ia, id, ib)
				tri(ib, id, ie)

	## One card of a leaf cluster. Corner normals point away from the crown centre, so the crown
	## is lit like a soft round volume; COLOR.r darkens the inside of the crown.
	func leaf_card(centre: Vector3, right: Vector3, up: Vector3, size: float, cell: int, flip: bool,
			crown_c: Vector3, crown_r: Vector3, spread: float) -> void:
		var hs := size * 0.5
		var corners := [centre - right * hs - up * hs, centre + right * hs - up * hs, centre - right * hs + up * hs, centre + right * hs + up * hs]
		var cu := float(cell % 2) * 0.5
		var cv := float(cell / 2) / ATLAS_ROWS
		var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(0, 0), Vector2(1, 0)]
		var ids := []
		for k in 4:
			var p: Vector3 = corners[k]
			var q := (p - crown_c) / crown_r
			var nn := q.normalized()
			var low := clampf((p.y - (crown_c.y - crown_r.y)) / (2.0 * crown_r.y), 0.0, 1.0)
			var shade := clampf(0.42 + 0.6 * q.length(), 0.4, 1.06) * (0.74 + 0.26 * low)
			var t: Vector2 = uvs[k]
			if flip:
				t.x = 1.0 - t.x
			var sway := clampf(Vector2(p.x, p.z).length() / maxf(spread, 0.5), 0.15, 1.0) * clampf(p.y / (crown_c.y + crown_r.y), 0.2, 1.0)
			ids.append(vert(p, nn, right, Color(shade, 1.0, 1.0, 1.0), Vector2(cu + t.x * 0.5, cv + t.y / ATLAS_ROWS), sway))
		tri(ids[0], ids[2], ids[1])
		tri(ids[1], ids[2], ids[3])

	## A fir branch card from p0 along dir; the painted branch runs from the trunk (u = 0) to the tip.
	func branch_card(p0: Vector3, dir: Vector3, side: Vector3, length: float, width: float, cell: int,
			axis_r: float, shade_mul: float, sway_mul: float) -> void:
		var cu := float(cell % 2) * 0.5
		var cv := float(cell / 2) / ATLAS_ROWS
		var v0 := cv + 0.2 / ATLAS_ROWS
		var v1 := cv + 0.82 / ATLAS_ROWS
		var p1 := p0 + dir * length
		var corners := [p0 - side * width * 0.25, p0 + side * width * 0.25, p1 - side * width * 0.5, p1 + side * width * 0.5]
		var uvs := [Vector2(cu, v0 + (v1 - v0) * 0.38), Vector2(cu, v0 + (v1 - v0) * 0.62), Vector2(cu + 0.5, v0), Vector2(cu + 0.5, v1)]
		var ids := []
		for k in 4:
			var p: Vector3 = corners[k]
			var out := Vector3(p.x, 0.0, p.z)
			var nn := (out / maxf(axis_r, 0.3) + Vector3.UP * 0.7).normalized()
			var along := 0.0 if k < 2 else 1.0
			var shade := lerpf(0.5, 1.0, along) * shade_mul
			ids.append(vert(p, nn, dir, Color(shade, 1.0, 1.0, 1.0), uvs[k], lerpf(0.1, 1.0, along) * sway_mul))
		tri(ids[0], ids[2], ids[1])
		tri(ids[1], ids[2], ids[3])

	## Three crossing cards: two upright ones at right angles and one lying almost flat.
	func cluster(centre: Vector3, size: float, rng: RandomNumberGenerator, crown_c: Vector3, crown_r: Vector3, cards: int, cells: Array) -> void:
		var a := rng.randf() * TAU
		var r1 := Vector3(cos(a), 0.0, sin(a))
		var r2 := Vector3(cos(a + PI * 0.5), 0.0, sin(a + PI * 0.5))
		var tilt := deg_to_rad(rng.randf_range(-12.0, 12.0))
		var u1 := Vector3.UP.rotated(r1, tilt)
		var u2 := Vector3.UP.rotated(r2, -tilt)
		var u3 := Vector3.UP.rotated(r1, deg_to_rad(rng.randf_range(62.0, 82.0)))
		var planes := [[r1, u1], [r2, u2], [r1.rotated(Vector3.UP, rng.randf_range(-0.6, 0.6)), u3]]
		for k in cards:
			leaf_card(centre, planes[k][0], planes[k][1], size * rng.randf_range(0.9, 1.1), cells[rng.randi() % cells.size()], rng.randf() < 0.5,
				crown_c, crown_r, crown_r.x)


## Grass clump: 6 crossing cards (12 triangles). The UV covers one atlas cell; the shader picks the cell.
static func grass_clump(material: Material) -> ArrayMesh:
	var b := Builder.new()
	# yaw (degrees), width, height, offset x, offset z, lean of the top edge
	var cards := [
		[0.0, 1.0, 0.5, 0.0, 0.0, 0.12], [60.0, 1.0, 0.5, 0.0, 0.0, -0.12], [120.0, 1.0, 0.5, 0.0, 0.0, 0.12],
		[30.0, 0.62, 0.42, 0.16, 0.08, -0.1], [150.0, 0.62, 0.44, -0.14, 0.12, 0.1], [90.0, 0.62, 0.4, 0.03, -0.17, 0.1]]
	for i in cards.size():
		var cd: Array = cards[i]
		var yaw := deg_to_rad(cd[0])
		var right := Vector3(cos(yaw), 0.0, sin(yaw))
		var normal := Vector3(-sin(yaw), 0.0, cos(yaw))
		var base := Vector3(cd[3], -0.04, cd[4])
		var w: float = cd[1]
		var h: float = cd[2]
		var lean: float = cd[5]
		var flip := i >= 3
		var u0 := 1.0 if flip else 0.0
		var u1 := 0.0 if flip else 1.0
		var bl := b.vert(base - right * w * 0.5, Vector3.UP, right, Color.WHITE, Vector2(u0, 1), 0.0)
		var br := b.vert(base + right * w * 0.5, Vector3.UP, right, Color.WHITE, Vector2(u1, 1), 0.0)
		var tl := b.vert(base - right * w * 0.5 + Vector3.UP * h + normal * lean, Vector3.UP, right, Color.WHITE, Vector2(u0, 0), 1.0)
		var tr := b.vert(base + right * w * 0.5 + Vector3.UP * h + normal * lean, Vector3.UP, right, Color.WHITE, Vector2(u1, 0), 1.0)
		b.tri(bl, tl, br)
		b.tri(br, tl, tr)
	return b.to_mesh(material)


## Broadleaf trees and bushes. low = the version for the distance (fewer, bigger cards).
static func broadleaf(kind: int, seed_value: int, low: bool, material: Material) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := Builder.new()
	var sp: Dictionary = SPECIES[kind]
	var cy: float = sp["cy"]
	var rx: float = sp["rx"]
	var ry: float = sp["ry"]
	var bark: Color = sp["bark"]
	var trunk_r: float = sp["trunk"]
	var cells: Array = sp["cells"]
	var scale := rx / 4.0 if kind == BUSH else 1.0
	var lean := Vector3(rng.randf_range(-0.5, 0.5), 0.0, rng.randf_range(-0.5, 0.5)) * (0.0 if kind == BUSH else 1.0)
	if kind == BIRCH or kind == WILLOW:
		lean *= 1.6
	var crown_c := Vector3(lean.x, cy, lean.z)
	var crown_r := Vector3(rx, ry, rx)
	var trunk_top := Vector3(lean.x * 0.9, cy * 0.92, lean.z * 0.9)
	var sides := 5 if low else (6 if kind == ROWAN else (10 if kind == OAK else 8))
	var stems: int = sp["stems"]
	# the bark draws from random numbers of its own
	var brng := RandomNumberGenerator.new()
	brng.seed = seed_value * 31 + 7
	for st in stems:
		var spread := Vector3.ZERO
		if stems > 1:
			var a := TAU * st / stems + rng.randf_range(-0.3, 0.3)
			spread = Vector3(cos(a), 0.0, sin(a)) * rx * 0.35
		if kind != BUSH:
			_trunk(b, kind, trunk_top + spread, trunk_r, sides, low, sp, brng)
	var centres := []
	for i in int(sp["lobes"]):
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 1.0), rng.randf_range(-1, 1)).normalized()
		centres.append(crown_c + dir * crown_r * 0.52)
	centres.append(crown_c + Vector3(0, ry * 0.45, 0))
	for lc in centres:
		var lr := rng.randf_range(1.3, 1.9) * scale * (0.75 if kind == ROWAN else 1.0)
		if kind != BUSH and not low:
			var start := Vector3(0, cy * rng.randf_range(0.5, 0.85), 0).lerp(trunk_top, 0.5)
			var end: Vector3 = start.lerp(lc, 0.85)
			var bc := BIRCH_BRANCH if kind == BIRCH else bark
			b.bark([start, start.lerp(end, 0.5) + Vector3(0, 0.3, 0), end], [trunk_r * 0.42, trunk_r * 0.28, trunk_r * 0.12], 5, bc, 0.2, 0.7, brng)
		var count := 2 if low else int(sp["per"])
		for k in count:
			var off := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.8, 1), rng.randf_range(-1, 1)).limit_length(1.0)
			var size: float = float(sp["size"]) * (1.7 if low else 1.0) * rng.randf_range(0.85, 1.15) * scale
			b.cluster(lc + off * lr * 0.7, size, rng, crown_c, crown_r, 2 if low else 3, cells)
		# willows: upright cards that hang below the outer sub-crowns, like curtains of twigs
		for hk in (0 if low else int(sp.get("hang", 0))):
			var out := Vector3(lc.x - crown_c.x, 0.0, lc.z - crown_c.z)
			if out.length() < 0.3:
				break
			out = out.normalized().rotated(Vector3.UP, rng.randf_range(-0.5, 0.5))
			var p: Vector3 = lc + out * lr * 0.6 + Vector3(0.0, -lr * rng.randf_range(0.6, 1.0), 0.0)
			b.leaf_card(p, out.cross(Vector3.UP).normalized(), Vector3.UP, float(sp["size"]) * rng.randf_range(1.0, 1.3),
				cells[rng.randi() % cells.size()], rng.randf() < 0.5, crown_c, crown_r, crown_r.x)
	return b.to_mesh(material)


## The trunk of a broadleaf tree, from below the ground up into the crown: a wide foot with root
## buttresses, then even steps. Birches get thin bands between the steps for the dark dashes of their bark,
## and a dark foot.
static func _trunk(b: Builder, kind: int, top: Vector3, trunk_r: float, sides: int, low: bool, sp: Dictionary,
		rng: RandomNumberGenerator) -> void:
	var ys := [-0.5, 0.0]
	if low:
		ys.append_array([0.4, top.y * 0.5, top.y])
	elif kind == BIRCH:
		ys.append_array([0.12, 0.3])
		var y := 0.42
		while y < top.y - 0.6:
			ys.append_array([y, y + 0.07])
			y += 0.42
		ys.append(top.y)
	else:
		ys.append_array([0.12, 0.3, 0.6, 1.0])
		for k in 5:
			ys.append(lerpf(1.0, top.y, float(k + 1) / 5.0))
	var pts := []
	var radii := []
	var marks := []
	# the trunk bends in a gentle wave on its way up
	var wave := Vector3(rng.randf() * TAU, rng.randf_range(0.9, 1.5), rng.randf() * TAU)
	for i in ys.size():
		var y: float = ys[i]
		var t := (y + 0.5) / (top.y + 0.5)
		var p := Vector3(top.x * t, y, top.z * t)
		p += Vector3(sin(y * wave.y + wave.x), 0.0, sin(y * wave.y * 0.8 + wave.z)) * 0.08 * (1.0 - absf(t - 0.5) * 2.0)
		pts.append(p)
		# the foot widens in a soft curve into the ground
		var flare := 1.0 + 0.5 * pow(1.0 - clampf(y, 0.0, 1.0), 3.0)
		radii.append(lerpf(trunk_r * 1.2, trunk_r * 0.38, pow(t, 0.8)) * flare)
		if kind == BIRCH and i + 1 < ys.size():
			# dark foot, then dark dashes in the thin bands, more of them low down
			var thin: bool = float(ys[i + 1]) - y < 0.1
			marks.append(1.0 if y < 0.1 else (0.5 if y < 0.25 else (lerpf(0.7, 0.25, t) if thin else lerpf(0.12, 0.0, t))))
	b.bark(pts, radii, sides, sp["bark"], 0.0, 0.25, rng, sp["ridges"], sp["roots"], marks)


## Baum A after Weg B (docs/entscheidungen-look.md): the build of the tree from the target picture, the foliage built like
## the oak of "Toon Fantasy Nature". A short, thick, gnarled trunk forks early into three or four thick limbs that swing
## out wide and flat, with a side branch here and there; the masses of leaves form a dome of clouds, a low ring at the
## ends of the limbs, a higher ring on twigs from their middle, the top over the fork, between them dark limbs. The form
## of the crown (art "formen": a dome, round and high, broad, leaning, or two crowns) comes from the seed, or is asked for. Each mass is filled through its whole volume with fixed
## leaf cards turned every way (textures/leaves_b.png, tools/nachbau_blatt_b.py), so many near its middle, half within
## 0.8 of its radius, a few just beyond it, as on the oak. A card takes its normal half from the middle of its mass and
## half from the middle of the whole crown (art "normalen_krone"), and also keeps the normal of the whole crown for the
## distance (Builder.crown_normal); COLOR.r darkens it towards the inside of its mass, COLOR.g is its height in the mass
## (the light on top), COLOR.b is 0 on the underside of the crown. All sizes come from art (data/baumarten.json) and the
## seed; the first number drawn is the side the crown leans to (hero_lean). low: a simpler skeleton and fewer, bigger
## cards, for the distance.
static func hero_b(seed_value: int, low: bool, material: Material, art: Dictionary, form := "", trunk_form := "") -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var brng := RandomNumberGenerator.new()
	brng.seed = seed_value * 31 + 7
	var lrng := RandomNumberGenerator.new()
	lrng.seed = seed_value * 17 + 3
	var b := Builder.new()
	var rc: Array = art["rinde"]
	var bark := Color(rc[0], rc[1], rc[2], 0.0)
	var limb_bark := bark * 0.9
	limb_bark.a = 0.0
	var no_top := Color(-1.0, 0.0, 0.0, 0.0)
	var lean_az := rng.randf() * TAU
	var heavy := Vector3(cos(lean_az), 0.0, sin(lean_az))
	# the form of the trunk, by the seed from the trunk forms of the kind (art "stamm_formen", or the one asked for):
	# straight, leaning, twisted, or two trunks from one foot
	var sforms: Dictionary = art["stamm_formen"]
	if trunk_form == "":
		trunk_form = _pick_form(sforms, rng)
	var sf: Dictionary = sforms[trunk_form]
	# the trunk: short, thick, leaning to the heavy side and gnarled (two crooks of different length, bulges)
	var top := rng.randf_range(art["stamm_hoehe"][0], art["stamm_hoehe"][1])
	var r_base := rng.randf_range(art["stamm_dicke"][0], art["stamm_dicke"][1])
	var slant := heavy * rng.randf_range(art["neigung"][0], art["neigung"][1]) * float(sf["neigung"])
	var gnarl: float = float(art["knorrig"]) * float(sf["knorrig"])
	var crook := [rng.randf() * TAU, rng.randf_range(1.2, 1.8), rng.randf() * TAU, rng.randf_range(0.5, 0.8)]
	var ys := [-0.5, 0.0, 0.6, 1.5, top] if low else [-0.5, 0.0, 0.2, 0.5, 0.9, 1.4, 1.9, 2.4, top]
	var pts := []
	var radii := []
	for y in ys:
		var t := clampf((y + 0.5) / (top + 0.5), 0.0, 1.0)
		var c1 := Vector3(sin(y * crook[1] + crook[0]), 0.0, cos(y * crook[1] * 0.9 + crook[0]))
		var c2 := Vector3(sin(y * crook[3] + crook[2]), 0.0, sin(y * crook[3] * 1.3 + crook[2]))
		pts.append(Vector3(0.0, y, 0.0) + slant * maxf(y, 0.0) + (c1 * 0.5 + c2) * gnarl * t)
		radii.append(r_base * lerpf(1.0, 0.8, t) * (1.0 + 0.45 * pow(1.0 - clampf(y, 0.0, 1.0), 3.0))
			* (1.0 + 0.08 * sin(y * 3.1 + crook[2]) * minf(gnarl / 0.35, 2.0)))
	b.bark(pts, radii, 7 if low else 11, bark, 0.0, 0.05, brng, 0.2, 0.5, [], no_top, 0.0, 0.0, 0.5, 0.0)
	var trunk_top: Vector3 = pts[pts.size() - 1]
	var r_top: float = radii[radii.size() - 1]
	# two trunks: a second, thinner one from the same foot, leaning away from the first; the last limb grows from it
	var pts2 := []
	if sf.get("zwei", false):
		var away := (-heavy).rotated(Vector3.UP, rng.randf_range(-0.6, 0.6))
		var top2 := top * rng.randf_range(0.85, 1.0)
		var radii2 := []
		for y in ys:
			var t := clampf((y + 0.5) / (top2 + 0.5), 0.0, 1.0)
			var yy := minf(y, top2)
			pts2.append(Vector3(0.0, yy, 0.0) + away * (0.25 + 0.32 * maxf(yy, 0.0)) + Vector3(sin(yy * 1.7 + crook[0]), 0.0, 0.0) * gnarl * 0.5 * t)
			radii2.append(r_base * 0.7 * lerpf(1.0, 0.8, t) * (1.0 + 0.3 * pow(1.0 - clampf(y, 0.0, 1.0), 3.0)))
		b.bark(pts2, radii2, 6 if low else 9, bark, 0.0, 0.05, brng, 0.2, 0.3, [], no_top, 0.0, 0.0, 0.5, 0.0)
	# the form of the crown, by the seed from the forms of the kind (art "formen", or the one asked for): how long the
	# limbs are, how steeply they rise, how high the top sits, how much the crown leans, or whether it is two crowns
	var forms: Dictionary = art["formen"]
	if form == "":
		form = _pick_form(forms, rng)
	var fm: Dictionary = forms[form]
	var limb_count := rng.randi_range(int(art["aeste"][0]), int(art["aeste"][1]))
	if fm.get("zwei", false):
		limb_count = 2
	var side_total := rng.randi_range(int(art["seitenaeste"][0]), int(art["seitenaeste"][1]))
	var sides_of := []
	for i in limb_count:
		sides_of.append(0)
	for k in side_total:
		sides_of[rng.randi() % limb_count] += 1
	# the masses, a dome of clouds: a low ring at the ends of the limbs, a higher ring on twigs from the middle of the
	# limbs, a little inwards, and the top over the fork; the side branches carry masses in between
	var masses := []
	var lr0: float = r_top * float(art["ast_dicke"])
	var lean_k: float = fm.get("schief", 0.0)
	for i in limb_count:
		var az := lean_az + TAU * i / limb_count + rng.randf_range(-0.35, 0.35)
		if limb_count == 2:
			# two crowns: the limbs fork wide apart, across the heavy side
			az = lean_az + (PI * 0.36 if i == 0 else -PI * 0.36) + rng.randf_range(-0.2, 0.2)
		var out := Vector3(cos(az), 0.0, sin(az))
		var heavy_share := 0.5 + 0.5 * out.dot(heavy)
		var length := rng.randf_range(art["ast_laenge"][0], art["ast_laenge"][1]) * float(fm["laenge"]) \
				* lerpf(0.85 - lean_k * 0.3, 1.15 + lean_k, heavy_share)
		# each limb its own thickness; the limbs swing and bend a little as they go (gnarled), not in a clean curve
		var thick := rng.randf_range(0.72, 1.1)
		var wobble := [rng.randf() * TAU, rng.randf() * TAU, rng.randf_range(0.15, 0.3) * float(sf["knorrig"])]
		var on: Array = pts2 if not pts2.is_empty() and i == limb_count - 1 else pts
		var rise := rng.randf_range(art["ast_hebung"][0], art["ast_hebung"][1]) * float(fm["hebung"])
		var across := out.cross(Vector3.UP) * rng.randf_range(-1.0, 1.0)
		var on_top: float = (on[on.size() - 1] as Vector3).y
		var start := _on_trunk(on, on_top - 0.6 - 0.2 * i)
		var p1 := start + out * length * 0.18 + Vector3(0.0, rise * 0.75, 0.0) + across * 0.3
		var p2 := start + out * length * 0.62 + Vector3(0.0, rise * 0.85, 0.0) - across
		var end := start + out * length + Vector3(0.0, rise, 0.0) + across * 0.4
		var steps := 4 if low else 9
		var limb := [_on_trunk(on, on_top - 1.2)]
		var lr := [lr0 * thick * 1.1]
		var side_w := out.cross(Vector3.UP)
		for s in steps + 1:
			var u := float(s) / float(steps)
			var w := 1.0 - u
			var bend := sin(u * PI)
			limb.append(start * w * w * w + p1 * 3.0 * w * w * u + p2 * 3.0 * w * u * u + end * u * u * u
				+ side_w * sin(u * 2.6 * PI + wobble[0]) * wobble[2] * bend + Vector3.UP * sin(u * 3.3 * PI + wobble[1]) * wobble[2] * 0.5 * bend)
			lr.append(lr0 * thick * lerpf(1.0, 0.16, pow(u, 0.7)))
		b.bark(limb, lr, 5 if low else 8, limb_bark, 0.05, 0.6, brng, 0.0 if low else 0.12, 0.0, [], no_top, 0.0, 0.0, 0.5, 0.0)
		var low_r := rng.randf_range(art["masse_ast"][0], art["masse_ast"][1])
		masses.append([end + Vector3(0.0, low_r * float(art["masse_hoch"]), 0.0), low_r])
		# the higher ring: a twig from the middle of the limb, up and a little inwards
		var km := clampi(roundi(0.5 * steps) + 1, 2, limb.size() - 2)
		var tstart: Vector3 = limb[km]
		var up_r := rng.randf_range(art["masse_oben"][0], art["masse_oben"][1])
		var tend := tstart + Vector3(0.0, low_r * float(fm["stufe"]) + rng.randf_range(0.6, 1.4), 0.0) - out * length * 0.12 \
				+ across * 0.3
		var tr0: float = float(lr[km]) * 0.6
		var tw1 := tstart + out * 1.3 + Vector3(0.0, 0.9, 0.0)
		var tw2 := tend + out * 0.9 - Vector3(0.0, 0.8, 0.0)
		var twig := []
		var twig_r := []
		for s in 5:
			var u := float(s) / 4.0
			var w := 1.0 - u
			twig.append(tstart * w * w * w + tw1 * 3.0 * w * w * u + tw2 * 3.0 * w * u * u + tend * u * u * u)
			twig_r.append(tr0 * lerpf(1.0, 0.3, u))
		b.bark(twig, twig_r, 4 if low else 6, limb_bark, 0.3, 0.8, brng, 0.0, 0.0, [], no_top, 0.0, 0.0, 0.5, 0.0)
		masses.append([tend + Vector3(0.0, 0.3, 0.0), up_r])
		for s in sides_of[i]:
			var kk := clampi(roundi(lerpf(0.45, 0.75, rng.randf()) * steps) + 1, 2, limb.size() - 2)
			var bstart: Vector3 = limb[kk]
			var turn := (1.0 if (s + i) % 2 == 0 else -1.0) * deg_to_rad(rng.randf_range(45.0, 75.0))
			var side_dir := out.rotated(Vector3.UP, turn)
			var blen := rng.randf_range(art["seitenast_laenge"][0], art["seitenast_laenge"][1])
			var brise := rng.randf_range(1.0, 2.4)
			var bmid := bstart + side_dir * blen * 0.5 + Vector3(0.0, brise * 0.6, 0.0)
			var bend := bstart + side_dir * blen + Vector3(0.0, brise, 0.0)
			var br0: float = float(lr[kk]) * 0.65
			b.bark([bstart, bmid, bend], [br0, br0 * 0.6, br0 * 0.3], 4 if low else 6, limb_bark, 0.3, 0.8, brng, 0.0, 0.0, [],
				no_top, 0.0, 0.0, 0.5, 0.0)
			masses.append([bend + Vector3(0.0, 0.3, 0.0), rng.randf_range(art["masse_seite"][0], art["masse_seite"][1])])
	if fm.get("zwei", false):
		# two crowns: a smaller mass on top bridges them, so they read as one tree and not as a heart or a fork
		var bridge := trunk_top + Vector3(0.0, rng.randf_range(art["mitte_hoehe"][0], art["mitte_hoehe"][1]) * 0.85, 0.0)
		masses.append([bridge, rng.randf_range(art["masse_mitte"][0], art["masse_mitte"][1]) * 0.7])
	else:
		# the leader: from the fork it slants up into the top mass and is lost in the leaves, never a straight stick
		var lead_dir := heavy.rotated(Vector3.UP, rng.randf_range(-0.8, 0.8))
		var middle := trunk_top + Vector3(0.0, rng.randf_range(art["mitte_hoehe"][0], art["mitte_hoehe"][1]) * float(fm["hebung"]), 0.0) \
				+ heavy * (0.8 + lean_k * 2.0) + lead_dir * rng.randf_range(0.8, 1.6)
		var mid_r := rng.randf_range(art["masse_mitte"][0], art["masse_mitte"][1])
		masses.append([middle, mid_r])
		var lstart := _on_trunk(pts, top - 0.9)
		var lend := middle - Vector3(0.0, mid_r * 0.3, 0.0)
		var l1 := lstart + Vector3(0.0, 1.4, 0.0) + lead_dir * 0.9
		var l2 := lend - Vector3(0.0, 1.2, 0.0) - lead_dir * 0.5
		var leader := []
		var leader_r := []
		var lsteps := 3 if low else 6
		for s in lsteps + 1:
			var u := float(s) / float(lsteps)
			var w := 1.0 - u
			leader.append(lstart * w * w * w + l1 * 3.0 * w * w * u + l2 * 3.0 * w * u * u + lend * u * u * u)
			leader_r.append(lr0 * 0.8 * lerpf(1.0, 0.2, pow(u, 0.8)))
		b.bark(leader, leader_r, 5 if low else 7, limb_bark, 0.05, 0.6, brng, 0.0, 0.0, [], no_top, 0.0, 0.0, 0.5, 0.0)
	# the crown round all masses (for the normals and the distance)
	var flat: float = art["massen_flach"]
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for m in masses:
		var c: Vector3 = m[0]
		var r: float = m[1]
		lo = lo.min(c - Vector3(r, r * flat, r))
		hi = hi.max(c + Vector3(r, r * flat, r))
	var cc := (lo + hi) * 0.5
	var cr := ((hi - lo) * 0.5).max(Vector3.ONE)
	# the cards fill what the wood leaves of the budget, each mass by its size
	var budget: int = int(art["dreiecke_fern" if low else "dreiecke"]) - b.idx.size() / 3
	var cards := maxi(0, budget / 2)
	var weight := 0.0
	for m in masses:
		weight += pow(float(m[1]), 2.5)
	var size_k := 1.35 if low else 1.0
	var mix_n: float = art["normalen_krone"]
	for m in masses:
		var mc: Vector3 = m[0]
		var mr: float = m[1]
		var n := roundi(cards * pow(mr, 2.5) / weight)
		for k in n:
			# a direction and a distance as on the oak: so many near the middle, half within 0.8, a few beyond the rim
			var d := Vector3(lrng.randf_range(-1, 1), lrng.randf_range(-1, 1), lrng.randf_range(-1, 1))
			if d.length() < 0.05 or d.length() > 1.0:
				d = Vector3(lrng.randf_range(-1, 1), lrng.randf_range(-1, 1), lrng.randf_range(-1, 1))
			d = d.normalized() if d.length() > 0.001 else Vector3.UP
			var rel := minf(1.05 * pow(lrng.randf(), 0.38), 1.1)
			var p := mc + Vector3(d.x, d.y * flat, d.z) * mr * rel
			var size := lrng.randf_range(art["karten"][0], art["karten"][1]) * size_k
			var crown := ((p - cc) / (cr * cr)).normalized()
			var nn := d.lerp(crown, mix_n).normalized()
			var shade := lerpf(float(art["innen"]), 1.0, clampf(rel, 0.0, 1.0))
			var height := clampf(0.5 + 0.5 * d.y * rel, 0.0, 1.0)
			var up_side := clampf((crown.y + 0.5) / 0.5, 0.0, 1.0)
			_b_card(b, lrng, p, size, lrng.randi() % 4, nn, crown, Color(shade, height, up_side, 1.0),
				clampf(Vector2(p.x, p.z).length() / 8.0, 0.15, 1.0))
	if not low:
		print("Krone %d (%s, Stamm %s): %.1f m breit, %.1f m hoch, Verhältnis %.2f" % [seed_value, form, trunk_form, maxf(hi.x - lo.x, hi.z - lo.z), hi.y - lo.y,
			maxf(hi.x - lo.x, hi.z - lo.z) / (hi.y - lo.y)])
	var mesh := b.to_mesh(material)
	return mesh


## A form out of forms ({name: {"anteil": share, ...}}), drawn by rng with the shares as weights.
static func _pick_form(forms: Dictionary, rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for f in forms:
		total += float(forms[f]["anteil"])
	var pick := rng.randf() * total
	for f in forms:
		pick -= float(forms[f]["anteil"])
		if pick <= 0.0:
			return f
	return forms.keys()[0]


## One fixed leaf card of hero_b at p, turned every way, with the normal nn, the normal of the whole crown and the colour
## col (shade, height in its mass, 1 - underside, 1 = leaf).
static func _b_card(b: Builder, rng: RandomNumberGenerator, p: Vector3, size: float, cell: int, nn: Vector3, crown: Vector3,
		col: Color, sway: float) -> void:
	var face := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
	if face.length() < 0.05:
		face = Vector3.FORWARD
	face = face.normalized()
	var helper := Vector3.UP if absf(face.y) < 0.9 else Vector3.RIGHT
	var right := face.cross(helper).normalized().rotated(face, rng.randf() * TAU)
	var up := face.cross(right).normalized()
	var hs := size * 0.5
	var corners := [p - right * hs - up * hs, p + right * hs - up * hs, p - right * hs + up * hs, p + right * hs + up * hs]
	var cu := float(cell % 2) * 0.5
	var cv := float(cell / 2) / HERO_ROWS
	var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(0, 0), Vector2(1, 0)]
	var flip := rng.randf() < 0.5
	var ids := []
	for k in 4:
		var t: Vector2 = uvs[k]
		if flip:
			t.x = 1.0 - t.x
		var id := b.vert(corners[k], nn, right, col, Vector2(cu + t.x * 0.5, cv + t.y / HERO_ROWS), sway)
		b.crown_normal(id, crown)
		ids.append(id)
	b.tri(ids[0], ids[2], ids[1])
	b.tri(ids[1], ids[2], ids[3])


## Where the crown of hero_b(seed_value) leans: the angle in the ground plane (x = cos, z = sin) before the tree is turned.
static func hero_lean(seed_value: int) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng.randf() * TAU


## Spruces (narrow, drooping) and firs (wider, flatter): whorls of branches, each branch two
## crossing cards with the painted fir branch.
static func conifer(kind: int, seed_value: int, low: bool, material: Material) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := Builder.new()
	var spruce := kind == SPRUCE
	var h := rng.randf_range(11.0, 14.0) if spruce else rng.randf_range(9.0, 12.0)
	var r0 := rng.randf_range(2.2, 2.6) if spruce else rng.randf_range(2.9, 3.4)
	# red-brown spruce bark, grey fir bark
	var brng := RandomNumberGenerator.new()
	brng.seed = seed_value * 31 + 7
	var bark := Color(0.17, 0.078, 0.04, 0.0) if spruce else Color(0.16, 0.135, 0.1, 0.0)
	b.bark([Vector3(0, -0.5, 0), Vector3(0, 0.0, 0), Vector3(0, 0.45, 0), Vector3(0, h * 0.5, 0), Vector3(0, h * 0.97, 0)],
		[0.4, 0.38, 0.29, 0.17, 0.05], 5 if low else 7, bark, 0.0, 0.3, brng, 0.12, 0.3)
	# the version for the distance has fewer, longer branches, but enough of them for a closed cone like up close:
	# a sparse one looked like a skeleton and popped up when the detailed model took over
	var layers := (9 if low else 13) if spruce else (8 if low else 11)
	for l in layers:
		var t := float(l) / float(layers - 1)
		var y := 1.3 + t * (h - 1.9)
		var r := pow(1.0 - t, 0.9) * r0 + 0.5
		var count := 5 if low else (7 if t < 0.5 else (6 if t < 0.8 else 5))
		var a0 := rng.randf() * TAU
		for k in count:
			var a := a0 + TAU * k / count + rng.randf_range(-0.25, 0.25)
			var out := Vector3(cos(a), 0.0, sin(a))
			var droop_deg := (rng.randf_range(26.0, 40.0) + 8.0 * (1.0 - t)) if spruce else (rng.randf_range(12.0, 24.0) + 6.0 * (1.0 - t))
			var droop := deg_to_rad(droop_deg)
			var dir := (out * cos(droop) + Vector3.DOWN * sin(droop)).normalized()
			var side := out.cross(Vector3.UP).normalized()
			var p0 := Vector3(0, y, 0) + out * 0.08
			var length := r * rng.randf_range(0.9, 1.1) * (1.25 if low else 1.0)
			var width := length * (0.58 if spruce else 0.66)
			var shade := lerpf(0.72, 1.0, t)
			var cell := 4 + rng.randi() % 2
			# two cards along the branch, tilted against each other like a shallow V; for the distance one card, turned
			# up steeply, every other branch to the other side, so the cone looks closed from every side
			for tilt in ([0.8 if k % 2 == 0 else -0.8] if low else [-0.55, 0.55]):
				b.branch_card(p0, dir, side.rotated(dir, tilt), length, width, cell, r, shade, 0.3 + 0.7 * t)
	var tip := Vector3(0, h * 0.97, 0)
	for k in (2 if low else 3):
		var a := TAU * k / 3.0
		var out := Vector3(cos(a), 0.0, sin(a))
		b.branch_card(tip + Vector3.DOWN * 0.7, (Vector3.UP * 0.9 + out * 0.3).normalized(), out.cross(Vector3.UP).normalized(), 1.0, 0.6, 4, 0.6, 0.85, 1.0)
	return b.to_mesh(material)


## The point of a trunk (a line through the points, from the foot upwards) at the height y.
static func _on_trunk(pts: Array, y: float) -> Vector3:
	for i in range(1, pts.size()):
		var a: Vector3 = pts[i - 1]
		var c: Vector3 = pts[i]
		if c.y >= y:
			return a.lerp(c, clampf((y - a.y) / maxf(c.y - a.y, 0.001), 0.0, 1.0))
	return pts[pts.size() - 1]


## Scots pines (heath): a tall, slightly crooked trunk, bare for most of its height, grey below and orange-red above,
## and a high, loose crown of needle pads at the ends of a few branches. Dead branch stubs on the lower trunk.
## The shape is drawn first, so the version for the distance has the same pads.
static func pine(seed_value: int, low: bool, material: Material) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := Builder.new()
	var brng := RandomNumberGenerator.new()
	brng.seed = seed_value * 31 + 7
	var h := rng.randf_range(14.0, 16.0)
	var lean := Vector3(rng.randf_range(-0.7, 0.7), 0.0, rng.randf_range(-0.7, 0.7))
	var wave := Vector3(rng.randf() * TAU, rng.randf_range(0.25, 0.4), rng.randf() * TAU)
	var pads := []
	var a0 := rng.randf() * TAU
	for i in 8:
		var t := float(i) / 7.0
		var a := a0 + i * 2.4 + rng.randf_range(-0.3, 0.3)
		pads.append([lerpf(h * 0.55, h * 0.9, t) + rng.randf_range(-0.3, 0.3), Vector3(cos(a), 0.0, sin(a)),
			rng.randf_range(2.2, 3.6) * lerpf(1.0, 0.45, t), rng.randf_range(0.4, 1.1), rng.randf_range(1.3, 1.9) * lerpf(1.0, 0.7, t)])
	var ys := [-0.5, 0.0, 0.3, 0.8]
	var rings := 3 if low else 7
	for k in rings:
		ys.append(lerpf(1.6, h * 0.94, float(k) / float(rings - 1)))
	var pts := []
	var radii := []
	for y in ys:
		var t := clampf((y + 0.5) / (h + 0.5), 0.0, 1.0)
		var p := Vector3(lean.x * t * t, y, lean.z * t * t)
		p += Vector3(sin(y * wave.y + wave.x), 0.0, sin(y * wave.y * 0.8 + wave.z)) * 0.22 * t
		pts.append(p)
		var flare := 1.0 + 0.45 * pow(1.0 - clampf(y, 0.0, 1.0), 3.0)
		radii.append(lerpf(0.36, 0.07, pow(t, 0.9)) * flare)
	b.bark(pts, radii, 5 if low else 7, PINE_BARK, 0.0, 0.3, brng, 0.2, 0.3, [], PINE_BARK_TOP, h * 0.3, h * 0.55)
	var crown_c := Vector3(lean.x, h * 0.78, lean.z)
	var crown_r := Vector3(4.2, 3.0, 4.2)
	# the version for the distance keeps all pads (with only every second one it looked thin and popped up when the
	# detailed model took over), each of two big clusters
	for i in pads.size():
		var pd: Array = pads[i]
		var start := _on_trunk(pts, pd[0])
		var end: Vector3 = start + (pd[1] as Vector3) * float(pd[2]) + Vector3(0.0, pd[3], 0.0)
		if not low:
			var mid_p: Vector3 = start.lerp(end, 0.5) + Vector3(0.0, rng.randf_range(-0.2, 0.25), 0.0)
			b.bark([start, mid_p, end], [0.1, 0.07, 0.035], 5, PINE_BARK_TOP, 0.3, 0.8, brng)
		var pad: float = pd[4]
		for k in (2 if low else 5):
			var off := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.3, 0.4), rng.randf_range(-1, 1)).limit_length(1.0)
			b.cluster(end + off * pad * 0.6, rng.randf_range(1.8, 2.3) * (1.75 if low else 1.0), rng, crown_c, crown_r, 2 if low else 3, [8])
	var top: Vector3 = pts[pts.size() - 1]
	for k in (1 if low else 3):
		var off := Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.2, 0.4), rng.randf_range(-0.5, 0.5))
		b.cluster(top + off, 1.6 * (1.5 if low else 1.0), rng, crown_c, crown_r, 2 if low else 3, [8])
	if not low:
		for k in 5:
			var s := _on_trunk(pts, rng.randf_range(2.0, h * 0.5))
			var a := rng.randf() * TAU
			var dir := Vector3(cos(a), -rng.randf_range(0.05, 0.3), sin(a)).normalized()
			b.bark([s, s + dir * rng.randf_range(0.35, 0.8)], [0.04, 0.015], 4, PINE_BARK, 0.1, 0.15, brng)
	return b.to_mesh(material)


## Junipers (heath): dense, dark columns of short needles, narrower at the foot and at the top; a second, shorter
## column stands close to the first.
static func juniper(seed_value: int, low: bool, material: Material) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := Builder.new()
	var columns := [[Vector3.ZERO, 3.4, 0.62], [Vector3(rng.randf_range(0.35, 0.5), 0.0, rng.randf_range(-0.2, 0.2)), 2.1, 0.5]]
	for col in columns:
		var base: Vector3 = col[0]
		var hh: float = col[1]
		var rad: float = col[2]
		var crown_c := base + Vector3(0.0, hh * 0.5, 0.0)
		var crown_r := Vector3(rad * 1.3, hh * 0.55, rad * 1.3)
		var levels := 2 if low else int(hh / 0.55)
		for i in levels:
			var t := (float(i) + 0.5) / float(levels)
			var y := hh * lerpf(0.12, 0.92, t)
			var r := rad * (0.55 + 0.45 * sin(PI * clampf(t * 1.1, 0.0, 1.0)))
			for k in (1 if low else 2):
				var a := rng.randf() * TAU
				var p := base + Vector3(cos(a) * r * 0.35, y, sin(a) * r * 0.35)
				b.cluster(p, r * (2.6 if low else 1.8), rng, crown_c, crown_r, 2 if low else 3, [9])
	return b.to_mesh(material)


## Mountain pines (Latschen, highland): crooked stems that creep along the ground and then bend upwards, with dense
## tufts of needles at their ends. Together they form a wide, low cushion.
static func mugo(seed_value: int, low: bool, material: Material) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := Builder.new()
	var brng := RandomNumberGenerator.new()
	brng.seed = seed_value * 31 + 7
	var crown_c := Vector3(0.0, 0.7, 0.0)
	var crown_r := Vector3(2.6, 1.3, 2.6)
	var stems := []
	var a0 := rng.randf() * TAU
	for i in 6:
		var a := a0 + TAU * i / 6.0 + rng.randf_range(-0.35, 0.35)
		stems.append([Vector3(cos(a), 0.0, sin(a)), rng.randf_range(0.7, 1.5), rng.randf_range(0.8, 1.7)])
	for st in stems:
		var dir: Vector3 = st[0]
		var creep: float = st[1]
		var rise: float = st[2]
		var p0 := Vector3(0.0, -0.15, 0.0)
		var p1 := dir * creep * 0.6 + Vector3(0.0, 0.12, 0.0)
		var p2 := dir * (creep + 0.25) + Vector3(0.0, rise * 0.45, 0.0)
		var p3 := dir * (creep + 0.45) + Vector3(0.0, rise, 0.0)
		if not low:
			b.bark([p0, p1, p2, p3], [0.1, 0.075, 0.05, 0.025], 5, MUGO_BARK, 0.0, 0.6, brng)
		for k in (1 if low else 2):
			var off := Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(-0.1, 0.15), rng.randf_range(-0.2, 0.2))
			b.cluster(p2.lerp(p3, 0.55 + 0.45 * k) + off, rng.randf_range(1.15, 1.45) * (1.4 if low else 1.0), rng, crown_c, crown_r,
				2 if low else 3, [9, 8])
	# tufts in the middle close the cushion
	for k in (1 if low else 2):
		var off := Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(0.6, 0.9), rng.randf_range(-0.3, 0.3))
		b.cluster(off, 1.4, rng, crown_c, crown_r, 2 if low else 3, [9])
	return b.to_mesh(material)


## Rounded rocks with moss on top. faceted: bare, angular rocks of fewer, flat faces like the carved trunks, grey
## with a little lichen on top (highland, river valley, the boulders of the heath).
static func rock(seed_value: int, material: Material, faceted := false) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.9
	var verts := ICO_VERTS.duplicate()
	for i in verts.size():
		verts[i] = verts[i].normalized()
	var faces := ICO_FACES.duplicate()
	for level in (1 if faceted else 2):
		var cache := {}
		var next := []
		for f in faces:
			var m := []
			for e in 3:
				var a: int = f[e]
				var c: int = f[(e + 1) % 3]
				var key := Vector2i(mini(a, c), maxi(a, c))
				if not cache.has(key):
					verts.append(((verts[a] + verts[c]) * 0.5).normalized())
					cache[key] = verts.size() - 1
				m.append(cache[key])
			next.append([f[0], m[0], m[2]])
			next.append([f[1], m[1], m[0]])
			next.append([f[2], m[2], m[1]])
			next.append([m[0], m[1], m[2]])
		faces = next
	var pos := []
	for p in verts:
		if faceted:
			var rf := 1.0 + noise.get_noise_3dv(p) * 0.4 + noise.get_noise_3dv(p * 2.3) * 0.12
			pos.append(Vector3(p.x * rf, p.y * rf * 0.7, p.z * rf * 0.8))
			continue
		var r := 1.0 + noise.get_noise_3dv(p) * 0.28 + noise.get_noise_3dv(p * 3.1) * 0.08
		pos.append(Vector3(p.x * r, p.y * r * 0.62, p.z * r * 0.85))
	if faceted:
		var fb := Builder.new()
		for f in faces:
			var pa: Vector3 = pos[f[0]]
			var pb: Vector3 = pos[f[1]]
			var pc: Vector3 = pos[f[2]]
			var fn := (pc - pa).cross(pb - pa).normalized()
			var centre := (pa + pb + pc) / 3.0
			if fn.dot(centre) < 0.0:
				fn = -fn
			var g := 0.27 + noise.get_noise_3dv(centre * 2.0) * 0.07
			var col := Color(g, g * 0.97, g * 0.92, 0.0).lerp(Color(0.24, 0.26, 0.15, 0.0), smoothstep(0.6, 0.95, fn.y) * 0.45)
			col.a = 0.0
			var ia := fb.vert(pa, fn, Vector3.RIGHT, col, Vector2.ZERO, 0.0)
			var ib := fb.vert(pb, fn, Vector3.RIGHT, col, Vector2.ZERO, 0.0)
			var ic := fb.vert(pc, fn, Vector3.RIGHT, col, Vector2.ZERO, 0.0)
			fb.tri(ia, ib, ic)
		return fb.to_mesh(material)
	var normals := []
	normals.resize(pos.size())
	normals.fill(Vector3.ZERO)
	for f in faces:
		var fn: Vector3 = (pos[f[2]] - pos[f[0]]).cross(pos[f[1]] - pos[f[0]])
		for k in 3:
			normals[f[k]] += fn
	var b := Builder.new()
	for i in pos.size():
		var nn: Vector3 = normals[i].normalized()
		if nn.dot(pos[i]) < 0.0:
			nn = -nn
		var g := 0.5 + noise.get_noise_3dv(pos[i] * 2.0) * 0.12
		var col := Color(g, g * 0.99, g * 0.95, 0.0).lerp(Color(0.33, 0.42, 0.17, 0.0), smoothstep(0.45, 0.85, nn.y) * 0.85)
		col.a = 0.0
		b.vert(pos[i], nn, Vector3.RIGHT, col, Vector2.ZERO, 0.0)
	for f in faces:
		b.tri(f[0], f[1], f[2])
	return b.to_mesh(material)


## Fallen trunks beside the path, lying along +x (5 m long, the foot at -x) on the ground at y = 0: carved bark like the
## standing trees, moss on the upper side, the broken wood of the foot as a disc, and two branch stubs.
static func fallen_trunk(seed_value: int, low: bool, material: Material) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var brng := RandomNumberGenerator.new()
	brng.seed = seed_value * 31 + 7
	var b := Builder.new()
	var length := 5.0
	var r0 := 0.3
	var bend := rng.randf_range(-0.25, 0.25)
	var steps := 4 if low else 7
	var pts := []
	var radii := []
	for i in steps + 1:
		var t := float(i) / float(steps)
		var r := r0 * lerpf(1.0, 0.55, t) * (1.0 + 0.3 * pow(1.0 - t, 6.0))
		pts.append(Vector3(lerpf(-length * 0.5, length * 0.5, t), r * 0.85, bend * sin(PI * t)))
		radii.append(r)
	var first := b.v.size()
	b.bark(pts, radii, 5 if low else 8, LOG_BARK, 0.0, 0.0, brng, 0.12)
	# moss on the upper side
	for i in range(first, b.v.size()):
		var c: Color = b.c[i]
		b.c[i] = Color(c.r, c.g, c.b, 0.0).lerp(LOG_MOSS, smoothstep(0.3, 0.9, b.n[i].y) * 0.4)
	# the foot: a disc of wood
	var foot: Vector3 = pts[0]
	var fr: float = radii[0] * 0.86
	var centre := b.vert(foot, Vector3.LEFT, Vector3.UP, LOG_WOOD, Vector2.ZERO, 0.0)
	var ring := []
	for k in 8:
		var a := TAU * k / 8.0
		ring.append(b.vert(foot + Vector3(0.0, cos(a), sin(a)) * fr, Vector3.LEFT, Vector3.UP, LOG_WOOD * 0.8, Vector2.ZERO, 0.0))
	for k in 8:
		b.tri(centre, ring[k], ring[(k + 1) % 8])
	if not low:
		for k in 2:
			var p: Vector3 = pts[2 + k * 3]
			var dir := Vector3(rng.randf_range(-0.3, 0.3), 0.7, (1.0 if k == 0 else -1.0) * 0.6).normalized()
			b.bark([p, p + dir * rng.randf_range(0.35, 0.6)], [0.07, 0.025], 4, LOG_BARK, 0.0, 0.0, brng)
	return b.to_mesh(material)


## Roots that cross a path, about 4.6 m across it (along x), on the ground at y = 0: a main root and two thinner side
## roots that branch off. Each one winds a little and shows above the ground in low humps between which it sinks in; at
## its ends it dives into the ground. Carved in flat faces like the trunks; the humps are worn lighter on top by hooves,
## wheels and feet. They are drawn only near the rider, so there is no simpler version for the distance.
static func roots(seed_value: int, material: Material) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var brng := RandomNumberGenerator.new()
	brng.seed = seed_value * 31 + 5
	var b := Builder.new()
	var main := _root_line(b, rng, brng, Vector3(-2.3, 0.0, rng.randf_range(-0.2, 0.2)),
		Vector3(1.0, 0.0, rng.randf_range(-0.25, 0.25)).normalized(), 4.6, 0.14, 16, 8, true)
	# a long side root from the thick end and a short one near the thin end, to the other side
	var sign := 1.0 if rng.randf() < 0.5 else -1.0
	var side_a: Vector3 = main[4]
	var side_b: Vector3 = main[11]
	_root_line(b, rng, brng, Vector3(side_a.x, 0.0, side_a.z), Vector3(1.0, 0.0, rng.randf_range(0.5, 0.9) * sign).normalized(), 1.9, 0.07, 8, 6, false)
	_root_line(b, rng, brng, Vector3(side_b.x, 0.0, side_b.z), Vector3(1.0, 0.0, -rng.randf_range(0.4, 0.8) * sign).normalized(), 1.2, 0.05, 5, 5, false)
	for i in b.v.size():
		var c: Color = b.c[i]
		b.c[i] = Color(c.r, c.g, c.b, 0.0).lerp(ROOT_WORN, smoothstep(0.55, 0.95, b.n[i].y) * 0.5)
	return b.to_mesh(material)


## One root from start in the direction dir, winding a little, r0 thick at the start and thinner towards the end. It
## shows above the ground in humps and dives in at its end, and with deep_start also at its start. It dives a good bit
## deeper than needed there, so no cut end shows where the ground falls away a little. Returns its points.
static func _root_line(b: Builder, rng: RandomNumberGenerator, brng: RandomNumberGenerator, start: Vector3, dir: Vector3,
		length: float, r0: float, steps: int, sides: int, deep_start: bool) -> Array:
	var pts := []
	var radii := []
	var p := start
	var d := dir
	var phase := rng.randf() * TAU
	var waves := rng.randf_range(7.0, 11.0)
	for i in steps + 1:
		var t := float(i) / float(steps)
		var r := lerpf(r0, r0 * 0.45, t) * (1.0 + 0.22 * sin(t * 13.0 + phase))
		# how much of it comes out of the ground (0: under it, 1: three quarters above it): humps, and between them it
		# sinks into the ground
		var show := clampf(0.7 + 0.55 * sin(t * waves + phase), 0.0, 1.0) * smoothstep(0.0, 0.1, t) * (1.0 - smoothstep(0.82, 1.0, t))
		var dive := smoothstep(0.85, 1.0, t)
		if deep_start:
			dive = maxf(dive, 1.0 - smoothstep(0.0, 0.12, t))
		pts.append(Vector3(p.x, -r * (1.2 - 1.7 * show) - 0.15 * dive, p.z))
		radii.append(r)
		# wind a little, but keep the way across
		d = (d.rotated(Vector3.UP, rng.randf_range(-0.45, 0.45)) + dir * 0.6).normalized()
		p += d * length / float(steps)
	b.bark(pts, radii, sides, ROOT_BARK, 0.0, 0.0, brng, 0.12)
	return pts


## A pebble for the paths, 1 m across here and scaled down when it is placed. Only its top shows above the ground, so
## it is just a low dome: a ring of 7 uneven corners just below the ground and a top (7 faces). The normals lean
## outwards, so it is lit like a rounded stone. COLOR holds only its shade; World gives each pebble its colour (see
## shaders/pebble.gdshader). Each shape number gives a stone of its own.
static func pebble(shape: int, material: Material) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 500 + shape
	var b := Builder.new()
	var sides := 7
	var top := b.vert(Vector3(rng.randf_range(-0.08, 0.08), 0.3, rng.randf_range(-0.08, 0.08)), Vector3.UP, Vector3.RIGHT,
		Color(1.0, 1.0, 1.0, 0.0), Vector2.ZERO, 0.0)
	var ring := []
	for k in sides:
		var a := TAU * (k + rng.randf_range(-0.25, 0.25)) / sides
		var r := 0.5 * rng.randf_range(0.95, 1.25)
		var shade := rng.randf_range(0.8, 1.0)
		ring.append(b.vert(Vector3(cos(a) * r, -0.05, sin(a) * r * 0.85), Vector3(cos(a), 0.5, sin(a)).normalized(),
			Vector3.RIGHT, Color(shade, shade, shade, 0.0), Vector2.ZERO, 0.0))
	# clockwise seen from above: the front faces for Godot, so the shader can skip the back faces
	for k in sides:
		b.tri(top, ring[k], ring[(k + 1) % sides])
	return b.to_mesh(material)
