class_name FixedMath
extends RefCounted
## Integer math for the deterministic simulation.
##
## Distances are milli-units (SCALE per metre). Yaw is an index from 0 to
## YAW_STEPS - 1, using Godot's convention: yaw 0 faces -Z, and increasing
## yaw turns counter-clockwise seen from above (same as rotation.y).
## Trig values are scaled by TRIG_ONE.

const SCALE: int = 1000
const YAW_STEPS: int = 1024
const YAW_MASK: int = YAW_STEPS - 1
const YAW_QUARTER: int = 256
const YAW_HALF: int = 512
const TRIG_ONE: int = 65536

## sin for the first quarter turn (0..YAW_QUARTER inclusive); the rest comes
## from symmetry, so sin and cos are exactly symmetric.
## Built from float sin() once at startup and rounded to ints. A platform
## difference could only matter if a value landed within ~1e-12 of .5;
## if cross-platform rollback ever shows a desync, bake this table as a const.
static var _quarter_sin: PackedInt32Array = _build_quarter_sin()


static func _build_quarter_sin() -> PackedInt32Array:
	var table := PackedInt32Array()
	table.resize(YAW_QUARTER + 1)
	for i: int in YAW_QUARTER + 1:
		table[i] = roundi(sin(float(i) * TAU / float(YAW_STEPS)) * float(TRIG_ONE))
	return table


static func wrap_yaw(yaw: int) -> int:
	return yaw & YAW_MASK


static func sin_q(yaw: int) -> int:
	var y: int = yaw & YAW_MASK
	if y <= YAW_QUARTER:
		return _quarter_sin[y]
	if y <= YAW_HALF:
		return _quarter_sin[YAW_HALF - y]
	if y <= YAW_HALF + YAW_QUARTER:
		return -_quarter_sin[y - YAW_HALF]
	return -_quarter_sin[YAW_STEPS - y]


static func cos_q(yaw: int) -> int:
	return sin_q(yaw + YAW_QUARTER)


## Integer square root: the largest r with r * r <= value (0 for value <= 0).
## Exact and deterministic (Newton's method on ints).
@warning_ignore("integer_division")
static func isqrt(value: int) -> int:
	if value <= 0:
		return 0
	var x: int = value
	var y: int = (x + 1) / 2
	while y < x:
		x = y
		y = (x + value / x) / 2
	return x


## value * trig / TRIG_ONE, truncated toward zero (symmetric for +/- values).
@warning_ignore("integer_division")
static func mul_trig(value: int, trig: int) -> int:
	return (value * trig) / TRIG_ONE


## X component of a vector of `length` pointing along `yaw`.
static func forward_x(yaw: int, length: int) -> int:
	return -mul_trig(length, sin_q(yaw))


## Z component of a vector of `length` pointing along `yaw`.
static func forward_z(yaw: int, length: int) -> int:
	return -mul_trig(length, cos_q(yaw))


## The yaw pointing along (x, z) on the floor, or `fallback` for a zero
## vector. Integer only: picks the yaw step whose direction has the largest
## dot product with the vector (scans all steps; used rarely, e.g. on a burst).
static func yaw_toward(x: int, z: int, fallback: int) -> int:
	if x == 0 and z == 0:
		return wrap_yaw(fallback)
	var best: int = 0
	var best_dot: int = -(1 << 62)
	for yaw: int in YAW_STEPS:
		var dot: int = -sin_q(yaw) * x - cos_q(yaw) * z
		if dot > best_dot:
			best_dot = dot
			best = yaw
	return best


## Shortest signed turn from `from` to `to`, in [-YAW_HALF, YAW_HALF).
static func yaw_delta(from: int, to: int) -> int:
	var d: int = (to - from) & YAW_MASK
	if d >= YAW_HALF:
		d -= YAW_STEPS
	return d


## Turns `current` toward `target` by at most `max_step` steps.
static func turn_toward(current: int, target: int, max_step: int) -> int:
	var d: int = yaw_delta(current, target)
	if absi(d) <= max_step:
		return wrap_yaw(target)
	return wrap_yaw(current + signi(d) * max_step)


# --- Conversions for the presentation layer only. Never call these from sim code. ---

static func to_metres(value: int) -> float:
	return float(value) / float(SCALE)


static func to_vector3(v: Vector3i) -> Vector3:
	return Vector3(v) / float(SCALE)


static func yaw_to_radians(yaw: int) -> float:
	return float(yaw & YAW_MASK) * TAU / float(YAW_STEPS)


static func radians_to_yaw(radians: float) -> int:
	return wrap_yaw(roundi(radians * float(YAW_STEPS) / TAU))
