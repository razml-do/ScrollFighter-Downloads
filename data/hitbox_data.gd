class_name HitboxData
extends Resource
## A spherical hitbox. Its offset is measured from the fighter's feet
## and is rotated by the fighter's facing.
## Units: milli-units (1000 = 1 m).

## Distance in front of the fighter.
@export var forward: int = 800
## Height above the fighter's feet.
@export var up: int = 1200
@export_range(1, 5000) var radius: int = 350
