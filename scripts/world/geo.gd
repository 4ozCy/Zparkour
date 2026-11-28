class_name Geo
extends RefCounted
## Collects boxes into merged meshes per chunk and material (few draw calls), and box colliders per chunk
## tagged with a surface kind (footstep sound, narrow beams). UVs are in metres so textures keep one scale.

enum Surf { CONCRETE = 0, METAL = 1, WOOD = 2, GRAVEL = 3 }
const NARROW := 16  # flag added to a surface: beams and rails where the runner balances

class Batch:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()

var chunk_size := 48.0
var batches := {}       # "cx,cz|mat|layer" -> Batch
var materials := {}     # name -> Material
var tiles := {}         # name -> Vector2 metres per texture repeat (u, v)
var fit := {}           # name -> true: whole tiles per face (facades with windows)
var bodies := {}        # "cx,cz" -> StaticBody3D
var root: Node3D
var box_count := 0
var shape_count := 0

const FACES := [
	# local normal, axis u (right seen from outside), axis v (up); u x v = normal for every face
	[Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)],
	[Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)],
	[Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)],
	[Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
	[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)],
	[Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)],
]


func _init(p_root: Node3D) -> void:
	root = p_root


func _chunk_key(p: Vector3) -> String:
	return "%d,%d" % [floori(p.x / chunk_size), floori(p.z / chunk_size)]


## Adds a box. opts: yaw (radians), basis (Basis), collide (bool, default true), surf (int),
## ao (bool, default true for grounded boxes), layer ("main" or "props"), bottom (bool, draw underside),
## mat_bottom, grounded (bool: darken the base), shadow (bool)
func box(center: Vector3, size: Vector3, mat_side: String, mat_top := "", tint := Color.WHITE, opts := {}) -> void:
	box_count += 1
	var b: Basis = opts.get("basis", Basis(Vector3.UP, float(opts.get("yaw", 0.0))))
	var h := size * 0.5
	if mat_top == "":
		mat_top = mat_side
	var layer: String = opts.get("layer", "main")
	var grounded: bool = opts.get("grounded", center.y - h.y < 0.6)
	var ao: bool = opts.get("ao", true)
	var base_y := center.y - h.y
	var ck := _chunk_key(center)
	for fi in 6:
		var f: Array = FACES[fi]
		var ln: Vector3 = f[0]
		if fi == 1 and not opts.get("bottom", false):
			continue
		var mat: String = mat_top if fi == 0 else (String(opts.get("mat_bottom", mat_side)) if fi == 1 else mat_side)
		var au: Vector3 = f[1]
		var av: Vector3 = f[2]
		var cen_l := ln * h
		var eu := absf(au.dot(h))
		var ev := absf(av.dot(h))
		var wn := (b * ln).normalized()
		var bt := _batch(ck, mat, layer)
		var tile: Vector2 = tiles.get(mat, Vector2(2, 2))
		var vertical := absf(wn.y) < 0.5
		# Side faces get an extra row of vertices near the ground for a dark contact band.
		var rows: Array = [-1.0, 1.0]
		if vertical and grounded and ao and ev * 2.0 > 1.4:
			rows = [-1.0, -1.0 + minf(0.9, ev * 0.6) / ev, 1.0]
		var start := bt.verts.size()
		var face_w := eu * 2.0
		var count_u := maxf(1.0, roundf(face_w / tile.x)) if fit.get(mat, false) else face_w / tile.x
		for ri in rows.size():
			var rv: float = rows[ri]
			for cu in [-1.0, 1.0]:
				var lp: Vector3 = cen_l + au * (cu * eu) + av * (rv * ev)
				var wp: Vector3 = center + b * lp
				bt.verts.append(wp)
				bt.norms.append(wn)
				var uv: Vector2
				if vertical:
					uv = Vector2((cu * 0.5 + 0.5) * count_u, -(wp.y - base_y) / tile.y)
				else:
					uv = Vector2(wp.x / tile.x, wp.z / tile.y)
				bt.uvs.append(uv)
				var shade := 1.0
				if vertical and rows.size() == 3 and ri == 0:
					shade = 0.58
				elif fi == 1:
					shade = 0.7
				bt.cols.append(Color(tint.r * shade, tint.g * shade, tint.b * shade, 1.0))
		for ri in rows.size() - 1:
			var a := start + ri * 2
			# two triangles, clockwise seen from outside (Godot's front-face winding)
			bt.idx.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
	if opts.get("collide", true):
		var body := _body(ck)
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		cs.transform = Transform3D(b, center)
		body.add_child(cs)
		var surf_arr: Array = body.get_meta("surf")
		surf_arr.append(int(opts.get("surf", Surf.CONCRETE)))
		shape_count += 1


## Collision-only box (ramps under visual stairs, invisible walls at the map edge).
func collider(center: Vector3, size: Vector3, b := Basis(), surf := 0) -> void:
	var body := _body(_chunk_key(center))
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.transform = Transform3D(b, center)
	body.add_child(cs)
	var surf_arr: Array = body.get_meta("surf")
	surf_arr.append(surf)
	shape_count += 1


func _batch(ck: String, mat: String, layer: String) -> Batch:
	var key := ck + "|" + mat + "|" + layer
	if not batches.has(key):
		batches[key] = Batch.new()
	return batches[key]


func _body(ck: String) -> StaticBody3D:
	if not bodies.has(ck):
		var sb := StaticBody3D.new()
		sb.name = "Col_" + ck.replace(",", "_").replace("-", "m")
		sb.collision_layer = 1
		sb.collision_mask = 0
		sb.set_meta("surf", [])
		root.add_child(sb)
		bodies[ck] = sb
	return bodies[ck]


## Builds the meshes. props_range: far distance for the props layer (0 = no limit).
func commit(props_range: float) -> Array:
	var made: Array = []
	for key in batches:
		var bt: Batch = batches[key]
		if bt.verts.is_empty():
			continue
		var parts: PackedStringArray = key.split("|")
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = bt.verts
		arr[Mesh.ARRAY_NORMAL] = bt.norms
		arr[Mesh.ARRAY_TEX_UV] = bt.uvs
		arr[Mesh.ARRAY_COLOR] = bt.cols
		arr[Mesh.ARRAY_INDEX] = bt.idx
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(0, materials.get(parts[1]))
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.name = "M_" + key.replace("|", "_").replace(",", "_").replace("-", "m")
		if parts[2] == "props":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if props_range > 0.0:
				mi.visibility_range_end = props_range
				mi.visibility_range_end_margin = 6.0
				mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			mi.set_meta("props", true)
		root.add_child(mi)
		made.append(mi)
	batches.clear()
	return made


## Surface kind at a ray hit (collider + shape index), or concrete when unknown.
static func surface_of(collider: Object, shape_idx: int) -> int:
	if collider and collider.has_meta("surf"):
		var arr: Array = collider.get_meta("surf")
		if shape_idx >= 0 and shape_idx < arr.size():
			return arr[shape_idx]
	return Surf.CONCRETE
