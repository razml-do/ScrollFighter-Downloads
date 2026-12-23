class_name OnlinePanel
extends PanelContainer
## The F10 panel for online play: host (wait for a friend) or join (their
## address), with the port and input delay. Frees the mouse while open.
## Only calls Match's host / join / leave; never touches the sim.

var match_node: Match

var _address: LineEdit
var _port: SpinBox
var _delay: SpinBox
var _host_button: Button
var _join_button: Button
var _leave_button: Button
var _status: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	custom_minimum_size = Vector2(420, 0)
	visible = false
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	var title := Label.new()
	title.text = "Online (F10 to close)"
	title.add_theme_font_size_override("font_size", 20)
	box.add_child(title)

	_address = LineEdit.new()
	_address.placeholder_text = "friend's address (to join), e.g. 100.64.0.2"
	_address.text = "127.0.0.1"
	box.add_child(_row("Address", _address))
	_port = _spin(1024, 65535, NetLink.DEFAULT_PORT)
	box.add_child(_row("Port (UDP)", _port))
	_delay = _spin(0, 8, 2)
	_delay.tooltip_text = "Frames of input delay. Higher = fewer rollbacks, less responsive. 2 is a good start."
	box.add_child(_row("Input delay", _delay))

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	box.add_child(buttons)
	_host_button = _button("Host", func() -> void: match_node.host_online(int(_port.value), int(_delay.value)))
	_join_button = _button("Join", func() -> void:
			match_node.join_online(_address.text.strip_edges(), int(_port.value), int(_delay.value)))
	_leave_button = _button("Leave / cancel", func() -> void: match_node.leave_online())
	for b: Button in [_host_button, _join_button, _leave_button]:
		buttons.add_child(b)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(400, 0)
	box.add_child(_status)
	var help := Label.new()
	help.text = ("The host shares their address (LAN IP, or a VPN address like Tailscale / Radmin)."
			+ " Over the internet without a VPN the host must forward the UDP port."
			+ " Both players need the same version of the game.")
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.custom_minimum_size = Vector2(400, 0)
	help.add_theme_font_size_override("font_size", 12)
	help.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
	box.add_child(help)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_online"):
		visible = not visible
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if visible else Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not visible or match_node == null or match_node.net == null:
		return
	var net: NetLink = match_node.net
	var busy: bool = net.is_active()
	_host_button.disabled = busy
	_join_button.disabled = busy
	_leave_button.disabled = not busy
	_status.text = net.status_text if net.status_text != "" else "offline"


func _row(label_text: String, control: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label_text
	l.custom_minimum_size = Vector2(110, 0)
	row.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	return row


func _spin(lo: int, hi: int, value: int) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.value = value
	return s


func _button(text: String, pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(pressed)
	return b
