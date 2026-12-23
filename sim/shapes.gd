class_name Shapes
extends RefCounted
## Hitbox/hurtbox shapes used by the sim, in integer milli-units.
## Built from the current state on demand; they are not stored in it.


## A hitbox.
class Sphere:
	var center: Vector3i
	var radius: int

	func _init(p_center: Vector3i, p_radius: int) -> void:
		center = p_center
		radius = p_radius


## A hurtbox: a vertical capsule whose lowest point is `base`.
class Capsule:
	var base: Vector3i
	var radius: int
	var height: int

	func _init(p_base: Vector3i, p_radius: int, p_height: int) -> void:
		base = p_base
		radius = p_radius
		height = p_height


## True if the sphere touches the vertical capsule. Integer math only:
## finds the closest point on the capsule's core segment and compares
## squared distances.
static func sphere_hits_capsule(sphere: Sphere, capsule: Capsule) -> bool:
	var seg_bottom: int = capsule.base.y + capsule.radius
	var seg_top: int = maxi(seg_bottom, capsule.base.y + capsule.height - capsule.radius)
	var dx: int = sphere.center.x - capsule.base.x
	var dy: int = sphere.center.y - clampi(sphere.center.y, seg_bottom, seg_top)
	var dz: int = sphere.center.z - capsule.base.z
	var reach: int = sphere.radius + capsule.radius
	return dx * dx + dy * dy + dz * dz <= reach * reach


## True if two spheres touch.
static func spheres_touch(a: Sphere, b: Sphere) -> bool:
	var d: Vector3i = a.center - b.center
	var reach: int = a.radius + b.radius
	return d.x * d.x + d.y * d.y + d.z * d.z <= reach * reach
