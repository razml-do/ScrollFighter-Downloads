class_name DebugHud
extends Control
## Training HUD, built in code. Read-only: it reads the sim and Match's
## training settings, and never writes to them.
## - Top corners: one panel per fighter (HP and mana bars, burst, form, wins,
##   and the current state and frame in small text).
## - Top centre: round number, and the KO countdown.
## - Under each fighter panel: the combo that fighter is landing (damage above
##   the hit count), staying up a moment after the combo ends.
## - Bottom left: the dummy's training settings and their F-keys.
## - Centre: the move list, shown or hidden with F8; the online panel (F10).
## - Online: the training panel shows the connection (ping, delay, rollbacks).

@export var match_node: Match

const NAMES: Array[String] = ["P1", "Dummy"]
const HP_COLOR := Color(0.85, 0.25, 0.2)
const MANA_COLOR := Color(0.25, 0.5, 0.95)
const DIM := Color(0.7, 0.7, 0.7)
const MOVE_LIST: Array[Array] = [
	["Basics", [
		["U / I", "punch / kick"], ["O", "block (aim with direction)"],
		["Space", "jump"], ["K", "dash"], ["J", "special (bolt)"],
		["J+K", "burst (when hit, once a round)"]]],
	["Sidestep", [
		["K+U / K+I", "sidestep left / right (beats moves already coming)"]]],
	["Strings", [
		["U, U, U", "launcher"], ["U, U, I", "hammer kick (down)"], ["K, then U", "dash launcher"],
		["K, then I", "dash push kick"],
		["U+I", "rising dragon (anti-air, risky)"]]],
	["Throws", [
		["U+J", "grab, then WASD: throw that way"], ["U+J", "when grabbed: break it, quickly"]]],
	["In the air (once each)", [
		["U / I", "air punch / kick"], ["K", "air dash"], ["J", "air bolt (angled down)"]]],
	["Knocked down", [
		["O", "stand (+ direction: step)"], ["WASD", "roll"], ["I", "get-up kick"],
		["K on landing", "tech roll"]]],
	["Exo-core", [
		["L", "transform (K during it: form 2)"], ["L+J", "Ground Ring (20 mana)"],
		["L+K", "Fault Line (20 mana)"]]],
	["On a wall splat", [
		["I or K, then I", "splats a standing opponent near a wall"],
		["hit from front", "pinned, slides down (launchers too)"], ["hit from side", "peels off into a juggle"],
		["U, U, I", "hammer kick slams it down"]]],
]

var _fighter_panels: Array[Dictionary] = []
## Per fighter slot: the display of the combo that fighter is TAKING, shown on
## the attacker's side.
var _combo_displays: Array[Dictionary] = []
var _round_label: Label
var _banner_label: Label
## Throws: "pick a direction" while the player holds someone, "THROW BROKEN".
var _throw_label: Label
var _throw_break_linger: float = 0.0
var _last_states: Array[int] = [0, 0]
var _training_label: RichTextLabel
var _move_list: PanelContainer
var _move_hint: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i: int in NAMES.size():
		_fighter_panels.append(_build_fighter_panel(i == 1))
		_combo_displays.append(_build_combo_display(i == 0))
	_build_round_display()
	_build_training_panel()
	_build_move_list()
	var online := OnlinePanel.new()
	online.match_node = match_node
	add_child(online)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_move_list"):
		_move_list.visible = not _move_list.visible
		_move_hint.visible = not _move_list.visible
		(_training_label.get_parent() as Control).visible = not _move_list.visible


func _process(delta: float) -> void:
	if match_node == null or match_node.sim == null:
		return
	var sim: CombatSim = match_node.sim
	for i: int in mini(sim.fighters.size(), _fighter_panels.size()):
		_update_fighter_panel(_fighter_panels[i], sim, i)
	for i: int in mini(sim.fighters.size(), _combo_displays.size()):
		_update_combo_display(_combo_displays[i], sim.fighters[i], delta)
	_round_label.text = "Round %d" % sim.round_number
	_banner_label.visible = sim.round_end_timer > 0
	if _banner_label.visible:
		_banner_label.text = "K.O.   next round in %.1f s" % (sim.round_end_timer / float(Match.TICK_RATE))
	_update_throw_label(sim, delta)
	_update_training_panel()


# --- Fighter panels ---------------------------------------------------------

func _build_fighter_panel(right_side: bool) -> Dictionary:
	var panel: PanelContainer = _panel()
	panel.custom_minimum_size = Vector2(360, 0)
	if right_side:
		panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		panel.offset_left = -16 - 360
		panel.offset_right = -16
	else:
		panel.offset_left = 16
		panel.offset_right = 16 + 360
	panel.offset_top = 12
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	panel.add_child(box)

	var header := HBoxContainer.new()
	box.add_child(header)
	var name_label: Label = _label(18)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(name_label)
	var wins_label: Label = _label(16)
	header.add_child(wins_label)

	var hp: Array = _bar_row(box, "HP", HP_COLOR)
	var mana: Array = _bar_row(box, "MP", MANA_COLOR)
	var status: Label = _label(14)
	box.add_child(status)
	var state: Label = _label(13, DIM)
	box.add_child(state)
	return {"name": name_label, "wins": wins_label, "hp_bar": hp[0], "hp_text": hp[1],
			"mana_bar": mana[0], "mana_text": mana[1], "status": status, "state": state}


## A row "label [bar] value"; returns [bar, value label].
func _bar_row(parent: Container, title: String, color: Color) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var t: Label = _label(14, DIM)
	t.text = title
	t.custom_minimum_size = Vector2(26, 0)
	row.add_child(t)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override("background", _box(Color(0, 0, 0, 0.5), 3))
	bar.add_theme_stylebox_override("fill", _box(color, 3))
	row.add_child(bar)
	var value: Label = _label(14)
	value.custom_minimum_size = Vector2(80, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	return [bar, value]


func _update_fighter_panel(p: Dictionary, sim: CombatSim, i: int) -> void:
	var f: FighterState = sim.fighters[i]
	var d: FighterData = sim.data_for(i)
	(p["name"] as Label).text = match_node.fighter_name(i)
	(p["wins"] as Label).text = "wins %d" % sim.wins[i]
	var hp_bar: ProgressBar = p["hp_bar"]
	hp_bar.max_value = d.max_hp
	hp_bar.value = f.hp
	(p["hp_text"] as Label).text = "%d / %d" % [f.hp, d.max_hp]
	var mana_bar: ProgressBar = p["mana_bar"]
	mana_bar.max_value = d.max_mana
	mana_bar.value = f.mana
	(p["mana_text"] as Label).text = "%d / %d" % [f.mana, d.max_mana]
	var core: ExoCoreData = d.exo_core(f.exo_form)
	(p["status"] as Label).text = "Burst %s      Form: %s" % [
			"ready" if f.burst_available else "used", core.display_name if core != null else "neutral"]
	var state_name: String = String(FighterState.State.keys()[f.state]).capitalize()
	if f.state == FighterState.State.ATTACK and d.get_move(f.move) != null:
		state_name += " - " + String(d.get_move(f.move).move_name)
	(p["state"] as Label).text = "%s   (frame %d)" % [state_name, f.state_frame]


# --- Combo counter ---------------------------------------------------------

## How long the last combo stays on screen after it ends, in seconds.
const COMBO_LINGER: float = 1.5
const THROW_BREAK_LINGER: float = 1.0
const COMBO_COLOR := Color(1, 0.85, 0.3)
const COUNTER_COLOR := Color(0.4, 0.85, 1)
const PUNISH_COLOR := Color(1, 0.35, 0.3)


func _build_combo_display(right_side: bool) -> Dictionary:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", -6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if right_side:
		box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		box.offset_left = -24
		box.offset_right = -24
	else:
		box.offset_left = 24
		box.offset_right = 24
	box.offset_top = 160
	box.visible = false
	add_child(box)
	var align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_RIGHT if right_side else HORIZONTAL_ALIGNMENT_LEFT
	var opened: Label = _label(30, COUNTER_COLOR)
	opened.add_theme_constant_override("outline_size", 6)
	opened.horizontal_alignment = align
	box.add_child(opened)
	var damage: Label = _label(22, Color(1, 0.55, 0.45))
	damage.horizontal_alignment = align
	box.add_child(damage)
	var hits: Label = _label(48, COMBO_COLOR)
	hits.add_theme_constant_override("outline_size", 8)
	hits.horizontal_alignment = align
	box.add_child(hits)
	return {"box": box, "opened": opened, "damage": damage, "hits": hits, "linger": 0.0, "opened_linger": 0.0, "last_hits": 0}


## `target` is the fighter taking the combo. The hit count shows from the
## 2nd hit on; COUNTER / PUNISH shows from the first hit of a combo opened
## that way, for as long as the combo lasts and a moment after.
func _update_combo_display(c: Dictionary, target: FighterState, delta: float) -> void:
	var box: Control = c["box"]
	var opened: Label = c["opened"]
	var hits_shown: bool = target.combo_hits >= 2
	if target.combo_hits > 0 and target.combo_opened != FighterState.OPENED_NORMAL:
		if c["last_hits"] == 0:
			var counter: bool = target.combo_opened == FighterState.OPENED_COUNTER
			opened.text = "COUNTER" if counter else "PUNISH"
			opened.add_theme_color_override("font_color", COUNTER_COLOR if counter else PUNISH_COLOR)
		c["opened_linger"] = COMBO_LINGER
	elif target.combo_hits > 0:
		c["opened_linger"] = 0.0
	else:
		c["opened_linger"] = maxf(0.0, c["opened_linger"] - delta)
	c["last_hits"] = target.combo_hits
	opened.visible = c["opened_linger"] > 0.0
	(c["damage"] as Label).visible = hits_shown or c["linger"] > 0.0
	(c["hits"] as Label).visible = (c["damage"] as Label).visible
	if hits_shown:
		(c["damage"] as Label).text = "%d damage" % target.combo_damage
		(c["hits"] as Label).text = "%d hits" % target.combo_hits
		c["linger"] = COMBO_LINGER
	elif c["linger"] > 0.0:
		c["linger"] = maxf(0.0, c["linger"] - delta)
	var fade: float = maxf(c["linger"], c["opened_linger"])
	box.visible = hits_shown or fade > 0.0
	box.modulate.a = 1.0 if target.combo_hits > 0 else minf(1.0, fade / 0.4)  # Fades out at the end.


# --- Round display ----------------------------------------------------------

func _build_round_display() -> void:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.offset_top = 14
	box.alignment = BoxContainer.ALIGNMENT_BEGIN
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_round_label = _label(20)
	_round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_round_label)
	_banner_label = _label(28, Color(1, 0.85, 0.3))
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_banner_label)
	_throw_label = _label(26, COUNTER_COLOR)
	_throw_label.add_theme_constant_override("outline_size", 6)
	_throw_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_throw_label)


func _update_throw_label(sim: CombatSim, delta: float) -> void:
	_throw_break_linger = maxf(0.0, _throw_break_linger - delta)
	for i: int in mini(sim.fighters.size(), _last_states.size()):
		var now: int = sim.fighters[i].state
		if _last_states[i] == FighterState.State.THROWN and now == FighterState.State.BLOCKSTUN:
			_throw_break_linger = THROW_BREAK_LINGER
		_last_states[i] = now
	var me: FighterState = sim.fighters[match_node.local_index if match_node.is_online() else 0]
	var holding: bool = me.state == FighterState.State.THROW and me.throw_release_frame == 0
	_throw_label.visible = holding or _throw_break_linger > 0.0
	_throw_label.text = "WASD: throw direction" if holding else "THROW BROKEN"


# --- Training panel ---------------------------------------------------------

func _build_training_panel() -> void:
	var panel: PanelContainer = _panel()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_left = 16
	panel.offset_bottom = -16
	panel.offset_top = -16
	add_child(panel)
	_training_label = RichTextLabel.new()
	_training_label.bbcode_enabled = true
	_training_label.fit_content = true
	_training_label.scroll_active = false
	_training_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_training_label.add_theme_font_size_override("normal_font_size", 14)
	_training_label.add_theme_font_size_override("bold_font_size", 15)
	_training_label.custom_minimum_size = Vector2(300, 0)
	panel.add_child(_training_label)


func _update_training_panel() -> void:
	var m: Match = match_node
	if m.is_online():
		_update_online_panel(m)
		return
	var rows: Array[Array] = [
		["F1", "Hitbox overlay", ""],
		["F2", "Dummy blocks", _on_off(m.dummy_blocks)],
		["F3", "Dummy bursts", _on_off(m.dummy_bursts)],
		["F4", "Dummy jabs you", _on_off(m.dummy_attacks)],
		["F5", "Damage", _on_off(m.sim.damage_enabled)],
		["F6", "When down", Match.WAKEUP_NAMES[m.dummy_wakeup]],
		["F7", "Dummy breaks throws", _on_off(m.dummy_breaks_throws)],
		["F8", "Move list", ""],
		["F9", "CPU opponent", _on_off(m.cpu_opponent)],
		["F10", "Online", m.net.status_text if m.net != null and m.net.is_active() else ""],
	]
	_show_rows("[b]Training[/b]", rows, m.online_message)


## Online: the shared setting, the keys that still work, and the connection.
func _update_online_panel(m: Match) -> void:
	var s: RollbackSession = m.session
	var rows: Array[Array] = [
		["F1", "Hitbox overlay", ""],
		["F5", "Damage (shared)", _on_off(m.sim.damage_enabled)],
		["F8", "Move list", ""],
		["F10", "Online panel (leave)", ""],
	]
	var info: String = "ping %d ms   delay %d   rollbacks %d (max %d frames)   waits %d" % [
			m.net.ping_ms(), s.input_delay, s.rollbacks, s.max_rollback, s.stalls]
	if m.net.desync_frame >= 0:
		info += "\n[color=#ff6060]DESYNC at frame %d: the two games differ from here (the log still records).[/color]" % m.net.desync_frame
	_show_rows("[b]Online: P%d (you) vs P%d[/b]" % [m.local_index + 1, 2 - m.local_index], rows, info)


func _show_rows(title: String, rows: Array[Array], footer: String) -> void:
	var lines: PackedStringArray = [title]
	for r: Array in rows:
		var value: String = r[2]
		if value == "on":
			value = "[color=#7ee07e]on[/color]"
		elif value == "off":
			value = "[color=#888888]off[/color]"
		lines.append("[color=#ffd75e]%s[/color]  %s  %s" % [r[0], r[1], value])
	if footer != "":
		lines.append("[color=#aaaaaa]%s[/color]" % footer)
	var text: String = "\n".join(lines)
	if _training_label.text != text:
		_training_label.text = text


func _on_off(value: bool) -> String:
	return "on" if value else "off"


# --- Move list --------------------------------------------------------------

func _build_move_list() -> void:
	_move_list = _panel()
	_move_list.set_anchors_preset(Control.PRESET_CENTER)
	_move_list.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_move_list.grow_vertical = Control.GROW_DIRECTION_BOTH
	_move_list.visible = false
	add_child(_move_list)
	# Sections in columns: two, two, then the rest.
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 32)
	_move_list.add_child(columns)
	var grid: GridContainer
	for s: int in MOVE_LIST.size():
		var section: Array = MOVE_LIST[s]
		if s == 0 or s == 2 or s == 4:
			grid = GridContainer.new()
			grid.columns = 2
			grid.add_theme_constant_override("h_separation", 12)
			grid.add_theme_constant_override("v_separation", 2)
			columns.add_child(grid)
		else:
			grid.add_child(_spacer())
			grid.add_child(_spacer())
		var title: Label = _label(15, Color(1, 0.85, 0.37))
		title.text = section[0]
		grid.add_child(title)
		grid.add_child(Control.new())
		for entry: Array in section[1]:
			var keys: Label = _label(14)
			keys.text = entry[0]
			grid.add_child(keys)
			var what: Label = _label(14, DIM)
			what.text = entry[1]
			grid.add_child(what)

	_move_hint = _label(14, DIM)
	_move_hint.text = "F8  move list"
	_move_hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_move_hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_move_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_move_hint.offset_right = -16
	_move_hint.offset_bottom = -12
	_move_hint.offset_left = -16
	_move_hint.offset_top = -12
	add_child(_move_hint)


# --- Helpers ----------------------------------------------------------------

func _panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var style: StyleBoxFlat = _box(Color(0.05, 0.06, 0.08, 0.72), 6)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", style)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return panel


func _spacer() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, 8)
	return c


func _box(color: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	return style


func _label(font_size: int, color: Color = Color.WHITE) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
