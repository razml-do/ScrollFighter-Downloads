class_name ExoCoreData
extends Resource
## An exo-core: a form the fighter transforms into by tapping the Core button.
## Transforming costs time, not mana, and can be interrupted by a hit. Once
## transformed the fighter stays in that form for the rest of the round
## (no switching), with drawbacks that pay for its power. Equipped through
## FighterData.exo_cores (form 1, form 2).
## Units: ticks at 60 Hz.

@export var display_name: String = ""

@export_group("Transformation")
## Length of the transformation. The fighter is rooted and can't act or
## block; a hit cancels it and the form isn't gained.
@export_range(1, 300) var transform_frames: int = 45
## From this frame of the transformation on, the chosen form is shown to the
## opponent and can no longer be changed.
@export_range(1, 300) var reveal_frame: int = 22

@export_group("Abilities")
## Core + Special Attack while transformed.
@export var ability_1: MoveData
## Core + Special Movement while transformed.
@export var ability_2: MoveData

@export_group("Drawbacks while transformed")
## One mana is lost every this many ticks (0 = no drain).
@export_range(0, 600) var mana_drain_interval: int = 60
## Damage and chip damage taken, in percent of normal (100 = unchanged).
@export_range(100, 300) var damage_taken_percent: int = 115


## The ability for a PRESS_EXO_1 / PRESS_EXO_2 press, or null.
func ability_for(pressed: int) -> MoveData:
	if (pressed & InputFrame.PRESS_EXO_1) != 0 and ability_1 != null:
		return ability_1
	if (pressed & InputFrame.PRESS_EXO_2) != 0 and ability_2 != null:
		return ability_2
	return null


func abilities() -> Array[MoveData]:
	var out: Array[MoveData] = []
	for move: MoveData in [ability_1, ability_2]:
		if move != null:
			out.append(move)
	return out
