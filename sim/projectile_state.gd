class_name ProjectileState
extends RefCounted
## One projectile in flight. Plain integer data, cloned for rollback.
## Its shape and speed come from the firing move's ProjectileData.
## Every new field must be added to clone() and to_array() too.

## Unique per match, for views to track it across ticks.
var id: int = 0
## Fighter slot that fired it.
var owner: int = 0
## Id of the move that fired it, in the owner's FighterData.
var move: int = 0
## Centre of the projectile, milli-units.
var pos: Vector3i = Vector3i.ZERO
## Direction of travel (yaw index).
var facing: int = 0
## Ticks since it spawned (0 on the spawn tick).
var age: int = 0


func clone() -> ProjectileState:
	var c := ProjectileState.new()
	c.id = id
	c.owner = owner
	c.move = move
	c.pos = pos
	c.facing = facing
	c.age = age
	return c


func to_array() -> Array[int]:
	return [id, owner, move, pos.x, pos.y, pos.z, facing, age]
