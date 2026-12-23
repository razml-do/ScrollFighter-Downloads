class_name PoseLibrary
extends RefCounted
## Placeholder poses for the Mannequin, and the choice of pose for a
## fighter's sim state. Presentation only: reads FighterState, never writes.
##
## A pose is a Dictionary: joint name -> Euler rotation (radians), plus
## &"root" (x = crouch drop as a fraction of body height). Missing joints are
## zero (limbs hanging straight down). The stance leads with the left side.
## Signs: +X on a limb joint swings it forward; on the spine/neck -X leans
## forward; spine -Y turns the left shoulder forward; shoulder +Z on the left
## arm (-Z on the right) brings the arm in across the body.

## An attack's wind-up is reached at this fraction of its startup; the rest
## of the startup moves part of the way into the strike.
const WINDUP_AT: float = 0.6


## Fighting stance: left foot and hand forward, hands up.
static func stance() -> Dictionary:
	return {
		&"root": Vector3(0.03, 0, 0),
		&"spine": Vector3(-0.08, -0.35, 0.0), &"neck": Vector3(0.05, 0.3, 0.0),
		&"shoulder_l": Vector3(0.55, 0.0, 0.25), &"elbow_l": Vector3(1.9, 0.0, 0.0),
		&"shoulder_r": Vector3(0.35, 0.0, -0.3), &"elbow_r": Vector3(2.2, 0.0, 0.0),
		&"hip_l": Vector3(0.3, 0.0, -0.08), &"knee_l": Vector3(-0.35, 0.0, 0.0),
		&"hip_r": Vector3(-0.3, 0.0, 0.08), &"knee_r": Vector3(-0.3, 0.0, 0.0),
	}


## Walking: the stance with the legs swinging; `phase` in radians.
static func walk(phase: float) -> Dictionary:
	var p: Dictionary = stance()
	var s: float = sin(phase)
	p[&"hip_l"] = Vector3(0.3 + 0.45 * s, 0.0, -0.08)
	p[&"hip_r"] = Vector3(-0.1 - 0.45 * s, 0.0, 0.08)
	p[&"knee_l"] = Vector3(-0.35 - 0.5 * maxf(0.0, -s), 0.0, 0.0)
	p[&"knee_r"] = Vector3(-0.3 - 0.5 * maxf(0.0, s), 0.0, 0.0)
	p[&"root"] = Vector3(0.03 + 0.012 * absf(cos(phase)), 0, 0)
	return p


## High guard: forearms up in front of the face.
static func guard() -> Dictionary:
	var p: Dictionary = stance()
	p[&"spine"] = Vector3(-0.12, -0.15, 0.0)
	p[&"neck"] = Vector3(0.15, 0.15, 0.0)
	p[&"shoulder_l"] = Vector3(1.0, 0.0, 0.45)
	p[&"elbow_l"] = Vector3(2.3, 0.0, 0.0)
	p[&"shoulder_r"] = Vector3(1.0, 0.0, -0.45)
	p[&"elbow_r"] = Vector3(2.3, 0.0, 0.0)
	p[&"root"] = Vector3(0.05, 0, 0)
	return p


## Rocked by a blocked hit: the guard, pushed back.
static func blockstun() -> Dictionary:
	var p: Dictionary = guard()
	p[&"spine"] = Vector3(0.12, -0.15, 0.0)
	p[&"neck"] = Vector3(0.0, 0.15, 0.0)
	return p


## Hit standing: head and chest snapped back, arms thrown out.
static func hitstun() -> Dictionary:
	return {
		&"root": Vector3(0.04, 0, 0),
		&"spine": Vector3(0.4, 0.1, 0.0), &"neck": Vector3(0.45, 0.0, 0.0),
		&"shoulder_l": Vector3(-0.2, 0.0, -0.6), &"elbow_l": Vector3(0.6, 0.0, 0.0),
		&"shoulder_r": Vector3(0.1, 0.0, 0.7), &"elbow_r": Vector3(0.8, 0.0, 0.0),
		&"hip_l": Vector3(0.15, 0.0, -0.08), &"knee_l": Vector3(-0.3, 0.0, 0.0),
		&"hip_r": Vector3(-0.35, 0.0, 0.08), &"knee_r": Vector3(-0.5, 0.0, 0.0),
	}


## In the air in hitstun (the view lays the body back): limp, limbs trailing.
static func juggled() -> Dictionary:
	return {
		&"spine": Vector3(0.15, 0.0, 0.0), &"neck": Vector3(0.3, 0.0, 0.0),
		&"shoulder_l": Vector3(0.6, 0.0, -1.1), &"elbow_l": Vector3(0.7, 0.0, 0.0),
		&"shoulder_r": Vector3(0.9, 0.0, 1.0), &"elbow_r": Vector3(0.5, 0.0, 0.0),
		&"hip_l": Vector3(0.35, 0.0, -0.15), &"knee_l": Vector3(-0.5, 0.0, 0.0),
		&"hip_r": Vector3(0.1, 0.0, 0.15), &"knee_r": Vector3(-0.2, 0.0, 0.0),
	}


## Splatted on a wall, back flat against it: arms flung out to the sides,
## head knocked back, legs hanging.
static func wall_splat() -> Dictionary:
	return {
		&"root": Vector3(0.02, 0, 0),
		&"spine": Vector3(0.12, 0.0, 0.0), &"neck": Vector3(0.35, 0.0, 0.0),
		&"shoulder_l": Vector3(0.0, 0.0, -1.35), &"elbow_l": Vector3(0.4, 0.0, 0.0),
		&"shoulder_r": Vector3(0.0, 0.0, 1.35), &"elbow_r": Vector3(0.4, 0.0, 0.0),
		&"hip_l": Vector3(0.2, 0.0, -0.15), &"knee_l": Vector3(-0.3, 0.0, 0.0),
		&"hip_r": Vector3(0.05, 0.0, 0.15), &"knee_r": Vector3(-0.15, 0.0, 0.0),
	}


## Hit a wall feet first: spread-eagled flat against it, face turned aside,
## arms and legs splayed in a star, quivering. `frame` drives the quiver.
static func wall_star(frame: int) -> Dictionary:
	var q: float = 0.06 * sin(frame * 0.9)
	return {
		&"root": Vector3(0.0, 0, 0),
		&"spine": Vector3(-0.05, 0.0, 0.0), &"neck": Vector3(0.1, 0.7, 0.0),
		&"shoulder_l": Vector3(0.0, 0.0, -2.3 + q), &"elbow_l": Vector3(0.25, 0.0, 0.0),
		&"shoulder_r": Vector3(0.0, 0.0, 2.3 - q), &"elbow_r": Vector3(0.25, 0.0, 0.0),
		&"hip_l": Vector3(0.0, 0.0, -0.5 - q), &"knee_l": Vector3(-0.1, 0.0, 0.0),
		&"hip_r": Vector3(0.0, 0.0, 0.5 + q), &"knee_r": Vector3(-0.1, 0.0, 0.0),
	}


## Hit a wall side on: barely standing on the leg away from the wall, the
## other leg hooked up, arms windmilling for balance. `frame` drives the
## flailing; `wall_on_left` says which side the wall is.
static func one_leg_teeter(frame: int, wall_on_left: bool) -> Dictionary:
	var s: float = sin(frame * 0.45)
	var c: float = cos(frame * 0.6)
	var p: Dictionary = {  # Wall on the left: standing on the right leg.
		&"root": Vector3(0.05, 0, 0),
		&"spine": Vector3(0.1 + 0.08 * s, 0.15 * c, 0.0), &"neck": Vector3(0.3, -0.3, 0.0),
		&"shoulder_l": Vector3(0.3 * c, 0.0, -1.9 + 0.3 * s), &"elbow_l": Vector3(0.5, 0.0, 0.0),
		&"shoulder_r": Vector3(0.6 * s, 0.0, 1.4 - 0.4 * c), &"elbow_r": Vector3(0.9, 0.0, 0.0),
		&"hip_l": Vector3(0.7 + 0.15 * c, 0.0, -0.35), &"knee_l": Vector3(-1.3, 0.0, 0.0),
		&"hip_r": Vector3(0.05, 0.0, 0.05), &"knee_r": Vector3(-0.2 - 0.1 * s, 0.0, 0.0),
	}
	return p if wall_on_left else mirror(p)


## Hit while staggering by a wall, `t` 0..1 through it: slammed back into the
## wall (head snapped back, arms flung up) until `press_end`, then the legs
## give and it slumps down, head dropping, arms limp.
static func wall_crumple(t: float, press_end: float) -> Dictionary:
	var pressed: Dictionary = {
		&"root": Vector3(0.05, 0, 0),
		&"spine": Vector3(0.25, 0.0, 0.0), &"neck": Vector3(0.55, 0.0, 0.0),
		&"shoulder_l": Vector3(0.3, 0.0, -1.8), &"elbow_l": Vector3(0.7, 0.0, 0.0),
		&"shoulder_r": Vector3(0.3, 0.0, 1.8), &"elbow_r": Vector3(0.7, 0.0, 0.0),
		&"hip_l": Vector3(0.2, 0.0, -0.15), &"knee_l": Vector3(-0.4, 0.0, 0.0),
		&"hip_r": Vector3(0.1, 0.0, 0.15), &"knee_r": Vector3(-0.3, 0.0, 0.0),
	}
	var slumped: Dictionary = {
		&"root": Vector3(0.32, 0, 0),
		&"spine": Vector3(-0.35, 0.1, 0.0), &"neck": Vector3(-0.45, 0.2, 0.0),
		&"shoulder_l": Vector3(0.15, 0.0, -0.35), &"elbow_l": Vector3(0.3, 0.0, 0.0),
		&"shoulder_r": Vector3(0.1, 0.0, 0.3), &"elbow_r": Vector3(0.4, 0.0, 0.0),
		&"hip_l": Vector3(1.3, 0.0, -0.2), &"knee_l": Vector3(-2.0, 0.0, 0.0),
		&"hip_r": Vector3(1.1, 0.0, 0.2), &"knee_r": Vector3(-1.8, 0.0, 0.0),
	}
	if t < press_end:
		return pressed
	return blend(pressed, slumped, clampf((t - press_end) / (1.0 - press_end) * 1.6, 0.0, 1.0))


## The same pose with left and right swapped.
static func mirror(pose: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for joint: StringName in pose:
		var name: String = String(joint)
		var v: Vector3 = pose[joint]
		if name.ends_with("_l"):
			out[StringName(name.trim_suffix("_l") + "_r")] = Vector3(v.x, -v.y, -v.z)
		elif name.ends_with("_r"):
			out[StringName(name.trim_suffix("_r") + "_l")] = Vector3(v.x, -v.y, -v.z)
		elif joint == &"root":
			out[joint] = v
		else:
			out[joint] = Vector3(v.x, -v.y, -v.z)
	return out


## Lying on the floor (the view lays the body flat).
static func lying() -> Dictionary:
	return {
		&"spine": Vector3(0.05, 0.0, 0.0), &"neck": Vector3(0.1, 0.4, 0.0),
		&"shoulder_l": Vector3(0.2, 0.0, -0.8), &"elbow_l": Vector3(0.3, 0.0, 0.0),
		&"shoulder_r": Vector3(0.0, 0.0, 0.6), &"elbow_r": Vector3(0.6, 0.0, 0.0),
		&"hip_l": Vector3(0.25, 0.0, -0.12), &"knee_l": Vector3(-0.5, 0.0, 0.0),
		&"hip_r": Vector3(0.0, 0.0, 0.1), &"knee_r": Vector3(-0.1, 0.0, 0.0),
	}


## A roll, `t` 0..1 through it: tucks in from lying, stays balled up with the
## arms reaching past the head and knees hugged in (loosening and tightening
## as it turns), then a ground roll opens back out to lying, and a tech roll
## plants its feet into a crouch and comes up into the stance.
static func roll(t: float, tech: bool) -> Dictionary:
	var w: float = sin(TAU * t * 2.0)  # Tightens and loosens twice a roll.
	var tuck: Dictionary = {
		&"root": Vector3(0.0, 0, 0),
		&"spine": Vector3(-0.6 - 0.1 * w, 0.0, 0.0), &"neck": Vector3(-0.5, 0.0, 0.0),
		&"shoulder_l": Vector3(1.9 + 0.4 * w, 0.0, 0.35), &"elbow_l": Vector3(1.2 - 0.3 * w, 0.0, 0.0),
		&"shoulder_r": Vector3(1.9 + 0.4 * w, 0.0, -0.35), &"elbow_r": Vector3(1.2 - 0.3 * w, 0.0, 0.0),
		&"hip_l": Vector3(1.9 + 0.15 * w, 0.0, -0.1), &"knee_l": Vector3(-2.3, 0.0, 0.0),
		&"hip_r": Vector3(1.8 - 0.15 * w, 0.0, 0.1), &"knee_r": Vector3(-2.3, 0.0, 0.0),
	}
	if t < 0.2:
		return blend(lying(), tuck, _ease(t / 0.2))
	if not tech:
		return tuck if t < 0.75 else blend(tuck, lying(), _ease((t - 0.75) / 0.25))
	var crouch: Dictionary = rising()
	crouch[&"spine"] = Vector3(-0.35, 0.0, 0.0)
	crouch[&"shoulder_l"] = Vector3(0.9, 0.0, 0.3)
	crouch[&"elbow_l"] = Vector3(1.6, 0.0, 0.0)
	crouch[&"hip_l"] = Vector3(1.3, 0.0, -0.1)
	crouch[&"hip_r"] = Vector3(1.0, 0.0, 0.1)
	if t < 0.6:
		return tuck
	if t < 0.85:
		return blend(tuck, crouch, _ease((t - 0.6) / 0.25))
	return blend(crouch, stance(), _ease((t - 0.85) / 0.15))


## Getting up: pushing up off one hand, legs gathered under.
static func rising() -> Dictionary:
	return {
		&"root": Vector3(0.15, 0, 0),
		&"spine": Vector3(-0.4, -0.2, 0.0), &"neck": Vector3(0.3, 0.0, 0.0),
		&"shoulder_l": Vector3(0.4, 0.0, -0.3), &"elbow_l": Vector3(0.2, 0.0, 0.0),
		&"shoulder_r": Vector3(0.9, 0.0, -0.3), &"elbow_r": Vector3(1.6, 0.0, 0.0),
		&"hip_l": Vector3(1.2, 0.0, 0.0), &"knee_l": Vector3(-1.8, 0.0, 0.0),
		&"hip_r": Vector3(0.2, 0.0, 0.0), &"knee_r": Vector3(-1.4, 0.0, 0.0),
	}


## Jumping: knees tucked.
static func airborne() -> Dictionary:
	var p: Dictionary = stance()
	p[&"hip_l"] = Vector3(1.1, 0.0, -0.1)
	p[&"knee_l"] = Vector3(-1.6, 0.0, 0.0)
	p[&"hip_r"] = Vector3(0.6, 0.0, 0.1)
	p[&"knee_r"] = Vector3(-1.4, 0.0, 0.0)
	return p


## Sidestep, `t` from 0 to 1 through the step: low and upright, guard kept
## up, the body leaning into the step while the legs push off and cross
## over, then settling back into the stance. `side` 1 = left, -1 = right.
static func sidestep(side: int, t: float) -> Dictionary:
	var p: Dictionary = stance()
	var s: float = float(side)
	var push: float = sin(clampf(t, 0.0, 1.0) * PI)  # 0 -> 1 -> 0 over the step.
	p[&"root"] = Vector3(0.08 * push + 0.03, 0, 0)
	p[&"pelvis"] = Vector3(0.0, 0.0, 0.18 * s * push)
	p[&"spine"] = Vector3(-0.05, -0.35, -0.22 * s * push)
	p[&"neck"] = Vector3(0.05, 0.3, 0.2 * s * push)
	# Guard up and tight.
	p[&"shoulder_l"] = Vector3(0.7, 0.0, 0.3)
	p[&"elbow_l"] = Vector3(2.1, 0.0, 0.0)
	p[&"shoulder_r"] = Vector3(0.6, 0.0, -0.3)
	p[&"elbow_r"] = Vector3(2.3, 0.0, 0.0)
	# The leading leg reaches out sideways, the other crosses after it.
	p[&"hip_l"] = Vector3(0.3, 0.0, -0.08 - 0.45 * push * maxf(s, 0.0) + 0.2 * push * maxf(-s, 0.0))
	p[&"hip_r"] = Vector3(-0.3, 0.0, 0.08 + 0.45 * push * maxf(-s, 0.0) - 0.2 * push * maxf(s, 0.0))
	p[&"knee_l"] = Vector3(-0.35 - 0.5 * push, 0.0, 0.0)
	p[&"knee_r"] = Vector3(-0.3 - 0.5 * push, 0.0, 0.0)
	return p


## Dashing: leaning into it, arms back.
static func dash() -> Dictionary:
	var p: Dictionary = stance()
	p[&"spine"] = Vector3(-0.45, -0.1, 0.0)
	p[&"neck"] = Vector3(-0.2, 0.1, 0.0)
	p[&"shoulder_l"] = Vector3(-0.6, 0.0, -0.2)
	p[&"elbow_l"] = Vector3(0.9, 0.0, 0.0)
	p[&"shoulder_r"] = Vector3(-0.7, 0.0, 0.2)
	p[&"elbow_r"] = Vector3(0.9, 0.0, 0.0)
	p[&"hip_l"] = Vector3(0.8, 0.0, -0.08)
	p[&"knee_l"] = Vector3(-0.8, 0.0, 0.0)
	p[&"hip_r"] = Vector3(-0.6, 0.0, 0.08)
	p[&"knee_r"] = Vector3(-0.5, 0.0, 0.0)
	p[&"root"] = Vector3(0.06, 0, 0)
	return p


## Transforming: arms raised, gathering power.
static func transforming() -> Dictionary:
	var p: Dictionary = stance()
	p[&"spine"] = Vector3(0.2, 0.0, 0.0)
	p[&"neck"] = Vector3(0.35, 0.0, 0.0)
	p[&"shoulder_l"] = Vector3(2.4, 0.0, -0.5)
	p[&"elbow_l"] = Vector3(0.4, 0.0, 0.0)
	p[&"shoulder_r"] = Vector3(2.4, 0.0, 0.5)
	p[&"elbow_r"] = Vector3(0.4, 0.0, 0.0)
	return p


## Knocked out, standing up again for nothing: the lying pose.
static func ko() -> Dictionary:
	return lying()


## Holding someone by the collar: both hands out in front at chest height.
static func grabbing() -> Dictionary:
	var p: Dictionary = stance()
	p[&"spine"] = Vector3(-0.15, 0.0, 0.0)
	p[&"neck"] = Vector3(0.05, 0.0, 0.0)
	p[&"shoulder_l"] = Vector3(1.35, 0.0, 0.15)
	p[&"elbow_l"] = Vector3(0.5, 0.0, 0.0)
	p[&"shoulder_r"] = Vector3(1.35, 0.0, -0.15)
	p[&"elbow_r"] = Vector3(0.5, 0.0, 0.0)
	return p


## Lifting the held opponent: arms up to shoulder height, leaning back.
static func lifting() -> Dictionary:
	var p: Dictionary = grabbing()
	p[&"root"] = Vector3(0.06, 0, 0)
	p[&"spine"] = Vector3(0.2, 0.0, 0.0)
	p[&"neck"] = Vector3(-0.1, 0.0, 0.0)
	p[&"shoulder_l"] = Vector3(2.1, 0.0, 0.15)
	p[&"elbow_l"] = Vector3(0.6, 0.0, 0.0)
	p[&"shoulder_r"] = Vector3(2.1, 0.0, -0.15)
	p[&"elbow_r"] = Vector3(0.6, 0.0, 0.0)
	p[&"knee_l"] = Vector3(-0.7, 0.0, 0.0)
	p[&"knee_r"] = Vector3(-0.6, 0.0, 0.0)
	return p


## The toss: a slam: bent over, arms driven down in front.
static func slamming() -> Dictionary:
	var p: Dictionary = stance()
	p[&"root"] = Vector3(0.1, 0, 0)
	p[&"spine"] = Vector3(-0.65, 0.0, 0.0)
	p[&"neck"] = Vector3(0.4, 0.0, 0.0)
	p[&"shoulder_l"] = Vector3(0.9, 0.0, 0.2)
	p[&"elbow_l"] = Vector3(0.1, 0.0, 0.0)
	p[&"shoulder_r"] = Vector3(0.9, 0.0, -0.2)
	p[&"elbow_r"] = Vector3(0.1, 0.0, 0.0)
	p[&"knee_l"] = Vector3(-0.8, 0.0, 0.0)
	return p


## Swinging someone round: arms out holding on, leaning back against the
## pull, knees bent.
static func swinging() -> Dictionary:
	var p: Dictionary = grabbing()
	p[&"root"] = Vector3(0.07, 0, 0)
	p[&"spine"] = Vector3(0.3, 0.0, 0.0)
	p[&"neck"] = Vector3(-0.15, 0.0, 0.0)
	p[&"shoulder_l"] = Vector3(1.45, 0.0, 0.05)
	p[&"elbow_l"] = Vector3(0.15, 0.0, 0.0)
	p[&"shoulder_r"] = Vector3(1.45, 0.0, -0.05)
	p[&"elbow_r"] = Vector3(0.15, 0.0, 0.0)
	p[&"hip_l"] = Vector3(0.45, 0.0, -0.15)
	p[&"knee_l"] = Vector3(-0.7, 0.0, 0.0)
	p[&"hip_r"] = Vector3(-0.15, 0.0, 0.15)
	p[&"knee_r"] = Vector3(-0.6, 0.0, 0.0)
	return p


## The thrower from the grab on: pull in and lift, hold them there until the
## release, swing round to the picked direction, slam, then back to the stance.
static func throwing(throw: MoveData, state: FighterState) -> Dictionary:
	var frame: int = state.state_frame
	var held: Dictionary = blend(grabbing(), lifting(), _ease(clampf(float(frame) / float(throw.throw_break_window), 0.0, 1.0)))
	if state.throw_release_frame == 0 or frame < state.throw_release_frame:
		return held
	var turns: bool = state.throw_toss_frame - state.throw_release_frame > 3
	if frame < state.throw_toss_frame:
		var t: float = float(frame - state.throw_release_frame + 1) / 4.0
		return blend(held, swinging(), _ease(clampf(t, 0.0, 1.0))) if turns else held
	var tossed: int = frame - state.throw_toss_frame + 1
	if tossed <= throw.throw_toss_frames:
		return blend(swinging() if turns else held, slamming(), _ease(float(tossed) / float(throw.throw_toss_frames)))
	var r: float = float(tossed - throw.throw_toss_frames) / float(maxi(1, throw.throw_recovery))
	return blend(slamming(), stance(), _ease(clampf(r, 0.0, 1.0)))


## The wind-up and strike poses of a move, by its move_name. Unknown moves
## get a generic lead-hand punch.
static func attack(move_name: StringName) -> Array[Dictionary]:
	var air: bool = move_name in [&"air_punch", &"air_kick", &"air_bolt"]
	var wind: Dictionary = airborne() if air else stance()
	var hit: Dictionary = airborne() if air else stance()
	match move_name:
		&"jab":
			wind[&"shoulder_l"] = Vector3(0.7, 0.0, 0.3)
			wind[&"elbow_l"] = Vector3(2.2, 0.0, 0.0)
			hit[&"spine"] = Vector3(-0.15, -0.55, 0.0)
			hit[&"shoulder_l"] = Vector3(1.55, 0.0, 0.2)
			hit[&"elbow_l"] = Vector3(0.05, 0.0, 0.0)
		&"punch_2":
			wind[&"spine"] = Vector3(-0.05, -0.5, 0.0)
			wind[&"shoulder_r"] = Vector3(0.2, 0.0, -0.2)
			wind[&"elbow_r"] = Vector3(2.4, 0.0, 0.0)
			hit[&"spine"] = Vector3(-0.2, 0.45, 0.0)
			hit[&"neck"] = Vector3(0.05, -0.3, 0.0)
			hit[&"shoulder_r"] = Vector3(1.55, 0.0, -0.2)
			hit[&"elbow_r"] = Vector3(0.05, 0.0, 0.0)
			hit[&"hip_r"] = Vector3(-0.45, 0.0, 0.08)
		&"punch_3":
			# Double-fist hammer: up overhead, then down.
			wind[&"spine"] = Vector3(0.25, 0.0, 0.0)
			wind[&"neck"] = Vector3(0.3, 0.0, 0.0)
			wind[&"shoulder_l"] = Vector3(2.9, 0.0, 0.3)
			wind[&"elbow_l"] = Vector3(0.9, 0.0, 0.0)
			wind[&"shoulder_r"] = Vector3(2.9, 0.0, -0.3)
			wind[&"elbow_r"] = Vector3(0.9, 0.0, 0.0)
			hit[&"root"] = Vector3(0.1, 0, 0)
			hit[&"spine"] = Vector3(-0.6, 0.0, 0.0)
			hit[&"neck"] = Vector3(0.3, 0.0, 0.0)
			hit[&"shoulder_l"] = Vector3(1.1, 0.0, 0.35)
			hit[&"elbow_l"] = Vector3(0.2, 0.0, 0.0)
			hit[&"shoulder_r"] = Vector3(1.1, 0.0, -0.35)
			hit[&"elbow_r"] = Vector3(0.2, 0.0, 0.0)
			hit[&"knee_l"] = Vector3(-0.8, 0.0, 0.0)
			hit[&"knee_r"] = Vector3(-0.7, 0.0, 0.0)
		&"launcher":
			# Rising uppercut with the lead hand: the cross leaves the left
			# side loaded, so it dips onto it, then the hips drive it up.
			wind[&"root"] = Vector3(0.13, 0, 0)
			wind[&"pelvis"] = Vector3(0.0, 0.35, 0.0)
			wind[&"spine"] = Vector3(-0.35, 0.45, 0.2)
			wind[&"neck"] = Vector3(0.25, -0.65, 0.0)
			wind[&"shoulder_l"] = Vector3(0.0, 0.0, 0.1)
			wind[&"elbow_l"] = Vector3(1.5, 0.0, 0.0)
			wind[&"hip_l"] = Vector3(0.75, 0.0, -0.08)
			wind[&"knee_l"] = Vector3(-1.15, 0.0, 0.0)
			wind[&"knee_r"] = Vector3(-0.8, 0.0, 0.0)
			hit[&"root"] = Vector3(-0.03, 0, 0)
			hit[&"pelvis"] = Vector3(0.0, -0.5, 0.0)
			hit[&"spine"] = Vector3(0.22, -0.4, -0.12)
			hit[&"neck"] = Vector3(0.1, 0.75, 0.0)
			hit[&"shoulder_l"] = Vector3(2.75, 0.0, 0.25)
			hit[&"elbow_l"] = Vector3(0.5, 0.0, 0.0)
			hit[&"shoulder_r"] = Vector3(0.1, 0.0, -0.2)
			hit[&"hip_l"] = Vector3(0.15, 0.0, -0.08)
			hit[&"knee_l"] = Vector3(-0.1, 0.0, 0.0)
			hit[&"hip_r"] = Vector3(-0.35, 0.0, 0.08)
			hit[&"knee_r"] = Vector3(-0.35, 0.0, 0.0)
		&"push_kick":
			# Thrust kick with the rear leg: the cross has already brought the
			# right side round, so the knee comes up through it and the hips
			# turn over behind the heel. The hip's Y undoes the pelvis turn,
			# keeping the leg on the target.
			wind[&"root"] = Vector3(0.05, 0, 0)
			wind[&"pelvis"] = Vector3(0.0, 0.3, 0.0)
			wind[&"spine"] = Vector3(-0.2, 0.15, 0.0)
			wind[&"neck"] = Vector3(0.1, -0.4, 0.0)
			wind[&"hip_r"] = Vector3(1.9, -0.3, 0.0)
			wind[&"knee_r"] = Vector3(-2.3, 0.0, 0.0)
			wind[&"hip_l"] = Vector3(0.25, 0.0, -0.08)
			wind[&"knee_l"] = Vector3(-0.5, 0.0, 0.0)
			hit[&"root"] = Vector3(0.01, 0, 0)
			hit[&"pelvis"] = Vector3(0.0, 0.75, 0.0)
			hit[&"spine"] = Vector3(0.45, 0.1, 0.0)
			hit[&"neck"] = Vector3(-0.3, -0.75, 0.0)
			hit[&"shoulder_l"] = Vector3(0.8, 0.0, 0.25)
			hit[&"shoulder_r"] = Vector3(-0.5, 0.0, 0.35)
			hit[&"elbow_r"] = Vector3(0.7, 0.0, 0.0)
			hit[&"hip_r"] = Vector3(1.9, -0.75, 0.0)
			hit[&"knee_r"] = Vector3(-0.03, 0.0, 0.0)
			hit[&"hip_l"] = Vector3(-0.15, 0.0, -0.08)
			hit[&"knee_l"] = Vector3(-0.15, 0.0, 0.0)
		&"hammer_kick":
			# Axe kick: the rear leg swings up straight overhead, then chops
			# down through the target, the body folding forward over it.
			wind[&"root"] = Vector3(0.02, 0, 0)
			wind[&"spine"] = Vector3(0.35, 0.1, 0.0)
			wind[&"neck"] = Vector3(-0.2, -0.1, 0.0)
			wind[&"shoulder_l"] = Vector3(0.4, 0.0, 0.6)
			wind[&"shoulder_r"] = Vector3(0.4, 0.0, -0.6)
			wind[&"hip_r"] = Vector3(2.6, 0.0, 0.05)
			wind[&"knee_r"] = Vector3(-0.15, 0.0, 0.0)
			wind[&"hip_l"] = Vector3(-0.1, 0.0, -0.08)
			wind[&"knee_l"] = Vector3(-0.15, 0.0, 0.0)
			hit[&"root"] = Vector3(0.08, 0, 0)
			hit[&"spine"] = Vector3(-0.45, 0.0, 0.0)
			hit[&"neck"] = Vector3(0.35, 0.0, 0.0)
			hit[&"shoulder_l"] = Vector3(-0.3, 0.0, 0.4)
			hit[&"shoulder_r"] = Vector3(-0.3, 0.0, -0.4)
			hit[&"hip_r"] = Vector3(0.9, 0.0, 0.05)
			hit[&"knee_r"] = Vector3(-0.1, 0.0, 0.0)
			hit[&"hip_l"] = Vector3(-0.2, 0.0, -0.08)
			hit[&"knee_l"] = Vector3(-0.6, 0.0, 0.0)
		&"kick":
			# Straight push kick with the rear leg, leaning back into it.
			wind[&"hip_r"] = Vector3(1.4, 0.0, 0.05)
			wind[&"knee_r"] = Vector3(-2.0, 0.0, 0.0)
			hit[&"spine"] = Vector3(0.3, 0.0, 0.0)
			hit[&"hip_r"] = Vector3(1.6, 0.0, 0.0)
			hit[&"knee_r"] = Vector3(-0.05, 0.0, 0.0)
			hit[&"hip_l"] = Vector3(-0.1, 0.0, -0.08)
			hit[&"knee_l"] = Vector3(-0.2, 0.0, 0.0)
		&"dash_uppercut":
			wind[&"root"] = Vector3(0.14, 0, 0)
			wind[&"spine"] = Vector3(-0.4, -0.3, 0.0)
			wind[&"shoulder_r"] = Vector3(0.1, 0.0, -0.2)
			wind[&"elbow_r"] = Vector3(1.9, 0.0, 0.0)
			wind[&"knee_l"] = Vector3(-1.1, 0.0, 0.0)
			wind[&"knee_r"] = Vector3(-1.0, 0.0, 0.0)
			hit[&"root"] = Vector3(-0.03, 0, 0)
			hit[&"spine"] = Vector3(0.2, 0.4, 0.0)
			hit[&"neck"] = Vector3(-0.2, -0.3, 0.0)
			hit[&"shoulder_r"] = Vector3(2.8, 0.0, -0.3)
			hit[&"elbow_r"] = Vector3(0.6, 0.0, 0.0)
			hit[&"knee_l"] = Vector3(-0.1, 0.0, 0.0)
			hit[&"hip_r"] = Vector3(-0.2, 0.0, 0.08)
		&"getup_kick":
			# Rising out of the knockdown into a low front kick.
			wind = rising()
			hit[&"spine"] = Vector3(0.2, 0.0, 0.0)
			hit[&"hip_r"] = Vector3(1.0, 0.0, 0.0)
			hit[&"knee_r"] = Vector3(-0.05, 0.0, 0.0)
		&"rising_dragon":
			# Coils right down over the rear fist, then spirals up behind it:
			# arm straight overhead, lead knee driven up. Hip Ys undo the
			# pelvis turn.
			wind[&"root"] = Vector3(0.2, 0, 0)
			wind[&"pelvis"] = Vector3(0.0, -0.35, 0.0)
			wind[&"spine"] = Vector3(-0.5, -0.4, -0.2)
			wind[&"neck"] = Vector3(0.45, 0.65, 0.0)
			wind[&"shoulder_r"] = Vector3(-0.1, 0.0, -0.1)
			wind[&"elbow_r"] = Vector3(1.4, 0.0, 0.0)
			wind[&"hip_l"] = Vector3(1.0, 0.35, -0.08)
			wind[&"knee_l"] = Vector3(-1.6, 0.0, 0.0)
			wind[&"hip_r"] = Vector3(0.2, 0.35, 0.08)
			wind[&"knee_r"] = Vector3(-1.4, 0.0, 0.0)
			hit[&"root"] = Vector3(-0.04, 0, 0)
			hit[&"pelvis"] = Vector3(0.0, 0.6, 0.0)
			hit[&"spine"] = Vector3(0.2, 0.5, 0.12)
			hit[&"neck"] = Vector3(0.25, -0.8, 0.0)
			hit[&"shoulder_l"] = Vector3(-0.35, 0.0, -0.2)
			hit[&"elbow_l"] = Vector3(1.3, 0.0, 0.0)
			hit[&"shoulder_r"] = Vector3(2.95, 0.0, -0.1)
			hit[&"elbow_r"] = Vector3(0.1, 0.0, 0.0)
			hit[&"hip_l"] = Vector3(1.5, -0.6, 0.0)
			hit[&"knee_l"] = Vector3(-1.9, 0.0, 0.0)
			hit[&"hip_r"] = Vector3(-0.25, 0.0, 0.05)
			hit[&"knee_r"] = Vector3(-0.3, 0.0, 0.0)
		&"focus_bolt":
			# Both palms pushed out.
			wind[&"spine"] = Vector3(0.0, -0.6, 0.0)
			wind[&"shoulder_l"] = Vector3(0.6, 0.0, 0.4)
			wind[&"elbow_l"] = Vector3(1.8, 0.0, 0.0)
			wind[&"shoulder_r"] = Vector3(0.4, 0.0, -0.2)
			wind[&"elbow_r"] = Vector3(1.8, 0.0, 0.0)
			hit[&"spine"] = Vector3(-0.1, 0.0, 0.0)
			hit[&"shoulder_l"] = Vector3(1.5, 0.0, 0.3)
			hit[&"elbow_l"] = Vector3(0.1, 0.0, 0.0)
			hit[&"shoulder_r"] = Vector3(1.5, 0.0, -0.3)
			hit[&"elbow_r"] = Vector3(0.1, 0.0, 0.0)
		&"ground_ring", &"fault_line":
			# Both fists driven into the floor.
			wind = transforming()
			hit[&"root"] = Vector3(0.3, 0, 0)
			hit[&"spine"] = Vector3(-0.9, 0.0, 0.0)
			hit[&"neck"] = Vector3(0.5, 0.0, 0.0)
			hit[&"shoulder_l"] = Vector3(1.0, 0.0, 0.2)
			hit[&"elbow_l"] = Vector3(0.1, 0.0, 0.0)
			hit[&"shoulder_r"] = Vector3(1.0, 0.0, -0.2)
			hit[&"elbow_r"] = Vector3(0.1, 0.0, 0.0)
			hit[&"hip_l"] = Vector3(1.2, 0.0, -0.2)
			hit[&"knee_l"] = Vector3(-1.9, 0.0, 0.0)
			hit[&"hip_r"] = Vector3(0.4, 0.0, 0.2)
			hit[&"knee_r"] = Vector3(-1.7, 0.0, 0.0)
		&"throw":
			# Reaching out with both hands (a whiffed grab).
			wind[&"shoulder_l"] = Vector3(0.6, 0.0, -0.3)
			wind[&"elbow_l"] = Vector3(1.2, 0.0, 0.0)
			wind[&"shoulder_r"] = Vector3(0.6, 0.0, 0.3)
			wind[&"elbow_r"] = Vector3(1.2, 0.0, 0.0)
			hit = grabbing()
			hit[&"spine"] = Vector3(-0.3, 0.0, 0.0)
		&"air_punch":
			wind[&"shoulder_l"] = Vector3(0.7, 0.0, 0.3)
			wind[&"elbow_l"] = Vector3(2.2, 0.0, 0.0)
			hit[&"spine"] = Vector3(-0.2, -0.55, 0.0)
			hit[&"shoulder_l"] = Vector3(1.6, 0.0, 0.2)
			hit[&"elbow_l"] = Vector3(0.05, 0.0, 0.0)
		&"air_kick":
			# Diving kick: lead leg stabbed down and forward.
			wind[&"hip_l"] = Vector3(1.6, 0.0, -0.1)
			wind[&"knee_l"] = Vector3(-2.1, 0.0, 0.0)
			hit[&"spine"] = Vector3(0.35, 0.0, 0.0)
			hit[&"shoulder_l"] = Vector3(-0.3, 0.0, -0.4)
			hit[&"shoulder_r"] = Vector3(-0.3, 0.0, 0.4)
			hit[&"hip_l"] = Vector3(0.75, 0.0, -0.05)
			hit[&"knee_l"] = Vector3(-0.05, 0.0, 0.0)
			hit[&"hip_r"] = Vector3(0.2, 0.0, 0.1)
			hit[&"knee_r"] = Vector3(-1.6, 0.0, 0.0)
		&"air_bolt":
			# Both palms pushed down and forward.
			wind[&"spine"] = Vector3(0.15, -0.6, 0.0)
			wind[&"shoulder_l"] = Vector3(0.6, 0.0, 0.4)
			wind[&"elbow_l"] = Vector3(1.8, 0.0, 0.0)
			wind[&"shoulder_r"] = Vector3(0.4, 0.0, -0.2)
			wind[&"elbow_r"] = Vector3(1.8, 0.0, 0.0)
			hit[&"spine"] = Vector3(-0.35, 0.0, 0.0)
			hit[&"neck"] = Vector3(0.3, 0.0, 0.0)
			hit[&"shoulder_l"] = Vector3(1.0, 0.0, 0.3)
			hit[&"elbow_l"] = Vector3(0.1, 0.0, 0.0)
			hit[&"shoulder_r"] = Vector3(1.0, 0.0, -0.3)
			hit[&"elbow_r"] = Vector3(0.1, 0.0, 0.0)
		&"burst":
			wind = guard()
			hit[&"spine"] = Vector3(0.25, 0.0, 0.0)
			hit[&"neck"] = Vector3(0.4, 0.0, 0.0)
			hit[&"shoulder_l"] = Vector3(1.2, 0.0, -1.3)
			hit[&"elbow_l"] = Vector3(0.1, 0.0, 0.0)
			hit[&"shoulder_r"] = Vector3(1.2, 0.0, 1.3)
			hit[&"elbow_r"] = Vector3(0.1, 0.0, 0.0)
		_:
			hit[&"shoulder_l"] = Vector3(1.55, 0.0, 0.2)
			hit[&"elbow_l"] = Vector3(0.05, 0.0, 0.0)
	return [wind, hit]


## The pose for an attack on frame `frame` of `move` (frames from 1): into
## the wind-up over most of the startup, partway into the strike by its last
## startup frame, the strike while active, then back to the stance over the
## recovery. Winds up from `from` if given (the last hit of a string), else
## from the stance.
static func attack_pose(move: MoveData, frame: int, from: Dictionary = {}) -> Dictionary:
	var poses: Array[Dictionary] = attack(move.move_name)
	var wind: Dictionary = poses[0]
	var hit: Dictionary = poses[1]
	var rest: Dictionary = airborne() if move.air_move else stance()
	if frame <= move.startup:
		var t: float = float(frame) / float(maxi(1, move.startup))
		if t < WINDUP_AT:
			return blend(rest if from.is_empty() else from, wind, _ease(t / WINDUP_AT))
		return blend(wind, hit, 0.5 * (t - WINDUP_AT) / (1.0 - WINDUP_AT))
	if frame <= move.startup + move.active:
		return hit
	if move.is_rising():
		return _rising_recovery(move, frame, hit)
	var r: float = float(frame - move.startup - move.active) / float(maxi(1, move.recovery))
	return blend(hit, rest, _ease(clampf(r, 0.0, 1.0)))


## After a rising move's strike: holds it to the top, falls with the legs
## under it, lands in a deep crouch and stays there a moment, wide open, then
## stands back up.
static func _rising_recovery(move: MoveData, frame: int, hit: Dictionary) -> Dictionary:
	var fall: Dictionary = airborne()
	fall[&"spine"] = Vector3(-0.2, -0.1, 0.0)
	fall[&"shoulder_l"] = Vector3(0.5, 0.0, -0.7)
	fall[&"elbow_l"] = Vector3(0.8, 0.0, 0.0)
	fall[&"shoulder_r"] = Vector3(1.0, 0.0, 0.7)
	fall[&"elbow_r"] = Vector3(0.8, 0.0, 0.0)
	fall[&"knee_l"] = Vector3(-1.0, 0.0, 0.0)
	fall[&"hip_l"] = Vector3(0.6, 0.0, -0.1)
	fall[&"hip_r"] = Vector3(0.2, 0.0, 0.1)
	fall[&"knee_r"] = Vector3(-0.8, 0.0, 0.0)
	var land: Dictionary = rising()
	land[&"root"] = Vector3(0.2, 0, 0)
	land[&"spine"] = Vector3(-0.6, 0.0, 0.0)
	land[&"neck"] = Vector3(0.1, 0.0, 0.0)
	land[&"shoulder_r"] = Vector3(0.6, 0.0, 0.3)
	land[&"elbow_r"] = Vector3(0.5, 0.0, 0.0)
	var strike_end: int = move.startup + move.active
	var air_end: int = move.last_air_frame()
	if frame <= air_end:
		var t: float = float(frame - strike_end) / float(maxi(1, air_end - strike_end))
		return blend(hit, fall, _ease(clampf((t - 0.25) / 0.6, 0.0, 1.0)))
	var r: float = float(frame - air_end) / float(maxi(1, move.landing_recovery))
	if r < 0.2:
		return blend(fall, land, _ease(r / 0.2))
	return blend(land, stance(), _ease(clampf((r - 0.55) / 0.45, 0.0, 1.0)))


## Each joint of `a` moved `t` of the way to `b` (keys of either).
static func blend(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out: Dictionary = {}
	for key: StringName in a.keys():
		out[key] = (a[key] as Vector3).lerp(b.get(key, Vector3.ZERO), t)
	for key: StringName in b.keys():
		if not a.has(key):
			out[key] = Vector3.ZERO.lerp(b[key], t)
	return out


static func _ease(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)
