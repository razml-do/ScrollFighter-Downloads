class_name ProjectileData
extends Resource
## A projectile fired by a move. It spawns on the move's first active frame,
## flies straight along the fighter's facing at a fixed speed (sinking by
## `drop` per tick, if any), and vanishes
## when it hits a fighter, meets another fighter's projectile, leaves the
## arena or runs out of lifetime. Its damage, stun, chip and mana come from
## the move that fired it.
## Units: milli-units (1000 = 1 m), ticks at 60 Hz.

## Spawn point, measured from the fighter's feet and rotated by its facing.
@export var forward: int = 700
@export var up: int = 1100
@export_range(1, 5000) var radius: int = 350
## Milli-units per tick. 160 = 9.6 m/s.
@export_range(1, 2000) var speed: int = 160
## Milli-units per tick it sinks while flying (0 = flies level). It
## vanishes when it reaches the floor.
@export_range(0, 2000) var drop: int = 0
## Ticks before it fizzles out on its own.
@export_range(1, 600) var lifetime: int = 90
