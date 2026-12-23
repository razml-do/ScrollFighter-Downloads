class_name DebugBoxes
extends MeshInstance3D
## Draws every fighter's hurtbox (blue) and active hitbox and projectiles (red) as wireframes,
## straight from the sim's current tick, on top of everything else.
## Shapes are drawn at exact tick positions, so while moving they may lead
## the smoothed capsule mesh by up to one tick. F1 toggles the overlay.

const HURTBOX_COLOR: Color = Color(0.2, 0.7, 1.0)
const HITBOX_COLOR: Color = Color(1.0, 0.15, 0.15)
const SEGMENTS: int = 24

@export var match_node: Match

var _mesh := ImmediateMesh.new()


func _ready() -> void:
	# Starts hidden with the `-- --no-overlay` user argument (for recordings).
	if OS.get_cmdline_user_args().has("--no-overlay"):
		visible = false
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.no_depth_test = true
	material.render_priority = 10
	material_override = material


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_debug"):
		visible = not visible


func _process(_delta: float) -> void:
	_mesh.clear_surfaces()
	if not visible or match_node == null or match_node.sim == null:
		return
	var sim: CombatSim = match_node.sim
	if sim.fighters.is_empty():
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for i: int in sim.fighters.size():
		if sim.fighters[i].state != FighterState.State.KO:  # KO'd fighters can't be hit.
			_draw_capsule(sim.hurtbox_of(i), HURTBOX_COLOR)
		var hitbox: Shapes.Sphere = sim.active_hitbox_of(i)
		if hitbox != null:
			_draw_sphere(hitbox, HITBOX_COLOR)
	for p: ProjectileState in sim.projectiles:
		_draw_sphere(sim.projectile_sphere(p), HITBOX_COLOR)
	_mesh.surface_end()


func _draw_capsule(capsule: Shapes.Capsule, color: Color) -> void:
	var base: Vector3 = FixedMath.to_vector3(capsule.base)
	var r: float = FixedMath.to_metres(capsule.radius)
	var h: float = FixedMath.to_metres(capsule.height)
	var bottom: Vector3 = base + Vector3.UP * r
	var top: Vector3 = base + Vector3.UP * (h - r)
	# Rings where the cylinder meets the end caps.
	_draw_arc(bottom, Vector3.RIGHT, Vector3.BACK, r, 0.0, TAU, color)
	_draw_arc(top, Vector3.RIGHT, Vector3.BACK, r, 0.0, TAU, color)
	# Side lines and end-cap arcs in two vertical planes.
	for axis: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		_line(bottom + axis * r, top + axis * r, color)
		_line(bottom - axis * r, top - axis * r, color)
		_draw_arc(top, axis, Vector3.UP, r, 0.0, PI, color)
		_draw_arc(bottom, axis, Vector3.DOWN, r, 0.0, PI, color)


func _draw_sphere(sphere: Shapes.Sphere, color: Color) -> void:
	var c: Vector3 = FixedMath.to_vector3(sphere.center)
	var r: float = FixedMath.to_metres(sphere.radius)
	_draw_arc(c, Vector3.RIGHT, Vector3.BACK, r, 0.0, TAU, color)
	_draw_arc(c, Vector3.RIGHT, Vector3.UP, r, 0.0, TAU, color)
	_draw_arc(c, Vector3.BACK, Vector3.UP, r, 0.0, TAU, color)


## Arc around `center` in the plane of unit vectors `u` and `v`, from angle a0 to a1.
func _draw_arc(center: Vector3, u: Vector3, v: Vector3, radius: float, a0: float, a1: float,
		color: Color) -> void:
	var steps: int = maxi(2, ceili(SEGMENTS * (a1 - a0) / TAU))
	var prev: Vector3 = center + (u * cos(a0) + v * sin(a0)) * radius
	for s: int in range(1, steps + 1):
		var a: float = lerpf(a0, a1, float(s) / float(steps))
		var p: Vector3 = center + (u * cos(a) + v * sin(a)) * radius
		_line(prev, p, color)
		prev = p


func _line(a: Vector3, b: Vector3, color: Color) -> void:
	_mesh.surface_set_color(color)
	_mesh.surface_add_vertex(a)
	_mesh.surface_set_color(color)
	_mesh.surface_add_vertex(b)
