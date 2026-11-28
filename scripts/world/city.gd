class_name City
extends Node3D
## The district. Built from boxes in code so every height and gap is known to the courses, the
## tutorial and the tests. X is east, Z is south, Y is up; street level is y = 0, sidewalks 0.12.

signal progress(f: float, label: String)

const TEX := "res://assets/textures/"

var g: Geo
var anchors := {}          # name -> Vector3 used by courses, spawns and tests
var landmarks: Array = []  # [name, position]
var beacon_light: MeshInstance3D
var _blink_t := 0.0
var props_range := 110.0
var _meshes: Array = []


func build(preset: String) -> void:
	props_range = {"low": 70.0, "medium": 110.0, "high": 160.0}.get(preset, 110.0)
	g = Geo.new(self)
	_materials(preset)
	progress.emit(0.05, "Paving streets")
	_streets()
	await get_tree().process_frame
	progress.emit(0.2, "Raising rooftops")
	_block_nw()
	await get_tree().process_frame
	progress.emit(0.35, "Raising rooftops")
	_block_ne()
	await get_tree().process_frame
	progress.emit(0.5, "Building the park")
	_block_sw()
	await get_tree().process_frame
	progress.emit(0.6, "Scaffolding the site")
	_block_se()
	await get_tree().process_frame
	progress.emit(0.7, "Setting up the training yard")
	_tutorial_yard()
	_street_props()
	_skyline()
	_bounds()
	await get_tree().process_frame
	progress.emit(0.85, "Merging geometry")
	_meshes = g.commit(props_range)
	progress.emit(0.95, "Lighting")


func set_props_range(r: float) -> void:
	props_range = r
	for mi in _meshes:
		if is_instance_valid(mi) and mi.has_meta("props"):
			mi.visibility_range_end = r


func _process(delta: float) -> void:
	_blink_t += delta
	if beacon_light:
		beacon_light.visible = fmod(_blink_t, 1.6) < 0.8


# --- Materials ---------------------------------------------------------------

func _tex(n: String) -> Texture2D:
	var p := TEX + n
	return load(p) if ResourceLoader.exists(p) else null


func _mat(name: String, albedo: String, normal: String, tile: Vector2, rough := 0.9, metal := 0.0, fit := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	if albedo != "":
		m.albedo_texture = _tex(albedo)
	if normal != "":
		m.normal_enabled = true
		m.normal_texture = _tex(normal)
		m.normal_scale = 0.8
	m.roughness = rough
	m.metallic = metal
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	g.materials[name] = m
	g.tiles[name] = tile
	g.fit[name] = fit
	return m


func _flat(name: String, col: Color, rough := 0.8, metal := 0.0, emit := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emit
	g.materials[name] = m
	g.tiles[name] = Vector2(1, 1)
	return m


func _materials(preset: String) -> void:
	var nrm := preset != "low"
	_mat("asphalt", "asphalt_albedo.jpg", "asphalt_normal.jpg" if nrm else "", Vector2(6, 6), 0.95)
	_mat("sidewalk", "tiles_albedo.jpg", "tiles_normal.jpg" if nrm else "", Vector2(2.4, 2.4), 0.85)
	_mat("concrete", "concrete_albedo.jpg", "concrete_normal.jpg" if nrm else "", Vector2(3, 3), 0.9)
	_mat("roof", "roof_albedo.jpg", "roof_normal.jpg" if nrm else "", Vector2(4, 4), 0.95)
	_mat("brick", "brick_albedo.jpg", "brick_normal.jpg" if nrm else "", Vector2(2.6, 2.6), 0.9)
	_mat("apartment", "apartment_albedo.jpg", "apartment_normal.jpg" if nrm else "", Vector2(6.0, 3.2), 0.85, 0.0, true)
	_mat("office", "office_albedo.jpg", "", Vector2(10, 11), 0.35, 0.2, true)
	_mat("plaster", "plaster_albedo.jpg", "", Vector2(3, 3), 0.9)
	_mat("metal", "metal_albedo.jpg", "", Vector2(2, 2), 0.5, 0.6)
	_mat("corrugated", "corrugated_albedo.jpg", "corrugated_normal.jpg" if nrm else "", Vector2(2.5, 2.5), 0.6, 0.5)
	_mat("planks", "planks_albedo.jpg", "", Vector2(2, 2), 0.85)
	_flat("paint_yellow", Color(0.95, 0.75, 0.12), 0.6)
	_flat("paint_red", Color(0.78, 0.16, 0.12), 0.5)
	_flat("rubber", Color(0.12, 0.12, 0.13), 0.9)
	_flat("glass", Color(0.25, 0.35, 0.45), 0.08, 0.6)
	_flat("canvas_red", Color(0.72, 0.18, 0.16), 0.9)
	_flat("canvas_teal", Color(0.12, 0.55, 0.55), 0.9)
	_flat("leaf", Color(0.28, 0.48, 0.2), 0.95)
	_flat("bark", Color(0.32, 0.22, 0.14), 0.95)
	_flat("neon_pink", Color(1.0, 0.25, 0.6), 0.5, 0.0, 3.0)
	_flat("neon_cyan", Color(0.2, 0.9, 1.0), 0.5, 0.0, 3.0)
	_flat("lamp", Color(1.0, 0.85, 0.55), 0.5, 0.0, 2.5)
	_flat("beacon", Color(1.0, 0.1, 0.05), 0.5, 0.0, 6.0)
	_flat("poster", Color(0.95, 0.92, 0.85), 0.7, 0.0, 0.4)
	_flat("far", Color(0.62, 0.68, 0.76), 0.9)
	_flat("car_a", Color(0.15, 0.32, 0.62), 0.35, 0.4)
	_flat("car_b", Color(0.75, 0.75, 0.72), 0.35, 0.4)
	_flat("car_c", Color(0.55, 0.12, 0.1), 0.35, 0.4)
	_flat("hint", Color(1.0, 0.55, 0.15), 0.6, 0.0, 0.6)  # orange marks on runnable walls and grab edges
	# Office windows reflect the sky a little.
	(g.materials["office"] as StandardMaterial3D).metallic_specular = 0.7


# --- Helpers -----------------------------------------------------------------

## Axis-aligned box from bounds.
func bx(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, mat: String, top := "", tint := Color.WHITE, opts := {}) -> void:
	g.box(Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5), Vector3(absf(x1 - x0), absf(y1 - y0), absf(z1 - z0)), mat, top, tint, opts)


func prop(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, mat: String, top := "", tint := Color.WHITE, opts := {}) -> void:
	var o := opts.duplicate()
	o["layer"] = "props"
	bx(x0, x1, y0, y1, z0, z1, mat, top, tint, o)


## Building: facade style on the sides, roof on top, parapets on the listed sides ("nsew").
func building(id: String, x0: float, x1: float, z0: float, z1: float, h: float, style: String, tint := Color.WHITE, parapets := "", roof := "roof") -> void:
	bx(x0, x1, 0.0, h, z0, z1, style, roof, tint, {"surf": Geo.Surf.GRAVEL if roof == "roof" else Geo.Surf.CONCRETE})
	# A thin cap along the roof edge reads as a coping stone and gives every edge a clean line.
	var c := Color(0.82, 0.8, 0.77)
	var t := 0.18
	for s in parapets:
		var ph := 0.9
		match s:
			"n": bx(x0, x1, h, h + ph, z0, z0 + 0.3, "concrete", "concrete", c, {"grounded": false})
			"s": bx(x0, x1, h, h + ph, z1 - 0.3, z1, "concrete", "concrete", c, {"grounded": false})
			"w": bx(x0, x0 + 0.3, h, h + ph, z0, z1, "concrete", "concrete", c, {"grounded": false})
			"e": bx(x1 - 0.3, x1, h, h + ph, z0, z1, "concrete", "concrete", c, {"grounded": false})
	# Coping band around the roof line, outside the roof so it never overlaps the roof surface.
	var o := {"collide": false, "grounded": false, "bottom": true}
	prop(x0 - 0.12, x1 + 0.12, h - t, h + 0.02, z0 - 0.12, z0, "concrete", "concrete", c, o)
	prop(x0 - 0.12, x1 + 0.12, h - t, h + 0.02, z1, z1 + 0.12, "concrete", "concrete", c, o)
	prop(x0 - 0.12, x0, h - t, h + 0.02, z0, z1, "concrete", "concrete", c, o)
	prop(x1, x1 + 0.12, h - t, h + 0.02, z0, z1, "concrete", "concrete", c, o)
	anchors[id] = Vector3((x0 + x1) * 0.5, h, (z0 + z1) * 0.5)
	anchors[id + "_box"] = [x0, x1, z0, z1, h]


func ac_unit(x: float, z: float, y: float, rot := 0.0) -> void:
	var sz := Vector3(1.3, 1.0, 0.9)
	g.box(Vector3(x, y + 0.5, z), sz, "metal", "metal", Color(0.8, 0.82, 0.84), {"yaw": rot, "surf": Geo.Surf.METAL, "layer": "props"})
	g.box(Vector3(x, y + 1.02, z), Vector3(0.7, 0.04, 0.7), "rubber", "rubber", Color.WHITE, {"yaw": rot, "collide": false, "layer": "props"})


## A pipe on two supports. The runner slides under it (bottom at y + clear).
func pipe(x0: float, x1: float, z: float, y: float, clear := 1.0, along_x := true) -> void:
	var r := 0.22
	if along_x:
		prop(x0, x1, y + clear, y + clear + r * 2, z - r, z + r, "metal", "metal", Color(0.55, 0.6, 0.62), {"surf": Geo.Surf.METAL, "grounded": false})
		for px in [x0 + 0.3, x1 - 0.3]:
			prop(px - 0.08, px + 0.08, y, y + clear, z - 0.08, z + 0.08, "metal", "metal", Color(0.4, 0.42, 0.44), {"collide": false})
	else:
		prop(z - r, z + r, y + clear, y + clear + r * 2, x0, x1, "metal", "metal", Color(0.55, 0.6, 0.62), {"surf": Geo.Surf.METAL, "grounded": false})
		for pz in [x0 + 0.3, x1 - 0.3]:
			prop(z - 0.08, z + 0.08, y, y + clear, pz - 0.08, pz + 0.08, "metal", "metal", Color(0.4, 0.42, 0.44), {"collide": false})


func roof_hut(x: float, z: float, y: float, w := 2.4, d := 2.6, h := 2.3) -> void:
	bx(x - w * 0.5, x + w * 0.5, y, y + h, z - d * 0.5, z + d * 0.5, "plaster", "concrete", Color(0.86, 0.84, 0.8))
	prop(x - 0.5, x + 0.5, y, y + 2.0, z + d * 0.5, z + d * 0.5 + 0.05, "metal", "metal", Color(0.35, 0.38, 0.42), {"collide": false})


func water_tank(x: float, z: float, y: float) -> void:
	for dx in [-1.1, 1.1]:
		for dz in [-1.1, 1.1]:
			prop(x + dx - 0.1, x + dx + 0.1, y, y + 3.0, z + dz - 0.1, z + dz + 0.1, "metal", "metal", Color(0.4, 0.38, 0.36), {"surf": Geo.Surf.METAL})
	prop(x - 1.5, x + 1.5, y + 3.0, y + 3.2, z - 1.5, z + 1.5, "planks", "planks", Color.WHITE, {"surf": Geo.Surf.WOOD, "grounded": false, "bottom": true})
	prop(x - 1.35, x + 1.35, y + 3.2, y + 6.0, z - 1.35, z + 1.35, "planks", "metal", Color(0.75, 0.6, 0.45), {"surf": Geo.Surf.METAL, "grounded": false})
	landmarks.append(["Water tower", Vector3(x, y + 6.0, z)])


## Narrow steel beam between two points at height y (top surface). Balance surface.
func beam(a: Vector2, b: Vector2, y: float, width := 0.36, mat := "metal") -> void:
	var d := b - a
	var len := d.length()
	var yaw := atan2(d.x, d.y)
	var c := (a + b) * 0.5
	g.box(Vector3(c.x, y - 0.15, c.y), Vector3(width, 0.3, len), mat, mat, Color(0.62, 0.3, 0.2) if mat == "metal" else Color.WHITE,
		{"yaw": yaw, "surf": (Geo.Surf.METAL if mat == "metal" else Geo.Surf.WOOD) | Geo.NARROW, "grounded": false, "bottom": true})


## Stairs: visual steps plus one ramp collider so the runner moves up smoothly.
## dir: the horizontal direction you walk while going up ("+x", "-x", "+z", "-z").
func stairs(x0: float, x1: float, z0: float, z1: float, y0: float, y1: float, dir: String, mat := "concrete") -> void:
	var rise := y1 - y0
	var along_x := dir.ends_with("x")
	var run := (x1 - x0) if along_x else (z1 - z0)
	var steps := maxi(2, int(round(rise / 0.2)))
	for i in steps:
		var f0 := float(i) / steps
		var f1 := float(i + 1) / steps
		var top := y0 + rise * f1
		var a0 := f0
		var a1 := 1.0
		if dir.begins_with("-"):
			a0 = 0.0
			a1 = 1.0 - f0
		if along_x:
			prop(x0 + run * a0, x0 + run * a1, y0, top, z0, z1, mat, mat, Color(0.85, 0.85, 0.85), {"collide": false})
		else:
			prop(x0, x1, y0, top, z0 + run * a0, z0 + run * a1, mat, mat, Color(0.85, 0.85, 0.85), {"collide": false})
	var ang := atan2(rise, run)
	var len := sqrt(rise * rise + run * run)
	var c := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5 - 0.1, (z0 + z1) * 0.5)
	var b := Basis()
	match dir:
		"+x": b = Basis(Vector3(0, 0, 1), ang)
		"-x": b = Basis(Vector3(0, 0, 1), -ang)
		"+z": b = Basis(Vector3(1, 0, 0), -ang)
		"-z": b = Basis(Vector3(1, 0, 0), ang)
	var size := Vector3(len, 0.2, z1 - z0) if along_x else Vector3(x1 - x0, 0.2, len)
	g.collider(c, size, b)


func railing(x0: float, x1: float, z0: float, z1: float, y: float, h := 1.0) -> void:
	# Top rail plus posts; collides as a thin wall the runner can vault.
	var along_x := absf(x1 - x0) > absf(z1 - z0)
	if along_x:
		prop(x0, x1, y + h - 0.06, y + h, z0 - 0.04, z0 + 0.04, "metal", "metal", Color(0.3, 0.32, 0.35), {"collide": false, "grounded": false})
		g.collider(Vector3((x0 + x1) * 0.5, y + h * 0.5, z0), Vector3(absf(x1 - x0), h, 0.08), Basis(), Geo.Surf.METAL)
		var n := int(absf(x1 - x0) / 1.5)
		for i in n + 1:
			var px := lerpf(x0, x1, float(i) / maxf(1, n))
			prop(px - 0.03, px + 0.03, y, y + h, z0 - 0.03, z0 + 0.03, "metal", "metal", Color(0.3, 0.32, 0.35), {"collide": false})
	else:
		prop(x0 - 0.04, x0 + 0.04, y + h - 0.06, y + h, z0, z1, "metal", "metal", Color(0.3, 0.32, 0.35), {"collide": false, "grounded": false})
		g.collider(Vector3(x0, y + h * 0.5, (z0 + z1) * 0.5), Vector3(0.08, h, absf(z1 - z0)), Basis(), Geo.Surf.METAL)
		var n2 := int(absf(z1 - z0) / 1.5)
		for i in n2 + 1:
			var pz := lerpf(z0, z1, float(i) / maxf(1, n2))
			prop(x0 - 0.03, x0 + 0.03, y, y + h, pz - 0.03, pz + 0.03, "metal", "metal", Color(0.3, 0.32, 0.35), {"collide": false})


## Chain-link style fence: posts, rails and a dark mesh panel (opaque, so no sorting cost).
func fence(x0: float, x1: float, z0: float, z1: float, h := 2.2) -> void:
	var along_x := absf(x1 - x0) > absf(z1 - z0)
	if along_x:
		prop(x0, x1, 0.1, h, z0 - 0.02, z0 + 0.02, "metal", "metal", Color(0.28, 0.3, 0.3), {"surf": Geo.Surf.METAL})
		var n := int(absf(x1 - x0) / 3.0)
		for i in n + 1:
			var px := lerpf(x0, x1, float(i) / maxf(1, n))
			prop(px - 0.05, px + 0.05, 0.0, h + 0.05, z0 - 0.05, z0 + 0.05, "metal", "metal", Color(0.45, 0.47, 0.48), {"collide": false})
	else:
		prop(x0 - 0.02, x0 + 0.02, 0.1, h, z0, z1, "metal", "metal", Color(0.28, 0.3, 0.3), {"surf": Geo.Surf.METAL})
		var n2 := int(absf(z1 - z0) / 3.0)
		for i in n2 + 1:
			var pz := lerpf(z0, z1, float(i) / maxf(1, n2))
			prop(x0 - 0.05, x0 + 0.05, 0.0, h + 0.05, pz - 0.05, pz + 0.05, "metal", "metal", Color(0.45, 0.47, 0.48), {"collide": false})


func car(x: float, z: float, yaw: float, mat: String) -> void:
	var b := Basis(Vector3.UP, yaw)
	var c := Vector3(x, 0, z)
	g.box(c + b * Vector3(0, 0.55, 0), Vector3(1.8, 0.7, 4.3), mat, mat, Color.WHITE, {"basis": b, "surf": Geo.Surf.METAL, "layer": "props", "grounded": false})
	g.box(c + b * Vector3(0, 1.15, -0.2), Vector3(1.6, 0.55, 2.2), "glass", mat, Color.WHITE, {"basis": b, "surf": Geo.Surf.METAL, "layer": "props", "grounded": false})
	for wx in [-0.8, 0.8]:
		for wz in [-1.4, 1.4]:
			g.box(c + b * Vector3(wx, 0.32, wz), Vector3(0.25, 0.64, 0.64), "rubber", "rubber", Color.WHITE, {"basis": b, "collide": false, "layer": "props"})


func bench(x: float, z: float, along_x := true) -> void:
	if along_x:
		prop(x - 0.9, x + 0.9, 0.42, 0.5, z - 0.25, z + 0.25, "planks", "planks", Color.WHITE, {"surf": Geo.Surf.WOOD, "grounded": false})
		prop(x - 0.9, x + 0.9, 0.5, 0.85, z + 0.2, z + 0.26, "planks", "planks", Color.WHITE, {"collide": false})
		for px in [x - 0.75, x + 0.75]:
			prop(px - 0.04, px + 0.04, 0.12, 0.42, z - 0.22, z + 0.22, "metal", "metal", Color(0.2, 0.2, 0.2), {"collide": false})
	else:
		prop(x - 0.25, x + 0.25, 0.42, 0.5, z - 0.9, z + 0.9, "planks", "planks", Color.WHITE, {"surf": Geo.Surf.WOOD, "grounded": false})
		prop(x + 0.2, x + 0.26, 0.5, 0.85, z - 0.9, z + 0.9, "planks", "planks", Color.WHITE, {"collide": false})


func lamp(x: float, z: float) -> void:
	prop(x - 0.07, x + 0.07, 0.12, 5.2, z - 0.07, z + 0.07, "metal", "metal", Color(0.22, 0.24, 0.26), {"surf": Geo.Surf.METAL})
	prop(x - 0.35, x + 0.35, 5.05, 5.2, z - 0.18, z + 0.18, "lamp", "metal", Color.WHITE, {"collide": false, "grounded": false, "bottom": true, "mat_bottom": "lamp"})


func planter(x: float, z: float) -> void:
	prop(x - 0.7, x + 0.7, 0.12, 0.7, z - 0.7, z + 0.7, "concrete", "roof", Color(0.75, 0.72, 0.68))
	tree(x, z, 0.7, 0.6)


func tree(x: float, z: float, y: float, s := 1.0) -> void:
	prop(x - 0.12 * s, x + 0.12 * s, y, y + 2.2 * s, z - 0.12 * s, z + 0.12 * s, "bark", "bark", Color.WHITE, {"collide": false})
	g.box(Vector3(x, y + 2.8 * s, z), Vector3(1.9, 1.5, 1.9) * s, "leaf", "leaf", Color(0.9, 1.0, 0.9), {"yaw": 0.4, "collide": false, "layer": "props", "grounded": false, "bottom": true})
	g.box(Vector3(x, y + 3.3 * s, z), Vector3(1.3, 1.1, 1.3) * s, "leaf", "leaf", Color(1.05, 1.1, 1.0), {"yaw": 1.2, "collide": false, "layer": "props", "grounded": false})


func dumpster(x: float, z: float) -> void:
	prop(x - 0.95, x + 0.95, 0.12, 1.35, z - 0.7, z + 0.7, "metal", "rubber", Color(0.2, 0.42, 0.28), {"surf": Geo.Surf.METAL})


func crate(x: float, z: float, y: float, s := 1.2) -> void:
	prop(x - s * 0.5, x + s * 0.5, y, y + s, z - s * 0.5, z + s * 0.5, "planks", "planks", Color(1.0, 0.92, 0.8), {"surf": Geo.Surf.WOOD})


func awning(x0: float, x1: float, z_face: float, dir: float, y: float, mat: String) -> void:
	# A shop awning the runner can mantle onto (1.5 m deep slab).
	var z1 := z_face + dir * 1.5
	prop(x0, x1, y, y + 0.12, minf(z_face, z1), maxf(z_face, z1), mat, mat, Color.WHITE, {"surf": Geo.Surf.WOOD, "grounded": false, "bottom": true})


func hint_strip(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	prop(x0, x1, y0, y1, z0, z1, "hint", "hint", Color.WHITE, {"collide": false, "grounded": false})


# --- Districts ---------------------------------------------------------------

func _streets() -> void:
	# Ground slab, then raised sidewalks along both streets and paved block floors.
	bx(-172, 102, -1.0, 0.0, -72, 72, "concrete", "asphalt", Color(0.95, 0.95, 0.95))
	var sw := Color(0.95, 0.93, 0.9)
	bx(-172, -7, 0, 0.12, -10, -7, "sidewalk", "sidewalk", sw)
	bx(7, 102, 0, 0.12, -10, -7, "sidewalk", "sidewalk", sw)
	bx(-172, -7, 0, 0.12, 7, 10, "sidewalk", "sidewalk", sw)
	bx(7, 102, 0, 0.12, 7, 10, "sidewalk", "sidewalk", sw)
	bx(-10, -7, 0, 0.12, -72, -10, "sidewalk", "sidewalk", sw)
	bx(7, 10, 0, 0.12, -72, -10, "sidewalk", "sidewalk", sw)
	bx(-10, -7, 0, 0.12, 10, 72, "sidewalk", "sidewalk", sw)
	bx(7, 10, 0, 0.12, 10, 72, "sidewalk", "sidewalk", sw)
	var fl := Color(0.85, 0.84, 0.82)
	bx(-72, -10, 0, 0.12, -64, -10, "concrete", "concrete", fl)
	bx(10, 92, 0, 0.12, -64, -10, "concrete", "concrete", fl)
	bx(-72, -10, 0, 0.12, 10, 64, "concrete", "sidewalk", Color(0.88, 0.9, 0.86))
	bx(10, 92, 0, 0.12, 10, 64, "concrete", "concrete", Color(0.8, 0.76, 0.7))
	# Lane markings (thin, no collision).
	for x in range(-160, 95, 8):
		if absf(x) < 12:
			continue
		prop(x, x + 3.5, 0.0, 0.015, -0.12, 0.12, "poster", "poster", Color(0.9, 0.9, 0.85), {"collide": false, "grounded": false})
	for z in range(-66, 66, 8):
		if absf(z) < 12:
			continue
		prop(-0.12, 0.12, 0.0, 0.015, z, z + 3.5, "poster", "poster", Color(0.9, 0.9, 0.85), {"collide": false, "grounded": false})
	# Crosswalk stripes at the junction.
	for i in 7:
		var o := -6.0 + i * 2.0
		prop(o - 0.4, o + 0.4, 0.0, 0.015, -11.0 + 1.0, -8.0 + 1.0, "poster", "poster", Color.WHITE, {"collide": false, "grounded": false})
		prop(o - 0.4, o + 0.4, 0.0, 0.015, 7.0, 10.0 - 0.5, "poster", "poster", Color.WHITE, {"collide": false, "grounded": false})


func _block_nw() -> void:
	# Front row along the main street: A1 -> A4 rooftops step up and down with 2.5 to 3 m gaps.
	building("A1", -70, -55, -24, -10, 9.6, "apartment", Color(1.0, 0.9, 0.85), "sw")
	building("A2", -52, -40, -24, -10, 10.2, "plaster", Color(0.72, 0.84, 0.96), "s")
	building("A3", -37, -26, -24, -10, 9.0, "apartment", Color(1.0, 0.97, 0.92), "s")
	building("A4", -23.5, -10, -24, -10, 11.4, "office", Color(0.95, 0.98, 1.0), "")
	roof_hut(-67.0, -20.0, 9.6)
	ac_unit(-65.0, -12.6, 9.6)
	ac_unit(-60.0, -21.5, 9.6, 0.3)
	# A low wall across the A1 roof: vault it, then take the gap.
	bx(-61.2, -60.8, 9.6, 10.5, -19.8, -11.0, "concrete", "concrete", Color(0.8, 0.78, 0.75), {"grounded": false})
	pipe(-23.5, -10.5, -46.0, 10.2, 1.0, false)  # vent pipe across the A2 roof: slide under
	ac_unit(-43.0, -20.5, 10.2)
	prop(-32.0, -30.0, 9.0, 9.6, -19.0, -15.5, "glass", "glass", Color.WHITE, {"surf": Geo.Surf.METAL, "grounded": false})
	ac_unit(-28.5, -13.0, 9.0, 0.2)
	water_tank(-14.5, -20.0, 11.4)
	prop(-12.0, -11.8, 11.4, 16.0, -12.5, -12.3, "metal", "metal", Color(0.5, 0.5, 0.5), {"collide": false})
	# Back row across the alley.
	building("B1", -70, -50, -60, -33, 15.0, "office", Color(0.92, 0.95, 1.0), "nw")
	building("B2", -46, -30, -58, -33, 12.6, "apartment", Color(0.95, 0.85, 0.75), "n")
	building("B3", -27, -10, -60, -31, 14.2, "brick", Color(0.9, 0.82, 0.78), "ne")
	roof_hut(-60.0, -46.0, 15.0)
	ac_unit(-38.0, -45.0, 12.6)
	ac_unit(-35.0, -50.0, 12.6, 0.5)
	pipe(-20.0, -14.0, -45.0, 14.2, 1.0)
	# Fire escape on B2's alley face: staggered platforms, each one a mantle up from the last.
	var fe := [[-45.0, -41.5, 2.2], [-40.9, -37.4, 4.4], [-36.8, -33.3, 6.6], [-32.7, -30.2, 8.8], [-36.5, -33.0, 9.0]]
	for i in fe.size():
		var p: Array = fe[i]
		bx(p[0], p[1], p[2] - 0.15, p[2], -33.0 + 0.001, -31.6, "metal", "metal", Color(0.3, 0.3, 0.32), {"surf": Geo.Surf.METAL, "grounded": false, "bottom": true})
		railing(p[0], p[1], -31.62, -31.62, p[2], 1.0)
	anchors["fire_escape"] = Vector3(-43.2, 0.12, -30.5)
	# Steel beam from the A3 roof across the alley to the top fire-escape platform.
	beam(Vector2(-34.75, -24.0), Vector2(-34.75, -31.6), 9.0)
	anchors["alley_beam"] = Vector3(-34.75, 9.0, -27.8)
	# Alley clutter.
	dumpster(-60.0, -30.5)
	dumpster(-21.0, -27.0)
	crate(-56.0, -28.0, 0.12)
	crate(-56.0, -28.0, 1.32)
	crate(-54.8, -28.2, 0.12)
	crate(-25.5, -30.0, 0.12)
	pipe(-50.0, -44.0, -28.5, 0.12, 1.0)


func _block_ne() -> void:
	# Skybridge from A4 across the cross street to C1.
	bx(-10.0, 10.0, 11.0, 11.4, -19.5, -16.5, "metal", "concrete", Color(0.8, 0.8, 0.82), {"grounded": false, "bottom": true, "surf": Geo.Surf.METAL})
	railing(-10.0, 10.0, -19.45, -19.45, 11.4, 1.05)
	railing(-10.0, 10.0, -16.55, -16.55, 11.4, 1.05)
	for sx in [-8.5, 8.5]:
		bx(sx - 0.3, sx + 0.3, 0.12, 11.0, -18.3, -17.7, "concrete", "concrete", Color(0.75, 0.75, 0.75))
	anchors["skybridge"] = Vector3(0, 11.4, -18.0)
	building("C1", 10, 24, -24, -10, 11.4, "office", Color(0.9, 0.95, 1.0), "s")
	# Billboard over the C1-C2 gap: the wall you run along.
	bx(22.5, 31.5, 10.6, 15.8, -25.0, -24.6, "poster", "metal", Color(1.0, 0.95, 0.9), {"grounded": false, "bottom": true})
	prop(22.5, 31.5, 10.6, 15.8, -24.62, -24.58, "neon_cyan", "neon_cyan", Color(0.35, 0.4, 0.45), {"collide": false, "grounded": false})
	for px in [23.2, 30.8]:
		prop(px - 0.15, px + 0.15, 0.12, 10.6, -24.95, -24.65, "metal", "metal", Color(0.35, 0.35, 0.38), {"surf": Geo.Surf.METAL})
	hint_strip(22.5, 31.5, 11.2, 11.35, -24.58, -24.55)
	anchors["billboard"] = Vector3(27.0, 11.4, -24.0)
	building("C2", 31.5, 46, -24, -10, 11.0, "apartment", Color(0.85, 0.9, 1.0), "s")
	building("C3", 49.5, 64, -24, -10, 6.0, "brick", Color(0.95, 0.85, 0.8), "s")
	building("C4", 66.5, 88, -24, -10, 7.6, "plaster", Color(1.0, 0.85, 0.65), "se")
	ac_unit(36.0, -14.0, 11.0)
	roof_hut(43.0, -20.5, 11.0)
	ac_unit(53.0, -21.0, 6.0, 0.4)
	ac_unit(56.5, -20.0, 6.0)
	pipe(-23.5, -10.5, 59.0, 6.0, 1.0, false)
	prop(70.0, 72.0, 7.6, 8.1, -13.5, -11.0, "glass", "glass", Color.WHITE, {"surf": Geo.Surf.METAL, "grounded": false})
	_radio_tower(82.0, -17.0, 7.6)
	# Back row.
	building("D1", 10, 30, -60, -33, 18.0, "office", Color(0.85, 0.9, 0.98), "")
	building("D2", 34, 58, -58, -33, 8.4, "corrugated", Color(0.75, 0.8, 0.82), "", "concrete")
	building("D3", 62, 88, -60, -33, 10.0, "apartment", Color(0.92, 0.88, 0.95), "n")
	for sx in [38.0, 44.0, 50.0]:
		prop(sx, sx + 2.5, 8.4, 9.0, -50.0, -40.0, "glass", "glass", Color.WHITE, {"surf": Geo.Surf.METAL, "grounded": false})
	# Neon sign on D1: the district's big landmark, visible from most rooftops.
	bx(13.0, 27.0, 18.0, 18.4, -35.5, -34.5, "metal", "metal", Color(0.3, 0.3, 0.32), {"grounded": false})
	prop(13.5, 26.5, 18.4, 21.6, -35.2, -34.9, "neon_pink", "neon_pink", Color(0.5, 0.25, 0.4), {"collide": false, "grounded": false})
	var lbl := Label3D.new()
	lbl.text = "ZPARKOUR"
	lbl.font = load("res://assets/fonts/BarlowCondensed-ExtraBold.ttf")
	lbl.font_size = 220
	lbl.pixel_size = 0.012
	lbl.modulate = Color(1.0, 0.95, 0.98)
	lbl.outline_size = 24
	lbl.outline_modulate = Color(1.0, 0.2, 0.6)
	lbl.position = Vector3(20.0, 20.0, -34.85)
	lbl.shaded = false
	add_child(lbl)
	landmarks.append(["Neon sign", Vector3(20, 20, -35)])
	# Alley: shipping containers to climb, a parked car.
	bx(36.0, 42.0, 0.12, 2.5, -30.5, -28.2, "corrugated", "corrugated", Color(0.85, 0.35, 0.25), {"surf": Geo.Surf.METAL})
	bx(43.0, 49.0, 0.12, 2.5, -30.5, -28.2, "corrugated", "corrugated", Color(0.25, 0.45, 0.7), {"surf": Geo.Surf.METAL})
	bx(43.0, 49.0, 2.5, 4.88, -30.5, -28.2, "corrugated", "corrugated", Color(0.9, 0.75, 0.25), {"surf": Geo.Surf.METAL, "grounded": false})
	car(70.0, -28.5, PI * 0.5, "car_b")
	dumpster(14.0, -27.5)


func _radio_tower(x: float, z: float, y: float) -> void:
	var h := 24.0
	for i in 8:
		var f0 := float(i) / 8.0
		var f1 := float(i + 1) / 8.0
		var w0 := lerpf(1.6, 0.35, f0)
		var w1 := lerpf(1.6, 0.35, f1)
		var y0 := y + h * f0
		var y1 := y + h * f1
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var wm := (w0 + w1) * 0.5
				prop(x + sx * wm - 0.06, x + sx * wm + 0.06, y0, y1, z + sz * wm - 0.06, z + sz * wm + 0.06, "paint_red" if i % 2 == 0 else "poster", "metal", Color.WHITE, {"collide": false, "grounded": false})
		prop(x - w1, x + w1, y1 - 0.06, y1, z - w1, z + w1, "metal", "metal", Color(0.4, 0.4, 0.42), {"collide": false, "grounded": false})
	g.collider(Vector3(x, y + h * 0.5, z), Vector3(2.4, h, 2.4))
	beacon_light = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.35
	sm.height = 0.7
	beacon_light.mesh = sm
	beacon_light.material_override = g.materials["beacon"]
	beacon_light.position = Vector3(x, y + h + 0.3, z)
	add_child(beacon_light)
	landmarks.append(["Radio tower", Vector3(x, y + h, z)])
	anchors["radio_tower"] = Vector3(x, y, z)


func _block_sw() -> void:
	building("E1", -70, -54, 10, 24, 6.4, "brick", Color(0.85, 0.75, 0.7), "n")
	building("E2", -51, -38, 10, 24, 8.0, "apartment", Color(0.9, 0.95, 1.0), "")
	building("E3", -35, -22, 10, 24, 6.8, "plaster", Color(1.0, 0.92, 0.6), "n")
	building("E4", -19.5, -10, 10, 24, 9.6, "apartment", Color(1.0, 0.88, 0.85), "n")
	ac_unit(-64.0, 16.0, 6.4)
	ac_unit(-30.0, 18.0, 6.8, 0.3)
	roof_hut(-15.0, 19.0, 9.6)
	# Footbridge over the main street, from a stair up the north sidewalk to the E2 roof edge.
	bx(-46.0, -43.0, 6.2, 6.6, -10.0, 10.0, "concrete", "concrete", Color(0.8, 0.8, 0.8), {"grounded": false, "bottom": true})
	railing(-46.0, -46.0, -10.0, 10.0, 6.6, 1.05)
	railing(-43.0, -43.0, -7.2, 10.0, 6.6, 1.05)
	for sz in [-4.0, 4.0]:
		bx(-44.8, -44.2, 0.0, 6.2, sz - 0.3, sz + 0.3, "concrete", "concrete", Color(0.75, 0.75, 0.75))
	stairs(-43.0, -30.0, -9.9, -7.3, 0.12, 6.6, "-x")
	anchors["footbridge"] = Vector3(-44.5, 6.6, 0.0)
	# Shop awnings along the south side of the street, a step up to the low rooftops.
	awning(-68.0, -58.0, 10.0, -1.0, 2.7, "canvas_red")
	awning(-34.0, -24.0, 10.0, -1.0, 2.7, "canvas_teal")
	# The park behind: a free-roam playground of walls, boxes, rails and posts.
	var c := Color(0.82, 0.8, 0.76)
	bx(-66.0, -62.0, 0.12, 1.0, 30.0, 30.5, "concrete", "concrete", c)   # low wall (vault)
	bx(-58.0, -56.5, 0.12, 1.15, 29.0, 32.0, "concrete", "concrete", c)  # kong box
	bx(-50.0, -46.0, 0.12, 2.1, 28.0, 30.0, "brick", "concrete", c)      # mantle wall
	bx(-40.0, -36.0, 0.12, 3.3, 28.0, 30.0, "brick", "concrete", c)      # run up and grab
	hint_strip(-40.0, -36.0, 3.15, 3.3, 27.98, 28.0)
	for i in 6:  # precision posts
		var px := -64.0 + i * 2.3
		bx(px - 0.28, px + 0.28, 0.12, 1.2 + 0.15 * (i % 2), 40.0 - 0.28, 40.0 + 0.28, "concrete", "concrete", c)
	anchors["park_posts"] = Vector3(-64.0, 1.2, 40.0)
	beam(Vector2(-48.0, 40.0), Vector2(-36.0, 40.0), 1.0, 0.24)  # balance rail
	# Wall-run wall alongside a raised walkway gap.
	bx(-34.0, -30.0, 0.12, 1.5, 44.0, 47.0, "concrete", "concrete", c)
	bx(-22.0, -18.0, 0.12, 1.5, 44.0, 47.0, "concrete", "concrete", c)
	bx(-34.0, -18.0, 0.12, 5.0, 47.0, 47.5, "brick", "concrete", Color(0.9, 0.8, 0.75))
	hint_strip(-30.0, -22.0, 2.6, 2.75, 46.98, 47.0)
	# Wall-jump shaft: two walls 2.4 m apart with a platform on top.
	bx(-62.0, -56.0, 0.12, 7.0, 50.0, 50.6, "brick", "concrete", c)
	bx(-62.0, -56.0, 0.12, 7.0, 53.0, 53.6, "brick", "concrete", c)
	bx(-56.0, -54.0, 0.12, 7.0, 50.0, 53.6, "brick", "concrete", c)
	# Benches, trees and a fenced court.
	for i in 4:
		bench(-60.0 + i * 12.0, 56.0)
	for p in [Vector2(-44, 52), Vector2(-28, 54), Vector2(-14, 34), Vector2(-68, 44)]:
		tree(p.x, p.y, 0.12, 1.2)
	fence(-24.0, -12.0, 26.0, 26.0)
	fence(-24.0, -24.0, 26.0, 40.0)
	fence(-12.0, -12.0, 26.0, 40.0)
	bx(-23.0, -13.0, 0.12, 0.13, 27.0, 39.0, "rubber", "canvas_teal", Color(0.8, 0.9, 0.9), {"collide": false, "grounded": false})


func _block_se() -> void:
	building("F1", 10, 26, 10, 28, 12.8, "office", Color(0.88, 0.92, 1.0), "n")
	building("F2", 30, 44, 10, 24, 9.0, "brick", Color(0.85, 0.8, 0.8), "n")
	ac_unit(16.0, 25.0, 12.8)
	ac_unit(40.0, 18.0, 9.0, 0.5)
	# Billboard over the F2 -> site gap, on the runner's right: run along it onto the 9.6 m slab.
	bx(43.0, 53.0, 8.6, 13.4, 24.4, 24.8, "poster", "metal", Color(1.0, 0.95, 0.9), {"grounded": false, "bottom": true})
	prop(43.0, 53.0, 8.6, 13.4, 24.38, 24.42, "neon_pink", "neon_pink", Color(0.4, 0.3, 0.35), {"collide": false, "grounded": false})
	for px in [43.6, 52.4]:
		prop(px - 0.15, px + 0.15, 0.12, 8.6, 24.45, 24.75, "metal", "metal", Color(0.35, 0.35, 0.38), {"surf": Geo.Surf.METAL})
	hint_strip(43.0, 53.0, 9.2, 9.35, 24.36, 24.38)
	pipe(32.0, 42.0, 21.0, 9.0, 1.0)
	# Building under construction: open slabs on columns, ramps between floors.
	var x0 := 52.0
	var x1 := 80.0
	var z0 := 16.0
	var z1 := 40.0
	# Each slab has a hole over its ramp (x 66..73, z 34..38), in the middle so both sides stay wide.
	var slab := Color(0.78, 0.78, 0.76)
	var so := {"grounded": false, "bottom": true}
	for fy in [3.2, 6.4, 9.6, 12.8]:
		bx(x0, x1, fy - 0.3, fy, z0, 34.0, "concrete", "concrete", slab, so)
		bx(x0, 66.0, fy - 0.3, fy, 34.0, z1, "concrete", "concrete", slab, so)
		bx(73.0, x1, fy - 0.3, fy, 34.0, z1, "concrete", "concrete", slab, so)
		bx(66.0, 73.0, fy - 0.3, fy, 38.0, z1, "concrete", "concrete", slab, so)
	for fy0 in [0.12, 3.2, 6.4, 9.6]:
		stairs(66.0, 73.0, 34.2, 37.8, fy0, fy0 + 3.2 - (0.12 if fy0 < 1.0 else 0.0), "+x")
	var cx := x0 + 0.5
	while cx < x1:
		var cz := z0 + 0.5
		while cz < z1:
			if not (cx > 65.0 and cx < 74.0 and cz > 33.0 and cz < 39.0):
				bx(cx - 0.25, cx + 0.25, 0.12, 12.5, cz - 0.25, cz + 0.25, "concrete", "concrete", Color(0.7, 0.7, 0.7))
			cz += 6.0
		cx += 6.0
	# A plank ramp from the street to the first slab, and scaffold boards on the west face.
	stairs(52.5, 55.5, 9.5, 16.0, 0.12, 3.2, "+z", "planks")
	for i in 4:
		var sy := 1.6 + i * 1.6
		var sz0 := 18.0 + (i % 2) * 3.4
		bx(50.4, 52.0, sy - 0.1, sy, sz0, sz0 + 3.0, "planks", "planks", Color.WHITE, {"surf": Geo.Surf.WOOD, "grounded": false, "bottom": true})
	anchors["site"] = Vector3(66.0, 12.8, 28.0)
	# Crane: mast, cab, and a jib at roof height reaching the F1 roof - a long balance walk.
	bx(84.0, 85.6, 0.12, 18.0, 25.2, 26.8, "paint_yellow", "paint_yellow", Color.WHITE, {"surf": Geo.Surf.METAL})
	prop(83.5, 86.5, 13.0, 15.5, 24.0, 28.0, "paint_yellow", "metal", Color.WHITE, {"surf": Geo.Surf.METAL, "grounded": false})
	beam(Vector2(26.0, 26.0), Vector2(84.0, 26.0), 12.8, 0.5)
	prop(26.0, 84.0, 13.6, 13.7, 25.7, 25.8, "paint_yellow", "paint_yellow", Color.WHITE, {"collide": false, "grounded": false})
	prop(84.4, 85.2, 18.0, 22.0, 25.6, 26.4, "paint_yellow", "paint_yellow", Color.WHITE, {"collide": false, "grounded": false})
	landmarks.append(["Crane", Vector3(85, 18, 26)])
	anchors["crane_jib"] = Vector3(40.0, 12.8, 26.0)
	# Site fence and barriers.
	fence(46.0, 52.0, 11.0, 11.0, 2.0)
	fence(56.0, 90.0, 11.0, 11.0, 2.0)
	for bxp in [47.0, 49.0, 56.5, 58.5]:
		prop(bxp - 0.8, bxp + 0.8, 0.12, 1.05, 10.2, 10.6, "paint_red", "poster", Color.WHITE, {"surf": Geo.Surf.CONCRETE})
	crate(60.0, 45.0, 0.12)
	crate(61.3, 45.0, 0.12)
	crate(60.6, 45.0, 1.32)


func _tutorial_yard() -> void:
	# A fenced-off stretch of the main street west of the city. Stations run west to east.
	fence(-163.0, -77.0, -5.6, -5.6, 2.2)
	fence(-163.0, -77.0, 5.6, 5.6, 2.2)
	fence(-163.0, -163.0, -5.6, 5.6, 2.2)
	var c := Color(0.8, 0.8, 0.78)
	# Jump gap: two 1 m platforms with ramps, 2.6 m apart.
	stairs(-137.6, -136.0, -4.0, 4.0, 0.0, 1.0, "+x")
	bx(-136.0, -132.0, 0.0, 1.0, -4.0, 4.0, "concrete", "concrete", c)
	bx(-129.4, -125.4, 0.0, 1.0, -4.0, 4.0, "concrete", "concrete", c)
	stairs(-125.4, -123.8, -4.0, 4.0, 0.0, 1.0, "-x")
	hint_strip(-132.15, -132.0, 0.85, 1.0, -4.0, 4.0)
	# Vault wall.
	bx(-120.2, -119.8, 0.0, 1.0, -5.4, 5.4, "concrete", "concrete", c)
	# Slide bar.
	bx(-114.2, -113.8, 1.0, 1.3, -5.4, 5.4, "paint_yellow", "paint_yellow", Color.WHITE, {"grounded": false, "bottom": true, "surf": Geo.Surf.METAL})
	prop(-114.1, -113.9, 0.0, 2.0, -5.5, -5.3, "metal", "metal", Color(0.4, 0.4, 0.4), {"collide": false})
	prop(-114.1, -113.9, 0.0, 2.0, 5.3, 5.5, "metal", "metal", Color(0.4, 0.4, 0.4), {"collide": false})
	# Climb box (2 m), whose top is the start of the wall run.
	bx(-109.0, -105.0, 0.0, 2.0, -4.0, 4.0, "brick", "concrete", c)
	# Wall run: 8 m gap at 2 m height with a wall on the north side.
	bx(-107.0, -95.0, 0.0, 5.5, -5.0, -4.4, "brick", "concrete", Color(0.9, 0.8, 0.75))
	hint_strip(-105.0, -97.0, 2.9, 3.05, -4.4, -4.38)
	bx(-97.0, -93.0, 0.0, 2.0, -4.4, 4.0, "concrete", "concrete", c)
	stairs(-93.0, -90.0, -4.0, 4.0, 0.0, 2.0, "-x")
	# Ledge: a 3.4 m wall to run up and grab; its top is the roll drop.
	bx(-86.0, -81.0, 0.0, 3.4, -4.0, 4.0, "brick", "concrete", c)
	hint_strip(-86.02, -86.0, 3.25, 3.4, -4.0, 4.0)
	anchors["tut_spawn"] = Vector3(-158.0, 0.0, 0.0)


func _street_props() -> void:
	var mats := ["car_a", "car_b", "car_c"]
	var i := 0
	for x in [-62.0, -48.0, -20.0, 22.0, 41.0, 60.0, 78.0]:
		car(x, -5.2 if i % 2 == 0 else 5.2, PI * 0.5 if i % 2 == 0 else -PI * 0.5, mats[i % 3])
		i += 1
	car(-5.2, -40.0, 0.0, "car_c")
	car(5.2, 36.0, PI, "car_a")
	for x in range(-70, 92, 14):
		if absf(x) < 12:
			continue
		if x < -28 and x > -45:
			lamp(float(x) + 7.0, 9.5)
			continue
		lamp(float(x), -9.5)
		lamp(float(x) + 7.0, 9.5)
	for x in [-18.0, 32.0, 70.0]:
		bench(x, -8.0)
	# Barriers across the north sidewalk on the street route: vault, vault, slide.
	for bxp in [-60.0, -55.0]:
		prop(bxp - 0.2, bxp + 0.2, 0.12, 1.0, -9.9, -7.1, "paint_red", "poster", Color.WHITE)
	prop(-50.2, -49.8, 1.12, 1.4, -9.9, -7.1, "paint_yellow", "paint_yellow", Color.WHITE, {"grounded": false, "bottom": true})
	for pz in [-9.85, -7.15]:
		prop(-50.05, -49.95, 0.12, 1.4, pz - 0.05, pz + 0.05, "metal", "metal", Color(0.4, 0.4, 0.4), {"collide": false})
	for x in [-62.0, -6.0 - 14.0, 26.0, 56.0]:
		planter(x, 8.6)
	# Bus stop: a roof you can climb onto from the bench.
	prop(-12.5 - 6.0, -12.5 - 2.0, 2.5, 2.62, 8.2, 9.9, "glass", "metal", Color.WHITE, {"grounded": false, "bottom": true, "surf": Geo.Surf.METAL})
	for px in [-18.3, -14.7]:
		prop(px - 0.05, px + 0.05, 0.12, 2.5, 9.8, 9.9, "metal", "metal", Color(0.3, 0.3, 0.3), {"collide": false})
	bench(-16.5, 9.3)
	# Street barriers at the edge of the yard.
	for z in [-3.0, 0.0, 3.0]:
		prop(-75.4, -74.6, 0.0, 1.0, z - 0.9, z + 0.9, "paint_red", "poster", Color.WHITE)


func _skyline() -> void:
	# Distant blocks past the play area: no collision, no shadows, fogged by distance.
	var r := RandomNumberGenerator.new()
	r.seed = 77
	var spots: Array = []
	for x in range(-200, 140, 18):
		spots.append(Vector2(x, -95 - r.randf() * 20))
		spots.append(Vector2(x, 95 + r.randf() * 20))
	for z in range(-90, 100, 18):
		spots.append(Vector2(-205 - r.randf() * 15, z))
		spots.append(Vector2(130 + r.randf() * 15, z))
	for s in spots:
		var w := r.randf_range(10, 18)
		var h := r.randf_range(14, 48)
		var t := r.randf_range(0.85, 1.05)
		g.box(Vector3(s.x, h * 0.5, s.y), Vector3(w, h, w), "office" if r.randf() < 0.5 else "apartment", "roof", Color(t, t, t * 1.04),
			{"collide": false, "ao": false})


func _bounds() -> void:
	for wb in [[Vector3(-170, 30, 0), Vector3(2, 80, 150)], [Vector3(100, 30, 0), Vector3(2, 80, 150)],
			[Vector3(-35, 30, -70), Vector3(280, 80, 2)], [Vector3(-35, 30, 70), Vector3(280, 80, 2)]]:
		g.collider(wb[0], wb[1])
