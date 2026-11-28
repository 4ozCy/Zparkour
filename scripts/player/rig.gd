class_name RunnerRig
extends Node3D
## The runner's body: rigid segments placed on a skeleton solved every frame from a Pose
## (two-bone IK for arms and legs). A top-level node that follows the runner's interpolated transform,
## so it moves smoothly at any refresh rate. Built from primitive meshes in code: a stand-in for a
## skinned character model, replaceable without touching the animation code (see ART.md).

const THIGH := 0.45
const SHIN := 0.44
const ANKLE_H := 0.08
const UPPER_ARM := 0.29
const FOREARM := 0.27
const OUTFITS := {
	"ember": [Color(0.93, 0.42, 0.13), Color(0.16, 0.18, 0.22), Color(0.1, 0.85, 0.85)],
	"teal": [Color(0.1, 0.62, 0.62), Color(0.2, 0.2, 0.24), Color(1.0, 0.55, 0.15)],
	"violet": [Color(0.52, 0.3, 0.85), Color(0.15, 0.15, 0.18), Color(0.95, 0.85, 0.2)],
}

var joints := {}          # name -> Vector3 in world space, after the last apply (for tests and effects)
var _seg := {}
var _mats := {}
var _blob: MeshInstance3D
var _rid_space: RID


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_build(Save.data.get("outfit", "ember"))


func _mat(c: Color, rough := 0.75) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.rim_enabled = true  # a soft rim keeps the runner readable against busy walls
	m.rim = 0.35
	m.rim_tint = 0.4
	return m


func set_outfit(id: String) -> void:
	var o: Array = OUTFITS.get(id, OUTFITS["ember"])
	(_mats["hoodie"] as StandardMaterial3D).albedo_color = o[0]
	(_mats["pants"] as StandardMaterial3D).albedo_color = o[1]
	(_mats["accent"] as StandardMaterial3D).albedo_color = o[2]


func _build(outfit: String) -> void:
	var o: Array = OUTFITS.get(outfit, OUTFITS["ember"])
	_mats["hoodie"] = _mat(o[0], 0.85)
	_mats["pants"] = _mat(o[1], 0.9)
	_mats["accent"] = _mat(o[2], 0.4)
	_mats["skin"] = _mat(Color(0.76, 0.56, 0.42), 0.6)
	_mats["hair"] = _mat(Color(0.12, 0.09, 0.08), 0.9)
	_mats["shoe"] = _mat(Color(0.95, 0.95, 0.93), 0.5)
	_mats["sole"] = _mat(Color(0.2, 0.2, 0.22), 0.9)
	_capsule("thigh_l", 0.078, THIGH, "pants")
	_capsule("thigh_r", 0.078, THIGH, "pants")
	_capsule("shin_l", 0.062, SHIN, "pants")
	_capsule("shin_r", 0.062, SHIN, "pants")
	_capsule("upper_l", 0.058, UPPER_ARM, "hoodie")
	_capsule("upper_r", 0.058, UPPER_ARM, "hoodie")
	_capsule("fore_l", 0.048, FOREARM, "hoodie")
	_capsule("fore_r", 0.048, FOREARM, "hoodie")
	_capsule("abdomen", 0.15, 0.3, "hoodie", Vector3(1.05, 1.0, 0.78))
	_capsule("chest", 0.17, 0.26, "hoodie", Vector3(1.12, 1.0, 0.72))
	_capsule("pelvis", 0.13, 0.2, "pants", Vector3(1.2, 1.0, 0.85))
	_capsule("neck", 0.05, 0.08, "skin")
	_sphere("head", 0.115, "skin", Vector3(0.95, 1.08, 1.0))
	_sphere("hair", 0.122, "hair", Vector3(1.0, 0.9, 1.04))
	_sphere("hood", 0.13, "hoodie", Vector3(1.25, 0.7, 0.9))
	_box("phones_band", Vector3(0.25, 0.03, 0.04), "accent")
	_sphere("cup_l", 0.045, "accent", Vector3(0.6, 1.0, 1.0))
	_sphere("cup_r", 0.045, "accent", Vector3(0.6, 1.0, 1.0))
	_sphere("hand_l", 0.048, "skin", Vector3(0.8, 1.0, 1.2))
	_sphere("hand_r", 0.048, "skin", Vector3(0.8, 1.0, 1.2))
	_sphere("knee_l", 0.07, "pants")
	_sphere("knee_r", 0.07, "pants")
	_sphere("elbow_l", 0.052, "hoodie")
	_sphere("elbow_r", 0.052, "hoodie")
	_sphere("shoulder_l", 0.07, "hoodie")
	_sphere("shoulder_r", 0.07, "hoodie")
	_box("shoe_l", Vector3(0.11, 0.085, 0.27), "shoe")
	_box("shoe_r", Vector3(0.11, 0.085, 0.27), "shoe")
	_box("sole_l", Vector3(0.115, 0.025, 0.28), "sole")
	_box("sole_r", Vector3(0.115, 0.025, 0.28), "sole")
	_box("stripe", Vector3(0.36, 0.035, 0.26), "accent")
	# Contact shadow: a soft dark disc on the ground under the runner.
	_blob = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.9, 0.9)
	q.orientation = PlaneMesh.FACE_Y
	_blob.mesh = q
	var bm := StandardMaterial3D.new()
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_texture = _blob_texture()
	bm.albedo_color = Color(0, 0, 0, 0.55)
	bm.disable_receive_shadows = true
	_blob.material_override = bm
	_blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_blob)


func _blob_texture() -> Texture2D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2(x - 31.5, y - 31.5).length() / 31.5
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	return ImageTexture.create_from_image(img)


func _capsule(n: String, r: float, length: float, mat: String, scl := Vector3.ONE) -> void:
	var mi := MeshInstance3D.new()
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = length + r * 2.0
	m.radial_segments = 10
	m.rings = 3
	mi.mesh = m
	mi.material_override = _mats[mat]
	mi.set_meta("scale", scl)
	add_child(mi)
	_seg[n] = mi


func _sphere(n: String, r: float, mat: String, scl := Vector3.ONE) -> void:
	var mi := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 12
	m.rings = 6
	mi.mesh = m
	mi.material_override = _mats[mat]
	mi.set_meta("scale", scl)
	add_child(mi)
	_seg[n] = mi


func _box(n: String, size: Vector3, mat: String) -> void:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.material_override = _mats[mat]
	mi.set_meta("scale", Vector3.ONE)
	add_child(mi)
	_seg[n] = mi


# --- Solving -------------------------------------------------------------------

## Two-bone IK: the middle joint for a chain root -> joint -> end reaching for target, bending toward pole.
## Returns [joint, end] (end is pulled in when the target is out of reach).
static func ik(root: Vector3, target: Vector3, l1: float, l2: float, pole: Vector3) -> Array:
	var d := target - root
	var dist := clampf(d.length(), 0.02, l1 + l2 - 0.002)
	var dir := d.normalized() if d.length() > 0.0001 else Vector3.DOWN
	var c := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var ang := acos(c)
	var p := pole - dir * pole.dot(dir)
	if p.length() < 0.0001:
		p = dir.cross(Vector3.RIGHT)
	p = p.normalized()
	var joint := root + (dir * cos(ang) + p * sin(ang)) * l1
	return [joint, root + dir * dist]


static func _basis_y(y: Vector3, hint: Vector3) -> Basis:
	var yy := y.normalized()
	var xx := yy.cross(hint)
	if xx.length() < 0.001:
		xx = yy.cross(Vector3(0.3, 0.1, 1.0))
	xx = xx.normalized()
	var zz := xx.cross(yy).normalized()
	return Basis(xx, yy, zz)


func _place_between(n: String, a: Vector3, b: Vector3, hint: Vector3) -> void:
	var mi: MeshInstance3D = _seg[n]
	var bs := _basis_y(b - a, hint) * Basis.from_scale(mi.get_meta("scale"))
	mi.transform = Transform3D(bs, (a + b) * 0.5)


func _place(n: String, p: Vector3, b: Basis) -> void:
	var mi: MeshInstance3D = _seg[n]
	mi.transform = Transform3D(b * Basis.from_scale(mi.get_meta("scale")), p)


## Places every segment for pose (rig space). The rig node's own transform is the runner's position and yaw.
func apply(pose: Pose) -> void:
	var body := Transform3D(Basis.from_euler(pose.body_rot), Vector3.ZERO)
	body.origin = pose.body_pivot - body.basis * pose.body_pivot
	var bp := Basis.from_euler(pose.pelvis_rot)
	var bc := bp * Basis.from_euler(pose.spine_rot)
	var bh := bc * Basis.from_euler(pose.head_rot)
	var P := pose.pelvis
	var C := P + bp * Vector3(0, 0.3, 0)
	var N := C + bc * Vector3(0, 0.22, 0)
	var H := N + bh * Vector3(0, 0.14, 0)
	var sl := C + bc * Vector3(0.175, 0.17, -0.01)
	var sr := C + bc * Vector3(-0.175, 0.17, -0.01)
	var hl := P + bp * Vector3(0.095, -0.06, 0.0)
	var hr := P + bp * Vector3(-0.095, -0.06, 0.0)
	var leg_l := ik(hl, pose.foot_l, THIGH, SHIN, bp * Vector3(pose.knee_out, 0.0, 1.0))
	var leg_r := ik(hr, pose.foot_r, THIGH, SHIN, bp * Vector3(-pose.knee_out, 0.0, 1.0))
	var arm_l := ik(sl, pose.hand_l, UPPER_ARM, FOREARM, bc * Vector3(pose.elbow_out, -0.35, -1.0))
	var arm_r := ik(sr, pose.hand_r, UPPER_ARM, FOREARM, bc * Vector3(-pose.elbow_out, -0.35, -1.0))
	# Whole-body rotation (rolls, dives, leans) applied to every point.
	P = body * P
	C = body * C
	N = body * N
	H = body * H
	sl = body * sl
	sr = body * sr
	hl = body * hl
	hr = body * hr
	var kl: Vector3 = body * leg_l[0]
	var al: Vector3 = body * leg_l[1]
	var kr: Vector3 = body * leg_r[0]
	var ar: Vector3 = body * leg_r[1]
	var el: Vector3 = body * arm_l[0]
	var wl: Vector3 = body * arm_l[1]
	var er: Vector3 = body * arm_r[0]
	var wr: Vector3 = body * arm_r[1]
	var rb := body.basis
	var fwd_hint := rb * bp * Vector3(0, 0, 1)
	_place_between("thigh_l", hl, kl, fwd_hint)
	_place_between("thigh_r", hr, kr, fwd_hint)
	_place_between("shin_l", kl, al, fwd_hint)
	_place_between("shin_r", kr, ar, fwd_hint)
	_place_between("upper_l", sl, el, fwd_hint)
	_place_between("upper_r", sr, er, fwd_hint)
	_place_between("fore_l", el, wl, fwd_hint)
	_place_between("fore_r", er, wr, fwd_hint)
	_place("knee_l", kl, rb * bp)
	_place("knee_r", kr, rb * bp)
	_place("elbow_l", el, rb * bc)
	_place("elbow_r", er, rb * bc)
	_place("shoulder_l", sl, rb * bc)
	_place("shoulder_r", sr, rb * bc)
	_place("pelvis", P + rb * bp * Vector3(0, -0.02, 0), rb * bp * Basis(Vector3(0, 0, 1), PI * 0.5))
	_place("abdomen", (P + C) * 0.5 + rb * bp * Vector3(0, 0.02, 0), rb * bp)
	_place("chest", C + rb * bc * Vector3(0, 0.08, 0), rb * bc)
	_place("stripe", C + rb * bc * Vector3(0, 0.06, 0.005), rb * bc)
	_place("neck", N + rb * bc * Vector3(0, 0.02, 0), rb * bc)
	var hb := rb * bh
	_place("head", H, hb)
	_place("hair", H + hb * Vector3(0, 0.035, -0.015), hb)
	_place("hood", N + rb * bc * Vector3(0, 0.02, -0.11), rb * bc)
	_place("phones_band", H + hb * Vector3(0, 0.11, -0.01), hb)
	_place("cup_l", H + hb * Vector3(0.11, 0.0, -0.005), hb)
	_place("cup_r", H + hb * Vector3(-0.11, 0.0, -0.005), hb)
	var forearm_l := (wl - el).normalized()
	var forearm_r := (wr - er).normalized()
	_place("hand_l", wl + forearm_l * 0.06, _basis_y(forearm_l, fwd_hint))
	_place("hand_r", wr + forearm_r * 0.06, _basis_y(forearm_r, fwd_hint))
	# Feet: follow the pelvis heading, pitched by the toe angle.
	var heading := rb * bp
	var yaw_only := Basis(Vector3.UP, atan2(heading.z.x, heading.z.z))
	var fbl := yaw_only * Basis(Vector3(1, 0, 0), -pose.toe_l)
	var fbr := yaw_only * Basis(Vector3(1, 0, 0), -pose.toe_r)
	if absf(pose.body_rot.x) > 0.3 or absf(pose.body_rot.z) > 0.3:
		fbl = rb * fbl
		fbr = rb * fbr
	_place("shoe_l", al + fbl * Vector3(0, -0.02, 0.06), fbl)
	_place("shoe_r", ar + fbr * Vector3(0, -0.02, 0.06), fbr)
	_place("sole_l", al + fbl * Vector3(0, -0.07, 0.06), fbl)
	_place("sole_r", ar + fbr * Vector3(0, -0.07, 0.06), fbr)
	var g := global_transform
	joints["pelvis"] = g * P
	joints["head"] = g * H
	joints["hand_l"] = g * wl
	joints["hand_r"] = g * wr
	joints["foot_l"] = g * al
	joints["foot_r"] = g * ar
	joints["knee_l"] = g * kl
	joints["knee_r"] = g * kr


## Places the contact shadow on the ground below (or hides it when the ground is far).
func place_blob(ground_y: float, root_y: float, has_ground: bool) -> void:
	if not has_ground:
		_blob.visible = false
		return
	var h := root_y - ground_y
	_blob.visible = h < 6.0
	_blob.position = Vector3(0, -h + 0.02, 0.05)
	var s := clampf(1.0 - h * 0.12, 0.35, 1.0)
	_blob.scale = Vector3(s, 1, s)
	(_blob.material_override as StandardMaterial3D).albedo_color.a = 0.55 * s
