class_name Pose
extends RefCounted
## One body pose in rig space (feet origin, facing +Z, left = +X). Limbs are IK targets, so blending two
## poses always gives valid limbs. body_rot turns the whole skeleton around body_pivot (rolls, leans, dives).

var pelvis := Vector3(0, 0.94, 0)
var pelvis_rot := Vector3.ZERO   # pitch (forward +), yaw, roll
var spine_rot := Vector3.ZERO    # chest relative to pelvis
var head_rot := Vector3.ZERO     # head relative to chest
var foot_l := Vector3(0.11, 0.08, 0.0)
var foot_r := Vector3(-0.11, 0.08, 0.0)
var toe_l := 0.0                 # foot pitch: + toes up
var toe_r := 0.0
var hand_l := Vector3(0.24, 0.9, 0.02)
var hand_r := Vector3(-0.24, 0.9, 0.02)
var body_rot := Vector3.ZERO
var body_pivot := Vector3(0, 0.9, 0)
var knee_out := 0.12             # how far knees point outward
var elbow_out := 0.6


func copy_from(o: Pose) -> void:
	pelvis = o.pelvis
	pelvis_rot = o.pelvis_rot
	spine_rot = o.spine_rot
	head_rot = o.head_rot
	foot_l = o.foot_l
	foot_r = o.foot_r
	toe_l = o.toe_l
	toe_r = o.toe_r
	hand_l = o.hand_l
	hand_r = o.hand_r
	body_rot = o.body_rot
	body_pivot = o.body_pivot
	knee_out = o.knee_out
	elbow_out = o.elbow_out


## self = a blended toward b by w (0..1).
func blend(a: Pose, b: Pose, w: float) -> void:
	pelvis = a.pelvis.lerp(b.pelvis, w)
	pelvis_rot = _ang(a.pelvis_rot, b.pelvis_rot, w)
	spine_rot = _ang(a.spine_rot, b.spine_rot, w)
	head_rot = _ang(a.head_rot, b.head_rot, w)
	foot_l = a.foot_l.lerp(b.foot_l, w)
	foot_r = a.foot_r.lerp(b.foot_r, w)
	toe_l = lerpf(a.toe_l, b.toe_l, w)
	toe_r = lerpf(a.toe_r, b.toe_r, w)
	hand_l = a.hand_l.lerp(b.hand_l, w)
	hand_r = a.hand_r.lerp(b.hand_r, w)
	body_rot = _ang(a.body_rot, b.body_rot, w)
	body_pivot = a.body_pivot.lerp(b.body_pivot, w)
	knee_out = lerpf(a.knee_out, b.knee_out, w)
	elbow_out = lerpf(a.elbow_out, b.elbow_out, w)


static func _ang(a: Vector3, b: Vector3, w: float) -> Vector3:
	return Vector3(lerp_angle(a.x, b.x, w), lerp_angle(a.y, b.y, w), lerp_angle(a.z, b.z, w))


func reset() -> void:
	pelvis = Vector3(0, 0.94, 0)
	pelvis_rot = Vector3.ZERO
	spine_rot = Vector3.ZERO
	head_rot = Vector3.ZERO
	foot_l = Vector3(0.11, 0.08, 0.0)
	foot_r = Vector3(-0.11, 0.08, 0.0)
	toe_l = 0.0
	toe_r = 0.0
	hand_l = Vector3(0.24, 0.9, 0.02)
	hand_r = Vector3(-0.24, 0.9, 0.02)
	body_rot = Vector3.ZERO
	body_pivot = Vector3(0, 0.9, 0)
	knee_out = 0.12
	elbow_out = 0.6
