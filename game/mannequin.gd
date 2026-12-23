class_name Mannequin
extends Node3D
## Placeholder fighter body: a jointed figure of primitive meshes, posed by
## setting joint rotations. Presentation only (it never reads or writes the
## sim). Its origin is the body's centre (half its height above the feet),
## so the view can tilt and lay it down around that point. Faces -Z.
##
## Joints hang their limbs straight down (-Y) at rotation zero. A positive X
## rotation swings a hanging limb forward (toward -Z); for the spine and
## neck, which point up, a negative X rotation leans forward.

## Joint names, the keys of a pose (see PoseLibrary).
const JOINTS: Array[StringName] = [
	&"pelvis", &"spine", &"neck",
	&"shoulder_l", &"elbow_l", &"shoulder_r", &"elbow_r",
	&"hip_l", &"knee_l", &"hip_r", &"knee_r",
]

var _joints: Dictionary[StringName, Node3D] = {}
## The whole figure, offset by a pose's root drop (crouching).
var _root: Node3D
var _height: float = 1.8
var _material: StandardMaterial3D
var _dark: StandardMaterial3D


## Builds the figure for a body `height` metres tall, `radius` metres wide.
func build(height: float, radius: float) -> void:
	_height = height
	_material = StandardMaterial3D.new()
	_dark = StandardMaterial3D.new()
	_dark.albedo_color = Color(0.12, 0.12, 0.14)
	var h: float = height
	var w: float = radius
	_root = Node3D.new()
	add_child(_root)

	# Pelvis just above the middle; everything else hangs off it.
	var pelvis := _joint(_root, &"pelvis", Vector3(0.0, 0.03 * h, 0.0))
	_box(pelvis, Vector3(0.75 * w, 0.08 * h, 0.4 * w), Vector3(0.0, 0.0, 0.0))

	var spine := _joint(pelvis, &"spine", Vector3(0.0, 0.03 * h, 0.0))
	_box(spine, Vector3(0.85 * w, 0.27 * h, 0.45 * w), Vector3(0.0, 0.14 * h, 0.0))
	var neck := _joint(spine, &"neck", Vector3(0.0, 0.29 * h, 0.0))
	_sphere(neck, 0.065 * h, Vector3(0.0, 0.07 * h, 0.0), _material)
	# A dark visor shows which way the head faces.
	_box(neck, Vector3(0.09 * h, 0.03 * h, 0.03 * h), Vector3(0.0, 0.075 * h, -0.055 * h), _dark)

	for side: String in ["l", "r"]:
		var x: float = (-1.0 if side == "l" else 1.0)
		var shoulder := _joint(spine, StringName("shoulder_" + side), Vector3(x * 0.6 * w, 0.26 * h, 0.0))
		_limb(shoulder, 0.17 * h, 0.05 * h)
		var elbow := _joint(shoulder, StringName("elbow_" + side), Vector3(0.0, -0.17 * h, 0.0))
		_limb(elbow, 0.15 * h, 0.045 * h)
		_sphere(elbow, 0.045 * h, Vector3(0.0, -0.17 * h, 0.0), _dark)  # Fist.

		var hip := _joint(pelvis, StringName("hip_" + side), Vector3(x * 0.28 * w, -0.03 * h, 0.0))
		_limb(hip, 0.23 * h, 0.065 * h)
		var knee := _joint(hip, StringName("knee_" + side), Vector3(0.0, -0.23 * h, 0.0))
		_limb(knee, 0.22 * h, 0.055 * h)
		_box(knee, Vector3(0.05 * h, 0.035 * h, 0.13 * h), Vector3(0.0, -0.235 * h, -0.03 * h), _dark)  # Foot.


## Colours the body (the fists, feet and visor stay dark).
func set_color(color: Color) -> void:
	if _material != null:
		_material.albedo_color = color


## Applies a pose: joint name -> Euler rotation (radians), plus &"root":
## x = how far the body drops (fraction of its height, for crouching).
func apply(pose: Dictionary) -> void:
	for joint: StringName in JOINTS:
		_joints[joint].rotation = pose.get(joint, Vector3.ZERO)
	var root: Vector3 = pose.get(&"root", Vector3.ZERO)
	_root.position = Vector3(0.0, -root.x * _height, 0.0)


func _joint(parent: Node3D, joint_name: StringName, at: Vector3) -> Node3D:
	var j := Node3D.new()
	j.name = String(joint_name)
	j.position = at
	parent.add_child(j)
	_joints[joint_name] = j
	return j


## A limb segment hanging down from `joint`, `length` long.
func _limb(joint: Node3D, length: float, radius: float) -> void:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = maxf(length + radius, 2.0 * radius)
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = _material
	m.position = Vector3(0.0, -length * 0.5, 0.0)
	joint.add_child(m)


func _box(parent: Node3D, size: Vector3, at: Vector3, material: StandardMaterial3D = null) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = material if material != null else _material
	m.position = at
	parent.add_child(m)


func _sphere(parent: Node3D, radius: float, at: Vector3, material: StandardMaterial3D) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = 2.0 * radius
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = material
	m.position = at
	parent.add_child(m)
