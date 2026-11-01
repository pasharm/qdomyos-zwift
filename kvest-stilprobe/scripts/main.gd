extends Node3D
## Kvest style test: an endless ride through the landscapes of Kvest (Laubland, Heide, Flusstal, Hochland) in its
## painted style. The speed comes from Kvestrun (or QZ) on the same tablet; without them it rides at a demo speed.
##
## Previews on a computer (command line, after "--"):
##   --capture <folder> --at 0,400,900 [--light abend] [--quality hoch]   saves screenshots
##   --land laub|heide|fluss|hoch                                          only this landscape (default: they take turns)
##   --demo <km/h> --start <metres>                                        for recordings with --write-movie
##   --nachbau baum|baum-0107|baum-weit|wald|vielfalt|ferne [--weg b|b-eiche|eiche|eiche-toon] [--jahreszeit fruehling|sommer|herbst]      the reconstruction lab (docs/nachbau-baum.md)
##   --look crown=1.8,leaf_glow=0.8                                        single values of the light mood (numbers only)

const SHIFT := 1024.0
## gravel_range: up to which distance the biggest pebbles on the path are drawn; smaller ones less far (0: none).
const LEVELS := [
	{"name": "Hoch", "density": 1.0, "fade": 52.0, "ahead": 528.0, "side": 264.0, "tree_lod": 150.0, "shadows": true, "scale": 0.85, "msaa": Viewport.MSAA_2X, "pollen": true, "fog": 0.0019, "gravel_range": 46.0},
	{"name": "Mittel", "density": 0.6, "fade": 44.0, "ahead": 432.0, "side": 216.0, "tree_lod": 130.0, "shadows": true, "scale": 0.75, "msaa": Viewport.MSAA_2X, "pollen": true, "fog": 0.0024, "gravel_range": 34.0},
	{"name": "Niedrig", "density": 0.35, "fade": 34.0, "ahead": 336.0, "side": 168.0, "tree_lod": 95.0, "shadows": false, "scale": 0.65, "msaa": Viewport.MSAA_DISABLED, "pollen": false, "fog": 0.0034, "gravel_range": 0.0},
]
## Names for --land, in the order of Land.LAUB .. Land.HOCH
const LAND_ARGS := ["laub", "heide", "fluss", "hoch"]
## Ground colours per landscape: Laubland (dark earth), Heide (light sand), Flusstal (gravel), Hochland (rock and scree).
## See shaders/terrain.gdshader. grass_a .. grass_c are the colours of the grass clumps seen from afar (without flowers
## and heather), measured in renders of the clumps against the bare ground.
const GROUND := {
	"grass_a": [Color(0.44, 0.56, 0.11), Color(0.38, 0.39, 0.14), Color(0.44, 0.55, 0.14), Color(0.38, 0.41, 0.12)],
	"grass_b": [Color(0.67, 0.71, 0.16), Color(0.50, 0.47, 0.18), Color(0.66, 0.69, 0.18), Color(0.49, 0.49, 0.17)],
	"grass_c": [Color(0.86, 0.76, 0.26), Color(0.63, 0.56, 0.27), Color(0.84, 0.74, 0.26), Color(0.61, 0.56, 0.25)],
	"under": [Color(0.25, 0.37, 0.09), Color(0.33, 0.30, 0.16), Color(0.22, 0.35, 0.10), Color(0.30, 0.33, 0.17)],
	"bare_color": [Color(0.36, 0.28, 0.19), Color(0.76, 0.67, 0.49), Color(0.55, 0.53, 0.48), Color(0.5, 0.48, 0.44)],
	"path_color": [Color(0.46, 0.36, 0.25), Color(0.76, 0.67, 0.50), Color(0.58, 0.55, 0.49), Color(0.52, 0.47, 0.40)],
	"path_rim": [Color(0.31, 0.24, 0.16), Color(0.58, 0.50, 0.36), Color(0.42, 0.40, 0.35), Color(0.38, 0.34, 0.28)],
	"bed_color": [Color(0.58, 0.55, 0.47), Color(0.72, 0.65, 0.50), Color(0.60, 0.58, 0.52), Color(0.52, 0.51, 0.47)],
	"stone_color": [Color(0.56, 0.54, 0.50), Color(0.84, 0.80, 0.70), Color(0.66, 0.64, 0.60), Color(0.60, 0.58, 0.55)],
	"wood_floor": [Color(0.27, 0.28, 0.12), Color(0.38, 0.34, 0.19), Color(0.25, 0.26, 0.13), Color(0.30, 0.31, 0.18)],
}
## Height of the far hills and mountains per landscape: low over the heath, high around the valley and the highland.
const BACKDROP_SCALE := [1.0, 0.6, 1.45, 1.8]
## The light moods. "tag" and "abend" are the moods of the ride; "tag_vorher" and "abend_vorher" are the moods before the
## round on light and colour of 30 October (compare with the button in the light panel, see Hud).
## sun_rot, sun_color, sun: direction, colour and energy of the sun; zenith .. sun_glow: the sky (sky.gdshader);
## fog_color and scatter: colour of the haze and how much it glows towards the sun; haze: factor on the fog density of
## the quality level; ambient: light from the sky in the shade (it grows with sky_energy, the sky lights the shade);
## shadow: how dark the shadows are (1: the sun is fully gone); exposure, saturation, contrast and tonemap ("filmic" or
## "agx"): the picture as a whole; sky_energy: brightness of the sky, so it stays bright when the exposure goes down;
## glow: the glow around bright light; foot: how dark the grass is at its foot near the rider; ground: how dark the
## ground between the clumps is near the rider; crown: how much darker a crown gets towards its inside (exponent on the
## shade of the leaf cards, 1: as built in kit.gd); leaf_glow: how much sun shines through the leaves from behind;
## leaf_wrap: how far the light wraps around a crown (low: a sunlit and a shaded side).
## The values of tag and abend were set against stills of the Meadowfell trailer (vidboard), see docs/landschaften.md.
const LOOKS := {
	"tag": {
		"sun_rot": Vector3(-38.0, 158.0, 0.0), "sun_color": Color(1.0, 0.88, 0.68), "sun": 3.2,
		"zenith": Color(0.36, 0.55, 0.86), "horizon": Color(0.90, 0.89, 0.86), "cloud_lit": Color(1.0, 0.98, 0.95),
		"cloud_shade": Color(0.64, 0.70, 0.80), "sun_glow": 0.35, "fog_color": Color(0.80, 0.84, 0.90), "scatter": 0.35,
		"ambient": 0.15, "glow": 0.6, "shadow": 1.0, "saturation": 1.12, "contrast": 1.2, "tonemap": "filmic",
		"exposure": 0.6, "sky_energy": 1.6, "haze": 1.1,
		"foot": 0.25, "ground": 0.5, "crown": 2.5, "leaf_glow": 0.25, "leaf_wrap": 0.45,
	},
	"abend": {
		"sun_rot": Vector3(-11.0, 163.0, 0.0), "sun_color": Color(1.0, 0.70, 0.42), "sun": 3.6,
		"zenith": Color(0.40, 0.53, 0.76), "horizon": Color(1.0, 0.85, 0.64), "cloud_lit": Color(1.0, 0.88, 0.70),
		"cloud_shade": Color(0.70, 0.64, 0.68), "sun_glow": 0.75, "fog_color": Color(0.98, 0.80, 0.60), "scatter": 0.6,
		"ambient": 0.22, "glow": 1.1, "shadow": 1.0, "saturation": 1.0, "contrast": 1.15, "tonemap": "filmic",
		"exposure": 0.65, "sky_energy": 1.5, "haze": 1.1,
		"foot": 0.25, "ground": 0.5, "crown": 2.5, "leaf_glow": 0.25, "leaf_wrap": 0.45,
	},
	"tag_vorher": {
		"sun_rot": Vector3(-38.0, 158.0, 0.0), "sun_color": Color(1.0, 0.95, 0.86), "sun": 1.7,
		"zenith": Color(0.30, 0.52, 0.88), "horizon": Color(0.80, 0.87, 0.93), "cloud_lit": Color(1.0, 0.98, 0.95),
		"cloud_shade": Color(0.64, 0.70, 0.80), "sun_glow": 0.25, "fog_color": Color(0.74, 0.82, 0.88), "scatter": 0.15,
		"ambient": 0.82, "glow": 0.6, "shadow": 0.78, "saturation": 1.15, "contrast": 1.08, "tonemap": "filmic",
		"exposure": 1.0, "sky_energy": 1.0, "haze": 1.0,
		"foot": 0.8, "ground": 1.0, "crown": 1.0, "leaf_glow": 0.32, "leaf_wrap": 0.85,
	},
	"abend_vorher": {
		"sun_rot": Vector3(-11.0, 163.0, 0.0), "sun_color": Color(1.0, 0.72, 0.45), "sun": 1.75,
		"zenith": Color(0.40, 0.53, 0.76), "horizon": Color(1.0, 0.85, 0.64), "cloud_lit": Color(1.0, 0.88, 0.70),
		"cloud_shade": Color(0.70, 0.64, 0.68), "sun_glow": 0.55, "fog_color": Color(0.96, 0.80, 0.62), "scatter": 0.45,
		"ambient": 0.7, "glow": 0.95, "shadow": 0.78, "saturation": 1.15, "contrast": 1.08, "tonemap": "filmic",
		"exposure": 1.0, "sky_energy": 1.0, "haze": 1.0,
		"foot": 0.8, "ground": 1.0, "crown": 1.0, "leaf_glow": 0.32, "leaf_wrap": 0.85,
	},
	# the reconstruction lab: the sun as in the ride by day (docs/entscheidungen-look.md), warm haze as in the Meadowfell
	# trailer at 01:13
	"nachbau": {
		"sun_rot": Vector3(-38.0, 158.0, 0.0), "sun_color": Color(1.0, 0.86, 0.62), "sun": 2.6,
		"zenith": Color(0.36, 0.52, 0.80), "horizon": Color(0.94, 0.90, 0.80), "cloud_lit": Color(1.0, 0.97, 0.90),
		"cloud_shade": Color(0.64, 0.68, 0.76), "sun_glow": 0.6, "fog_color": Color(0.92, 0.88, 0.78), "scatter": 0.55,
		"ambient": 0.15, "glow": 0.6, "shadow": 1.0, "saturation": 1.12, "contrast": 1.2, "tonemap": "filmic",
		"exposure": 0.6, "sky_energy": 1.6, "haze": 1.4,
		"foot": 0.25, "ground": 0.5, "crown": 0.8, "leaf_glow": 1.2, "leaf_wrap": 0.8, "self_shadow": 1.0,
		"top_light": -0.3,
	},
}
## The leaf tint of Baum A: white, so Baum A shows the colours of data/laubfarben.json as they are; the other trees of the
## lab shift them by their seed (_laub_tint). a: the phase of the wind.
const NACHBAU_TINT := Color(1.0, 1.0, 1.0, 0.3)
## The light on the leaves of Baum A (shaders/nature_toon.gdshader): where the steps of the sun lie (edge and edge_mid,
## N·L), how much of its own colour the leaf picture keeps (sat), from where in its mass a card gets the light from
## above (top_from), how soft the steps are (soft, in N·L), how much the leaves' own shadows take from the light on top of
## a mass (top_shadow); from where to where a crown turns into the distance (far_from, far_to: no more
## shadows of its own, the normal of the whole crown, one even shade far_shade); from how much of its face the camera
## sees a card of Weg B begins to thin out and from where it is whole (kante_von, kante_bis). The colours of the three steps come from
## data/laubfarben.json, by kind and season.
const NACHBAU_TOON := {"edge": 0.1, "edge_mid": -0.35, "sat": 0.65, "top_from": 0.45, "soft": 0.1, "top_shadow": 0.33, "far_from": 30.0, "far_to": 40.0, "far_shade": 0.8,
	"kante_von": 0.2, "kante_bis": 0.6}
## The haze of the lab: none up to begin metres (so Baum A stays clear, 18 m away), growing to density at end metres,
## so the trees behind stand light in the haze as in the still (depth fog instead of the exponential fog of the ride).
const NACHBAU_FOG := {"begin": 22.0, "end": 110.0, "density": 0.7}
## Weg B in the lab: the leaves shade themselves only a little near by (the oak of "Toon Fantasy Nature" has no shadow of
## its own in its leaves), on top of "nachbau".
const NACHBAU_B_LOOK := {"self_shadow": 0.3}
## Seeds for the view "vielfalt": six trees side by side, each form of crown once (round on two trunks, leaning
## on a leaning trunk, Baum A, two crowns - rare, about one tree in twenty - on a twisted trunk, broad, a dome on a straight
## trunk).
const NACHBAU_SEEDS := [28, 21, 7, 46, 49, 16]
## The button "Labor" (on the tablet there are no arguments): its views in turn with their names. The view chosen and the
## quality are kept as meta data of the engine, so they survive building the scene anew.
const LAB_VIEWS := ["", "wald", "baum"]
const LAB_NAMES := {"": "aus", "wald": "Wäldchen", "baum": "Baum A", "baum-0107": "Baum A (01:07)", "baum-weit": "Baum A weit",
	"vielfalt": "Vielfalt", "ferne": "Ferne"}
const LAB_META := "kvest_labor"
const QUALITY_META := "kvest_qualitaet"
## The reconstruction lab: seed of Baum A and where its crown leans (x, z: to the left and a little away from the camera,
## as in the still; leaning towards the camera the crown hangs above the picture), and the trees in the haze behind it
## ([x, z, turn, seed]).
const NACHBAU_SEED := 7
const NACHBAU_LEAN := Vector2(-1.0, -0.25)
const NACHBAU_BACK := [[7.0, -42.0, 1.1, 11], [15.0, -55.0, 2.3, 21], [24.0, -38.0, 0.4, 33], [-1.0, -70.0, 3.0, 48],
	[33.0, -75.0, 1.7, 52], [44.0, -52.0, 5.2, 11]]
## A finished tree in the lab for comparison (--weg eiche): the oak TFF_Oak_Tree_01A from "Toon Fantasy Nature" by SICS
## Games, bought by the user in the Unity Asset Store. It must never reach the public repository: assets_gekauft/ is left
## out by .gitignore, and the lab loads the oak only if it is there (design/welt/nachbau/quellen.md).
const NACHBAU_EICHE := "res://assets_gekauft/toon_fantasy_nature/"

var world: World
var rider := Rider.new()
var link := Link.new()
var cam: Camera3D
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ShaderMaterial
var hud: Hud
var backdrop: Node3D
var pollen: GPUParticles3D
var mats := {}

var quality := "auto"
var level := 0
var light := "tag"
## the current light mood (a copy from LOOKS, changed by the light panel) and whether the mood before the round on
## light and colour is shown
var look := {}
var look_vorher := false
var land := -1
var demo_kmh := 20.0
var _gfx := ""

var _loading := true
var _since_ready := 0.0
var _fps_time := 0.0
var _fps_frames := 0
var _fps := 0.0
var _slow_windows := 0
var _hud_time := 0.0

var _capture_dir := ""
var _capture_at: Array = []
var _capture_i := 0
var _capture_wait := -1
var _movie := false
var _gallery := ""
var _nachbau := ""
## the way Baum A is built in the lab: "b" (Weg B, Kit.hero_b with data/baumarten.json), "b-eiche" (the same with the
## leaf picture of the oak, a test only, NACHBAU_EICHE) or "eiche" / "eiche-toon" (a finished tree for comparison,
## NACHBAU_EICHE)
var _weg := "b"
var _no_hud := false
## the season of the leaves in the lab (data/laubfarben.json): fruehling, sommer or herbst
var _jahreszeit := "sommer"
## the colours of the leaves of Baum A by season, and how they vary (data/laubfarben.json)
var _laub := {}
## the build of the trees of Weg B by kind (data/baumarten.json)
var _arten := {}
## NACHBAU_TOON with the values given by --look
var _toon := {}
## what the lab shows, for the overlay (trees and triangles)
var _lab_info := ""
var _look_args := {}


func _ready() -> void:
	Land.init()
	_read_args()
	Land.mode = land
	_make_materials()
	_make_environment()
	cam = Camera3D.new()
	cam.fov = 66.0
	cam.near = 0.1
	cam.far = 1700.0
	add_child(cam)
	cam.current = true
	world = World.new()
	add_child(world)
	world.setup(mats)
	_make_backdrop()
	_make_pollen()
	hud = Hud.new()
	add_child(hud)
	hud.quality_pressed.connect(_on_quality)
	hud.light_pressed.connect(_on_light)
	hud.land_pressed.connect(_on_land)
	hud.lab_pressed.connect(_on_lab)
	hud.demo_step.connect(func(d): demo_kmh = clampf(demo_kmh + d, 4.0, 60.0))
	hud.look_changed.connect(_on_look_changed)
	hud.look_compare.connect(_on_look_compare)
	hud.look_reset.connect(_apply_light)
	hud.look_tonemap.connect(_on_look_tonemap)
	hud.look_copy.connect(_copy_look)
	var drivers := {"vulkan": "Vulkan", "opengl3": "OpenGL", "opengl3_es": "OpenGL ES"}
	var driver := RenderingServer.get_current_rendering_driver_name()
	_gfx = "%s · %s" % [drivers.get(driver, driver), RenderingServer.get_video_adapter_name()]
	hud.visible = not _no_hud
	_apply_level(0 if quality == "auto" else ["hoch", "mittel", "niedrig"].find(quality))
	_apply_light()
	if _gallery != "":
		_make_gallery()
		return
	if _nachbau != "":
		_make_nachbau()
		hud.show_loading(false)
		_update_hud()
		return
	_shift_to(rider.u)
	rider.place(cam, world.origin_u, 0.0, true)
	world.update(rider.u, Land.path_x(rider.u), 0)
	hud.show_loading(_capture_dir == "")


## All plants on a plain meadow (previews only): --gallery sommer|herbst
## Back row: the trees. Front row: bush, juniper, mountain pine, two rocks, heather, tussocks and a fallen trunk, in
## front of them roots.
func _make_gallery() -> void:
	hud.visible = false
	backdrop.visible = false
	pollen.visible = false
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.3, 0.42, 0.12)
	ground.material_override = gm
	add_child(ground)
	var back := [Kit.BEECH, Kit.BIRCH, Kit.OAK, Kit.MAPLE, Kit.WILLOW, Kit.ROWAN, Kit.PINE, Kit.SPRUCE, Kit.FIR]
	for i in back.size():
		_gallery_plant(back[i], Vector3((i - 4.0) * 10.0, 0.0, 0.0))
	var front := [Kit.BUSH, Kit.JUNIPER, Kit.MUGO, Kit.ROCK_A, Kit.ROCK_C]
	for i in front.size():
		_gallery_plant(front[i], Vector3((i - 3.5) * 6.0, 0.0, 16.0))
	_gallery_plant(Kit.LOG, Vector3(21.0, 0.0, 16.0))
	_gallery_plant(Kit.ROOT, Vector3(4.0, 0.0, 28.0))
	# heather (6) and tussocks (7) as small patches of grass clumps
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = world.grass_mesh
	mm.instance_count = 40
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for k in 40:
		var variant := 6 if k < 20 else 7
		var p := Vector3((9.0 if variant == 6 else 15.0) + rng.randf_range(-1.6, 1.6), 0.0, 16.0 + rng.randf_range(-1.6, 1.6))
		mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.1)), p))
		mm.set_instance_custom_data(k, Color(variant, 1.0, rng.randf(), 0.0 if variant == 6 else 0.4))
	var grass := MultiMeshInstance3D.new()
	grass.multimesh = mm
	add_child(grass)
	cam.global_transform = Transform3D(Basis.looking_at(Vector3(0, -0.06, -1).normalized(), Vector3.UP), Vector3(0, 7.0, 46))
	cam.fov = 60.0
	_capture_at = [0.0]


## The reconstruction lab (previews on a computer): --nachbau baum
## Baum A from the Meadowfell trailer with the camera and the light of the still at 01:13 (design/welt/nachbau): the big
## broadleaf tree on the left, behind it more of its kind in the haze, over grass (docs/nachbau-baum.md). Built after
## Weg B (Kit.hero_b), its leaves from an atlas of their own (textures/leaves_b.png) in a material of their own
## (shaders/nature_toon.gdshader).
func _make_nachbau() -> void:
	pollen.visible = false
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1200, 1200)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = GROUND["under"][Land.LAUB]
	ground.material_override = gm
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)
	_nachbau_grass()
	var mat := _shader_mat("res://shaders/nature_toon.gdshader")
	# the values of NACHBAU_TOON can be tried with --look (e.g. --look sat=0.5,soft=0.05)
	_toon = NACHBAU_TOON.duplicate()
	for k in _look_args:
		if _toon.has(k):
			_toon[k] = _look_args[k]
	mat.set_shader_parameter("leaf_tex", load("res://textures/leaves_b.png"))
	mat.set_shader_parameter("leaf_normal", load("res://textures/leaves_b_n.png"))
	if _weg == "b-eiche":
		# the diagnosis: the crown of Weg B with the leaf picture of the oak (bought; assets_gekauft only, never in the fork)
		mat.set_shader_parameter("leaf_tex", load(NACHBAU_EICHE + "test_atlas_eiche.png"))
	# fixed cards with real shadows from leaf to leaf: the leaves move away from the sun only as on the other trees
	mat.set_shader_parameter("leaf_push", 0.35)
	# cards seen almost from their edge show as streaks at the rim of the crown: they thin out
	mat.set_shader_parameter("edge_fade", 1.0)
	mat.set_shader_parameter("edge_fade_from", _toon["kante_von"])
	mat.set_shader_parameter("edge_fade_to", _toon["kante_bis"])
	# the three steps of the light in the colours of the season: yellow green on top, a full green in the middle, a deep
	# green in the shade (data/laubfarben.json)
	_laub = JSON.parse_string(FileAccess.get_file_as_string("res://data/laubfarben.json"))["baum_a"]
	var farben: Dictionary = _laub[_jahreszeit]
	for k in [["toon_light", "licht"], ["toon_mid", "mitte"], ["toon_dark", "schatten"]]:
		var c: Array = farben[k[1]]
		mat.set_shader_parameter(k[0], Color(c[0], c[1], c[2]))
	var vary: Dictionary = _laub["variation"]
	mat.set_shader_parameter("tuft_cell", vary["bueschel_raster"])
	mat.set_shader_parameter("tuft_light", vary["bueschel_helligkeit"])
	mat.set_shader_parameter("tuft_hue", vary["bueschel_farbton"])
	mat.set_shader_parameter("toon_edge", _toon["edge"])
	mat.set_shader_parameter("toon_edge_mid", _toon["edge_mid"])
	# how much colour the leaf picture keeps: little, so the three steps give the colours
	mat.set_shader_parameter("toon_sat", _toon["sat"])
	mat.set_shader_parameter("toon_top_from", _toon["top_from"])
	mat.set_shader_parameter("toon_soft", _toon["soft"])
	mat.set_shader_parameter("toon_top_shadow", _toon["top_shadow"])
	# from 30 to 40 m a crown turns into one calm mass (docs/entscheidungen-look.md, Toon-Look in der Ferne)
	for k in ["far_from", "far_to", "far_shade"]:
		mat.set_shader_parameter(k, _toon[k])
	mats["nature_a"] = mat
	_apply_look()
	var tint := NACHBAU_TINT
	var q := _weg.begins_with("eiche")
	var high: Mesh
	if q:
		high = _eiche_mesh(_weg == "eiche-toon")
	else:
		high = _nachbau_mesh(NACHBAU_SEED, false)
		var low := _nachbau_mesh(NACHBAU_SEED, true)
		print("Baum A: ", _tris(high), " Dreiecke, fern ", _tris(low))
		_lab_info = "Baum A: %d Dreiecke, fern %d" % [_tris(high), _tris(low)]
	# the camera of the still at 01:13; "baum-0107" that of 01:07, "baum-weit" steps back to show the whole of Baum A,
	# "wald" looks into the grove, "vielfalt" shows trees of other seeds side by side, "ferne" trees like Baum A and oaks
	# at 30, 60 and 100 m
	var eye := Vector3(0.0, 0.9, 0.0)
	var ahead := Vector3(0.0, 0.0, -1.0)
	if _nachbau == "ferne":
		# each pair side by side at its distance, the pairs spread across the picture so none hides another; Baum A at
		# 100 m in its model for the distance, as in the ride. The oaks only if they are there (bought, NACHBAU_EICHE).
		eye = Vector3(0.0, 1.7, 0.0)
		ahead = Vector3(0.0, 0.05, -1.0)
		var oak: Mesh = high if q else (_eiche_mesh(false) if ResourceLoader.exists(NACHBAU_EICHE + "TFF_Oak_Tree_01A.fbx") else null)
		var seeds := [21, 33, 7]
		for i in 3:
			var dist: float = [30.0, 60.0, 100.0][i]
			var at: Array = [[-35.0, -14.0], [5.0, 17.0], [30.0, 38.0]][i]
			var a := deg_to_rad(at[0])
			_nachbau_tree(_nachbau_mesh(seeds[i], dist > 60.0), Vector3(sin(a), 0.0, -cos(a)) * dist, i * 2.1, _laub_tint(seeds[i]))
			if oak != null:
				var b := deg_to_rad(at[1])
				_nachbau_tree(oak, Vector3(sin(b), 0.0, -cos(b)) * dist, i * 1.7, tint)
	elif _nachbau == "wald":
		eye = Vector3(0.0, 1.7, 12.0)
		ahead = Vector3(0.0, -0.06, -1.0)
		_nachbau_grove(high)
		_lab_info = "30 Bäume wie Baum A, je %d Dreiecke" % _tris(high)
	elif _nachbau == "vielfalt":
		eye = Vector3(0.0, 3.0, 38.0)
		ahead = Vector3(0.0, 6.0, -30.0) - eye
		# six trees, the camera near enough that they stand clear of the haze
		eye = Vector3(0.0, 4.0, 30.0)
		ahead = Vector3(0.0, 5.0, -30.0) - eye
		var seeds: Array = NACHBAU_SEEDS
		var gap := 24.0
		for i in seeds.size():
			var mesh: Mesh = high if q else _nachbau_mesh(seeds[i], false)
			_nachbau_tree(mesh, Vector3((i - (seeds.size() - 1) * 0.5) * gap, 0.0, -30.0), i * 1.3 if q else 0.0, _laub_tint(seeds[i]))
	elif q:
		# the oak as it comes, where Baum A stands; the trees behind it are oaks too, each turned its own way
		_nachbau_tree(high, Vector3(-9.0, 0.0, -15.5), 0.0, tint)
		for t in NACHBAU_BACK:
			_nachbau_tree(high, Vector3(t[0], 0.0, t[1]), t[2], tint)
	else:
		# turn Baum A so its crown leans as in the still: a direction at angle a in the tree lies at a - turn in the world
		var turn := Kit.hero_lean(NACHBAU_SEED) - atan2(NACHBAU_LEAN.y, NACHBAU_LEAN.x)
		_nachbau_tree(high, Vector3(-9.0, 0.0, -15.5), turn, tint)
		for i in NACHBAU_BACK.size():
			var t: Array = NACHBAU_BACK[i]
			var pos := Vector3(t[0], 0.0, t[1])
			_nachbau_tree(_nachbau_mesh(t[3], pos.length() > 60.0), pos, t[2], _laub_tint(int(t[3]) * 7 + i))
	if _nachbau == "baum-weit":
		eye = Vector3(-4.0, 1.6, 16.0)
		ahead = Vector3(-9.0, 7.0, -15.5) - eye
	elif _nachbau == "baum-0107":
		# the camera of the still at 01:07: Baum A 14 m away, its trunk 22 degrees to the left, looking a little down
		eye = Vector3(-3.8, 1.1, -2.5)
		ahead = Vector3(0.0, -0.047, -1.0)
	cam.global_transform = Transform3D(Basis.looking_at(ahead.normalized(), Vector3.UP), eye)
	cam.fov = 60.0
	backdrop.global_position = Vector3(eye.x, -8.0, eye.z)
	mats["nature"].set_shader_parameter("eye", eye)
	mat.set_shader_parameter("eye", eye)
	_capture_at = [0.0]


## The triangles of a mesh, all surfaces together.
func _tris(mesh: Mesh) -> int:
	var n := 0
	for i in mesh.get_surface_count():
		n += mesh.surface_get_array_index_len(i) / 3
	return n


## A tree of the lab after Weg B (Kit.hero_b, data/baumarten.json).
func _nachbau_mesh(seed_value: int, low: bool) -> ArrayMesh:
	if _arten.is_empty():
		_arten = JSON.parse_string(FileAccess.get_file_as_string("res://data/baumarten.json"))
	# Baum A itself is the dome of the target picture on a gnarled, twisted trunk; the other trees take their forms from
	# the seed
	var a := seed_value == NACHBAU_SEED
	var mesh := Kit.hero_b(seed_value, low, mats["nature_a"], _arten["baum_a"], "kuppel" if a else "", "gedreht" if a else "")
	if not low:
		# the budget for the tablet: at most 3000 triangles for a tree near by
		print("Krone %d: %d Dreiecke" % [seed_value, mesh.surface_get_array_index_len(0) / 3])
	return mesh


## The oak for comparison (NACHBAU_EICHE): the most detailed of its three steps (LOD0) out of the FBX, model, normals and
## pictures as they come (the importer makes no LODs or shadow meshes of its own, see its .import). Only a material: the
## leaves cut at alpha 0.85 as in the original, the bark plain. Both seen from the front only, as in the original.
## toon: the leaves in our own material instead (nature_toon.gdshader with the colours of the season), the oak's normals
## as they are, to see what normals from the middle of the crown give with our light; without the light on top of the
## tufts (the oak has no tufts in its vertex colours), without wind and without cards that turn to the camera.
func _eiche_mesh(toon: bool) -> ArrayMesh:
	var scene: PackedScene = load(NACHBAU_EICHE + "TFF_Oak_Tree_01A.fbx")
	var root := scene.instantiate()
	var mesh: ArrayMesh = (root.get_node("TFF_Oak_Tree_01A_LOD0") as MeshInstance3D).mesh.duplicate()
	root.free()
	for i in mesh.get_surface_count():
		var m := StandardMaterial3D.new()
		var leaves := mesh.surface_get_material(i).resource_name.contains("Vegetation")
		if leaves:
			m.albedo_texture = load(NACHBAU_EICHE + "TFF_Atlas_Vegetation_1A_D.tga")
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.85
		else:
			m.albedo_texture = load(NACHBAU_EICHE + "TFF_Atlas_1A_D.png")
		mesh.surface_set_material(i, m)
		if leaves and toon:
			var t: ShaderMaterial = mats["nature_a"].duplicate()
			t.set_shader_parameter("leaf_tex", m.albedo_texture)
			t.set_shader_parameter("leaf_normal", null)
			t.set_shader_parameter("alpha_cut", 0.85)
			t.set_shader_parameter("wind_strength", 0.0)
			t.set_shader_parameter("toon_top", 2.0)
			mesh.surface_set_material(i, t)
		print("Eiche, %s: %d Dreiecke" % ["Laub" if leaves else "Rinde", mesh.surface_get_array_index_len(i) / 3])
	var box := mesh.get_aabb()
	print("Eiche: %.1f m breit, %.1f m tief, %.1f m hoch" % [box.size.x, box.size.z, box.size.y])
	return mesh


## The leaf tint of a tree of the lab (INSTANCE_CUSTOM.rgb, a = wind phase): its seed shifts the middle step of the
## season in hue, saturation and brightness (data/laubfarben.json, variation); a share of the trees, the outliers, are
## clearly more yellow green and lighter or a deeper, darker green. The tint is the shifted colour over the unshifted
## one, in linear light, as the shader multiplies with it.
func _laub_tint(seed_value: int) -> Color:
	var vary: Dictionary = _laub["variation"]
	var m: Array = _laub[_jahreszeit]["mitte"]
	var base := Color(m[0], m[1], m[2])
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 7919 + 13
	var dh := rng.randf_range(-1.0, 1.0) * float(vary["farbton"])
	var dv := rng.randf_range(-1.0, 1.0) * float(vary["helligkeit"])
	var ds := rng.randf_range(-1.0, 1.0) * float(vary["saettigung"])
	if rng.randf() < float(vary["ausreisser"]):
		# yellow green and lighter, or a deep green: darker and fuller, but hardly bluer (else it turns teal)
		var out: Dictionary = vary["gelbgruen" if rng.randf() < 0.5 else "tiefgruen"]
		dh = float(out["farbton"])
		dv = float(out["helligkeit"])
		ds = float(out["saettigung"])
	var shifted := Color.from_hsv(fposmod(base.h + dh / 360.0, 1.0), clampf(base.s * (1.0 + ds), 0.0, 1.0), base.v * (1.0 + dv))
	var a := base.srgb_to_linear()
	var b := shifted.srgb_to_linear()
	return Color(b.r / a.r, b.g / a.g, b.b / a.b, 0.3)


## Grass in front of the camera of the lab, so the tree is seen as in the still and not over a bare plane: clumps of the
## ride (lush meadow, seed heads, short grass, a few flowers), about two per square metre, in one MultiMesh.
func _nachbau_grass() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = world.grass_mesh
	var count := 15000
	mm.instance_count = count
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for k in count:
		var p := Vector3(rng.randf_range(-45.0, 45.0), 0.0, rng.randf_range(-62.0, 24.0))
		mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.25)), p))
		var cell: int = [0, 0, 1, 2, 2, 3][rng.randi() % 6]
		mm.set_instance_custom_data(k, Color(cell, rng.randf_range(0.9, 1.1), rng.randf(), rng.randf_range(0.0, 0.2)))
	var grass := MultiMeshInstance3D.new()
	grass.multimesh = mm
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(grass)


## The test of speed for the tablet: a grove of 30 trees like Baum A (6 across, 5 deep, 17 m apart), all of them near
## enough for the detailed model, in one MultiMesh like the trees of a block in the ride, each turned, scaled and tinted a
## little differently.
func _nachbau_grove(mesh: Mesh) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 30
	var rng := RandomNumberGenerator.new()
	rng.seed = 30
	for i in 30:
		var pos := Vector3((i % 6 - 2.5) * 17.0 + rng.randf_range(-3.0, 3.0), 0.0, -float(i / 6) * 17.0 + rng.randf_range(-3.0, 3.0))
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.85, 1.1))
		mm.set_instance_transform(i, Transform3D(basis, pos))
		var c := _laub_tint(1000 + i)
		c.a = rng.randf()
		mm.set_instance_custom_data(i, c)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	add_child(mmi)


func _nachbau_tree(mesh: Mesh, pos: Vector3, turn: float, tint: Color) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, turn), pos))
	mm.set_instance_custom_data(0, tint)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	add_child(mmi)


func _gallery_plant(kind: int, pos: Vector3) -> void:
	var tint := Color(1, 1, 1)
	if World.LEAF_TINTS.has(kind):
		var pool: Array = World.LEAF_TINTS[kind][1 if _gallery == "herbst" else 0]
		tint = pool[0]
	elif World.NEEDLE_TINTS.has(kind):
		tint = World.NEEDLE_TINTS[kind]
	elif kind == Kit.SPRUCE:
		tint = Color(0.86, 0.9, 0.84)
	tint.a = 0.3
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = world.protos[kind]["high"]
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis(), pos))
	mm.set_instance_custom_data(0, tint)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	add_child(mmi)


func _read_args() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		var a: String = args[i]
		var val: String = args[i + 1] if i + 1 < args.size() else ""
		match a:
			"--capture":
				_capture_dir = val
			"--at":
				for part in val.split(","):
					_capture_at.append(float(part))
			"--light":
				light = val
			"--quality":
				quality = val
			"--demo":
				demo_kmh = float(val)
			"--start":
				rider.u = float(val)
			"--gallery":
				_gallery = val
			"--nachbau":
				_nachbau = val
			"--weg":
				_weg = val
				if _weg == "b-eiche" and not ResourceLoader.exists(NACHBAU_EICHE + "test_atlas_eiche.png"):
					push_warning("Das Blattbild der Eiche fehlt (%s), das Labor zeigt Weg B." % NACHBAU_EICHE)
					_weg = "b"
				if _weg.begins_with("eiche") and not ResourceLoader.exists(NACHBAU_EICHE + "TFF_Oak_Tree_01A.fbx"):
					# bought, not in the repository: without it the lab shows Weg B
					push_warning("Die Eiche fehlt (%s), das Labor zeigt Weg B." % NACHBAU_EICHE)
					_weg = "b"
			"--land":
				land = LAND_ARGS.find(val)
			"--jahreszeit":
				_jahreszeit = val
			"--no-hud":
				_no_hud = true
			"--look":
				for part in val.split(","):
					var kv := part.split("=")
					if kv.size() == 2:
						_look_args[kv[0]] = float(kv[1])
	_movie = Engine.get_write_movie_path() != ""
	# the choice of the button "Labor" and the quality survive building the scene anew
	if _nachbau == "" and Engine.has_meta(LAB_META):
		_nachbau = Engine.get_meta(LAB_META)
	if not args.has("--quality") and Engine.has_meta(QUALITY_META):
		quality = Engine.get_meta(QUALITY_META)
	if _nachbau != "" and not args.has("--light"):
		light = "nachbau"
	if _capture_dir != "" and _capture_at.is_empty():
		_capture_at = [0.0]


func _noise_tex(seed_value: int, frequency: float, size: int, octaves: int) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.frequency = frequency
	n.fractal_octaves = octaves
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.generate_mipmaps = true
	t.noise = n
	return t


func _shader_mat(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	return m


func _make_materials() -> void:
	var patch := _noise_tex(5, 0.025, 256, 4)
	mats["terrain"] = _shader_mat("res://shaders/terrain.gdshader")
	mats["terrain"].set_shader_parameter("patch_noise", patch)
	mats["terrain"].set_shader_parameter("patch_fine", patch)
	mats["terrain"].set_shader_parameter("path_tex", load("res://textures/path.png"))
	mats["terrain"].set_shader_parameter("hoof_tex", load("res://textures/hoof.png"))
	for key in GROUND:
		mats["terrain"].set_shader_parameter(key, PackedColorArray(GROUND[key]))
	mats["grass"] = _shader_mat("res://shaders/grass.gdshader")
	mats["grass"].set_shader_parameter("grass_tex", load("res://textures/grass.png"))
	mats["grass"].set_shader_parameter("patch_noise", patch)
	mats["nature"] = _shader_mat("res://shaders/nature.gdshader")
	mats["nature"].set_shader_parameter("leaf_tex", load("res://textures/leaves.png"))
	mats["nature"].set_shader_parameter("leaf_normal", load("res://textures/leaves_n.png"))
	mats["water"] = _shader_mat("res://shaders/water.gdshader")
	mats["water"].set_shader_parameter("water_noise", _noise_tex(9, 0.045, 256, 3))
	mats["pebble"] = _shader_mat("res://shaders/pebble.gdshader")


func _make_environment() -> void:
	sky_mat = _shader_mat("res://shaders/sky.gdshader")
	sky_mat.set_shader_parameter("cloud_noise", _noise_tex(17, 0.008, 512, 5))
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# tone mapper, exposure, ambient light and the colour adjustment come with the light mood (LOOKS)
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_normalized = false
	env.glow_bloom = 0.04
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.glow_hdr_threshold = 0.9
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_aerial_perspective = 0.35
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	# two shadow maps: a fine one up to 21 m and a coarse one up to 70 m. Where they meet, the shadows did not fit
	# together in the low evening sun: a line across the shadows, always the same distance ahead (at 7 m before). The
	# offset along the normal grows with the texels of the coarse map and moves its shadows by more than half a metre
	# over the ground at that sun; a smaller offset and the change further away hide the seam. The ground casts no
	# shadows, so it cannot shade itself in stripes.
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.3
	sun.directional_shadow_max_distance = 70.0
	# a small blur: the soft filter takes only four samples, turned from pixel to pixel, and over a wide edge in the
	# fine map they showed as a fine grid on the ground. Godot scales the bias with the blur, so it is higher.
	sun.shadow_blur = 0.75
	# how dark the shadows get comes with the light mood (LOOKS)
	sun.shadow_bias = 0.18
	sun.shadow_normal_bias = 0.5
	add_child(sun)


## Takes the mood of the light (or the mood before the round on light and colour) as the current look.
func _apply_light() -> void:
	# the light of the reconstruction lab has no mood from before
	var key := light + "_vorher" if look_vorher and LOOKS.has(light + "_vorher") else light
	look = LOOKS[key].duplicate()
	look["warmth"] = 1.0
	if _nachbau != "":
		look.merge(NACHBAU_B_LOOK, true)
	look.merge(_look_args, true)
	_apply_look()


func _on_look_compare() -> void:
	look_vorher = not look_vorher
	_apply_light()


func _on_look_tonemap() -> void:
	look["tonemap"] = "filmic" if look["tonemap"] == "agx" else "agx"
	_apply_look()


func _on_look_changed(key: String, value: float) -> void:
	look[key] = value
	_apply_look()


## Copies the current light mood as text, to send it back: "Licht Sommertag: sun 2,80 · ambient 0,25 · ...".
func _copy_look() -> void:
	var parts: Array[String] = []
	for entry in Hud.LOOK_SLIDERS:
		parts.append("%s %s" % [entry[0], ("%.2f" % look[entry[0]]).replace(".", ",")])
	parts.append("tonemap " + look["tonemap"])
	var title := "Licht %s%s: " % ["Abendsonne" if light == "abend" else "Sommertag", " (vorher)" if look_vorher else ""]
	DisplayServer.clipboard_set(title + " · ".join(parts))


## Sets sun, sky, haze and colour from the current look. The light panel changes single values and calls this again.
func _apply_look() -> void:
	sun.rotation_degrees = look["sun_rot"]
	# warmth 1 is the colour of the mood; 0 is white light, 2 twice as far from white
	var warm: Color = Color.WHITE.lerp(look["sun_color"], look["warmth"])
	sun.light_color = Color(maxf(warm.r, 0.0), maxf(warm.g, 0.0), maxf(warm.b, 0.0))
	sun.light_energy = look["sun"]
	sun.shadow_opacity = look["shadow"]
	for key in ["zenith", "horizon", "cloud_lit", "cloud_shade", "sun_glow", "sky_energy"]:
		sky_mat.set_shader_parameter(key, look[key])
	env.fog_light_color = look["fog_color"]
	env.fog_sun_scatter = look["scatter"]
	env.fog_density = LEVELS[level]["fog"] * look["haze"]
	if _nachbau != "":
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_depth_begin = NACHBAU_FOG["begin"]
		env.fog_depth_end = NACHBAU_FOG["end"]
		env.fog_density = NACHBAU_FOG["density"]
	env.ambient_light_energy = look["ambient"]
	env.glow_intensity = look["glow"]
	env.adjustment_saturation = look["saturation"]
	env.adjustment_contrast = look["contrast"]
	env.tonemap_exposure = look["exposure"]
	env.tonemap_mode = Environment.TONE_MAPPER_AGX if look["tonemap"] == "agx" else Environment.TONE_MAPPER_FILMIC
	mats["grass"].set_shader_parameter("foot_shade", look["foot"])
	# nature_a: the trees of the reconstruction lab
	for key in ["nature", "nature_a"]:
		if not mats.has(key):
			continue
		mats[key].set_shader_parameter("crown_depth", look["crown"])
		mats[key].set_shader_parameter("leaf_glow", look["leaf_glow"])
		mats[key].set_shader_parameter("leaf_wrap", look["leaf_wrap"])
		# at the end of the land the trees fade into the same haze
		mats[key].set_shader_parameter("haze", env.fog_light_color)
	# only the lab has it: how much the shadows fall on the leaves of Baum A (shaders/nature_toon.gdshader)
	if mats.has("nature_a") and look.has("self_shadow"):
		mats["nature_a"].set_shader_parameter("leaf_self_shadow", look["self_shadow"])
		# the top light on every pad (nature_toon.gdshader): where a pad faces up enough; above 1 it is off
		mats["nature_a"].set_shader_parameter("toon_top", look["top_light"])
	mats["terrain"].set_shader_parameter("under_shade", look["ground"])
	if backdrop != null:
		for child in backdrop.get_children():
			child.material_override.set_shader_parameter("haze", env.fog_light_color)
	if hud != null:
		var title := "Licht: %s%s" % ["Abendsonne" if light == "abend" else "Sommertag", " (vorher)" if look_vorher else ""]
		hud.show_look(look, title, look_vorher)


func _apply_level(l: int) -> void:
	level = clampi(l, 0, LEVELS.size() - 1)
	var p: Dictionary = LEVELS[level]
	world.set_quality(p)
	var vp := get_viewport()
	vp.scaling_3d_scale = p["scale"]
	vp.msaa_3d = p["msaa"]
	sun.shadow_enabled = p["shadows"]
	env.fog_density = p["fog"] * (look["haze"] if look.has("haze") else 1.0)
	mats["nature"].set_shader_parameter("view_ahead", p["ahead"])
	mats["nature"].set_shader_parameter("view_side", p["side"])
	# the grass thins out between 70 % and 110 % of fade, the far clumps between 170 % and 220 % (grass.gdshader)
	mats["grass"].set_shader_parameter("fade_start", p["fade"] * 0.7)
	mats["grass"].set_shader_parameter("fade_end", p["fade"] * 1.1)
	mats["grass"].set_shader_parameter("far_share", World.FAR_SHARE)
	mats["grass"].set_shader_parameter("far_start", p["fade"] * 1.7)
	mats["grass"].set_shader_parameter("far_end", p["fade"] * 2.2)
	mats["terrain"].set_shader_parameter("grass_fade_start", p["fade"] * 0.7)
	mats["terrain"].set_shader_parameter("grass_fade_end", p["fade"] * 1.1)
	mats["pebble"].set_shader_parameter("reach_scale", p["gravel_range"] / World.GRAVEL_FAR)
	if pollen != null:
		pollen.emitting = p["pollen"] and _nachbau == ""
		pollen.visible = p["pollen"] and _nachbau == ""
	_slow_windows = 0


## The button "Landschaft": first the landscapes take turns (Wechsel), then each one on its own. The land is built anew.
func _on_land() -> void:
	if _nachbau != "":
		return
	land += 1
	if land >= Land.KINDS:
		land = -1
	Land.mode = land
	world.reset()
	_loading = true
	hud.show_loading(true)


## The button "Labor": the ride, the grove of 30 trees like Baum A, or Baum A with the trees behind it, in turn; on the
## tablet it is how the frames per second of the lab are measured (docs/tests.md). The scene is built anew.
func _on_lab() -> void:
	Engine.set_meta(LAB_META, LAB_VIEWS[(LAB_VIEWS.find(_nachbau) + 1) % LAB_VIEWS.size()])
	Engine.set_meta(QUALITY_META, quality)
	get_tree().reload_current_scene()


func _on_quality() -> void:
	var order := ["auto", "hoch", "mittel", "niedrig"]
	quality = order[(order.find(quality) + 1) % order.size()]
	_apply_level(0 if quality == "auto" else order.find(quality) - 1)


func _on_light() -> void:
	if _nachbau != "":
		return
	light = "abend" if light == "tag" else "tag"
	_apply_light()


func _make_backdrop() -> void:
	backdrop = Node3D.new()
	add_child(backdrop)
	var hn := FastNoiseLite.new()
	hn.seed = 3
	hn.frequency = 0.9
	var mat := _shader_mat("res://shaders/backdrop.gdshader")
	# far mountains, then nearer wooded hills
	for ring in [[1300.0, 90.0, 240.0, Color(0.42, 0.48, 0.55), true, 0.62], [820.0, 22.0, 70.0, Color(0.20, 0.32, 0.22), false, 0.42]]:
		var r: float = ring[0]
		var segs := 220
		var v := PackedVector3Array()
		var c := PackedColorArray()
		var idx := PackedInt32Array()
		for k in segs + 1:
			var a := TAU * k / segs
			var n1 := hn.get_noise_1d(k * 0.12 + r) * 0.5 + 0.5
			var n2 := hn.get_noise_1d(k * 0.45 + r * 2.0) * 0.5 + 0.5
			var h: float = ring[1] + (ring[2] - ring[1]) * clampf(n1 * 0.8 + n2 * 0.35, 0.0, 1.0)
			var dirv := Vector3(cos(a), 0.0, sin(a))
			var base_col: Color = ring[3]
			var top_col: Color = base_col.lerp(Color(0.62, 0.66, 0.72), 0.35) if ring[4] else base_col.lerp(Color(0.34, 0.46, 0.30), 0.3)
			if ring[4] and h > 200.0:
				top_col = Color(0.93, 0.95, 0.98)
			v.append(dirv * r + Vector3(0, -60.0, 0))
			c.append(Color(base_col.r, base_col.g, base_col.b, 0.0))
			v.append(dirv * r + Vector3(0, h * 0.55, 0))
			c.append(Color(base_col.lerp(top_col, 0.4).r, base_col.lerp(top_col, 0.4).g, base_col.lerp(top_col, 0.4).b, 0.55))
			v.append(dirv * r + Vector3(0, h, 0))
			c.append(Color(top_col.r, top_col.g, top_col.b, 1.0))
			if k > 0:
				var p0 := (k - 1) * 3
				var p1 := k * 3
				for s in 2:
					idx.append_array([p0 + s, p1 + s, p0 + s + 1, p0 + s + 1, p1 + s, p1 + s + 1])
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_INDEX] = idx
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		var m := mat.duplicate()
		m.set_shader_parameter("haze_amount", ring[5])
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 2000.0
		backdrop.add_child(mi)
	_apply_light()


func _make_pollen() -> void:
	pollen = GPUParticles3D.new()
	pollen.amount = 150
	pollen.lifetime = 8.0
	pollen.preprocess = 8.0
	pollen.local_coords = false
	pollen.visibility_aabb = AABB(Vector3(-20, -8, -20), Vector3(40, 16, 40))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(14, 3.0, 14)
	pm.direction = Vector3(0.7, 0.2, 0.5)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.05
	pm.initial_velocity_max = 0.35
	pm.gravity = Vector3(0.05, -0.02, 0.03)
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.2, Color(1, 1, 1, 1))
	fade.add_point(0.8, Color(1, 1, 1, 1))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp
	pollen.process_material = pm
	var dot := GradientTexture2D.new()
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	dot.gradient = g
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(1.0, 0.96, 0.84, 0.8)
	m.albedo_texture = dot
	var q := QuadMesh.new()
	q.size = Vector2(0.04, 0.04)
	q.material = m
	pollen.draw_pass_1 = q
	add_child(pollen)


func _update_globals() -> void:
	var o := world.origin_u
	RenderingServer.global_shader_parameter_set("path_phase", Vector3(
		fposmod(o / Land.PATH_L[0] + Land.PATH_P[0], TAU), fposmod(o / Land.PATH_L[1] + Land.PATH_P[1], TAU), fposmod(o / Land.PATH_L[2] + Land.PATH_P[2], TAU)))
	RenderingServer.global_shader_parameter_set("stream_phase", Vector2(
		fposmod(o / Land.STREAM_L[0] + Land.STREAM_P[0], TAU), fposmod(o / Land.STREAM_L[1] + Land.STREAM_P[1], TAU)))
	RenderingServer.global_shader_parameter_set("noise_shift", fposmod(o, Land.NOISE_PERIOD))


## Moves the origin of the scene close to u, so the numbers stay small on long rides.
func _shift_to(u: float) -> void:
	var target := floorf(u / SHIFT) * SHIFT
	if target != world.origin_u:
		world.shift_origin(target - world.origin_u)
	_update_globals()


func _place_extras() -> void:
	var p := cam.global_position
	backdrop.global_position = Vector3(p.x, Land.path_height(rider.u) - 8.0, p.z)
	var w := Land.weights(rider.u, Land.BLEND)
	var s := 0.0
	for k in Land.KINDS:
		s += w[k] * BACKDROP_SCALE[k]
	backdrop.scale = Vector3(1.0, s, 1.0)
	pollen.global_position = p + cam.global_transform.basis.z * -6.0
	# trees, rocks and roots measure their distance to the rider's eye, also in the shadow pass (nature.gdshader)
	mats["nature"].set_shader_parameter("eye", p)


func _process(dt: float) -> void:
	link.poll()
	if _capture_dir != "":
		_capture_tick()
		return
	if _nachbau != "":
		# the lab stands still; it only measures the frames per second, for the overlay
		_since_ready += dt
		_measure(dt)
		_hud_time -= dt
		if _hud_time <= 0.0:
			_hud_time = 0.25
			_update_hud()
		return
	if _loading:
		world.update(rider.u, Land.path_x(rider.u), 60)
		if _movie:
			world.wait_idle()
		rider.place(cam, world.origin_u, 0.0, true)
		_place_extras()
		if world.is_idle():
			_loading = false
			hud.show_loading(false)
		return
	_since_ready += dt
	var kmh := link.speed_kmh if link.has_data() else demo_kmh
	rider.advance(dt, kmh)
	if rider.u - world.origin_u > SHIFT:
		_shift_to(rider.u)
	rider.place(cam, world.origin_u, dt, false)
	_place_extras()
	world.update(rider.u, Land.path_x(rider.u), 2)
	if _movie:
		world.wait_idle()
	_measure(dt)
	_hud_time -= dt
	if _hud_time <= 0.0:
		_hud_time = 0.25
		_update_hud()


func _measure(dt: float) -> void:
	_fps_time += dt
	_fps_frames += 1
	if _fps_time < 2.0:
		return
	_fps = _fps_frames / _fps_time
	_fps_time = 0.0
	_fps_frames = 0
	if quality != "auto" or _since_ready < 6.0 or _movie:
		return
	_slow_windows = _slow_windows + 1 if _fps < 27.0 else 0
	if _slow_windows >= 2 and level < LEVELS.size() - 1:
		_apply_level(level + 1)


func _num(v: float) -> String:
	return ("%.1f" % v).replace(".", ",")


func _update_hud() -> void:
	var status := ""
	var sub := ""
	var demo := ""
	var km: String = Land.NAMES[Land.kind_at(rider.u)] + " · " + _num(rider.ridden / 1000.0) + " km gefahren"
	if _nachbau != "":
		status = "Labor: " + LAB_NAMES.get(_nachbau, _nachbau)
		sub = _lab_info
	elif link.has_data():
		status = "%s · %s km/h" % [link.app, _num(rider.speed * 3.6)]
		sub = km
	elif link.connected():
		status = "Verbunden mit %s" % link.app
		sub = "Warte auf Werte: Rad in %s verbinden" % link.app
	else:
		status = "Demo-Fahrt · %s km/h" % _num(rider.speed * 3.6)
		sub = link.diagnosis() + " · " + km
		demo = "Demo %d km/h" % int(round(demo_kmh))
	var lname: String = LEVELS[level]["name"]
	var q: String = "Qualität: " + ("Auto (%s)" % lname if quality == "auto" else lname)
	var l: String = "Licht: " + {"abend": "Abendsonne", "nachbau": "Labor"}.get(light, "Sommertag")
	var ln: String = "Landschaft: " + ("Wechsel" if land < 0 else Land.NAMES[land])
	var fps := ("%d Bilder/s\n" % int(round(_fps)) if _fps > 0.0 else "") + _gfx
	hud.set_texts(status, sub, q, l, ln, fps, demo)
	hud.set_lab("Labor: " + LAB_NAMES.get(_nachbau, _nachbau))


func _capture_tick() -> void:
	if _capture_i >= _capture_at.size():
		get_tree().quit()
		return
	if _capture_wait < 0 and (_gallery != "" or _nachbau != ""):
		_capture_wait = 8
		return
	if _capture_wait < 0:
		rider.u = float(_capture_at[_capture_i])
		_shift_to(rider.u)
		rider.place(cam, world.origin_u, 0.0, true)
		_place_extras()
		world.update(rider.u, Land.path_x(rider.u), 0)
		world.wait_idle()
		world.settle_lods()
		_capture_wait = 8
		return
	_capture_wait -= 1
	if _capture_wait == 0:
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/shot_%02d.png" % [_capture_dir, _capture_i])
		print("saved shot ", _capture_i, " at u=", rider.u, " draw calls: ",
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " primitives: ",
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		_capture_i += 1
		_capture_wait = -1
