class_name ProjectileViews
extends Node3D
## Draws every projectile in flight as a glowing sphere. Receives the sim's
## projectile list after every tick and interpolates each one between its last
## two ticks, matched by id. Never writes to the sim.

@export var color: Color = Color(0.35, 0.85, 1.0)

## Projectile id -> its mesh, last tick's position and this tick's position.
var _meshes: Dictionary = {}
var _prev: Dictionary = {}
var _cur: Dictionary = {}
var _material: StandardMaterial3D


func _ready() -> void:
	_material = StandardMaterial3D.new()
	_material.albedo_color = color
	_material.emission_enabled = true
	_material.emission = color
	_material.emission_energy_multiplier = 2.0


## Called by Match after each sim tick.
func push_state(sim: CombatSim) -> void:
	var alive: Dictionary = {}
	for p: ProjectileState in sim.projectiles:
		alive[p.id] = true
		var pos: Vector3 = FixedMath.to_vector3(p.pos)
		if not _meshes.has(p.id):
			_meshes[p.id] = _make_mesh(FixedMath.to_metres(sim.projectile_sphere(p).radius))
			_prev[p.id] = pos
		else:
			_prev[p.id] = _cur[p.id]
		_cur[p.id] = pos
	for id: int in _meshes.keys():
		if not alive.has(id):
			(_meshes[id] as MeshInstance3D).queue_free()
			_meshes.erase(id)
			_prev.erase(id)
			_cur.erase(id)


func _make_mesh(radius: float) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	var mesh := MeshInstance3D.new()
	mesh.mesh = sphere
	mesh.material_override = _material
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)
	return mesh


func _process(_delta: float) -> void:
	var t: float = Engine.get_physics_interpolation_fraction()
	for id: int in _meshes.keys():
		(_meshes[id] as MeshInstance3D).position = (_prev[id] as Vector3).lerp(_cur[id] as Vector3, t)
