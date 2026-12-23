class_name OnlinePanel
extends PanelContainer
## The F10 panel for online play: host (wait for a friend) or join (their
## address), with the port and input delay. Shows this PC's own address (VPN
## first) to give to a friend. Frees the mouse while open.
## Only calls Match's host / join / leave; never touches the sim.

## Names of VPN network adapters, lower case.
const VPN_NAMES: Array[String] = ["hamachi", "radmin", "tailscale", "zerotier"]

var match_node: Match

var _own_label: Label
var _own_address: LineEdit
var _copy_button: Button
var _address: LineEdit
var _port: SpinBox
var _delay: SpinBox
var _host_button: Button
var _join_button: Button
var _leave_button: Button
var _status: Label


func _ready() -> void:
	# Offsets too: anchors alone would leave it at the top-left corner.
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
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

	_own_address = LineEdit.new()
	_own_address.editable = false
	_own_address.placeholder_text = "no network found"
	var own_row: HBoxContainer = _row("Your address", _own_address)
	_own_label = own_row.get_child(0) as Label
	_copy_button = _button("Copy", _copy_own_address)
	own_row.add_child(_copy_button)
	box.add_child(own_row)
	_refresh_own_address()

	_address = LineEdit.new()
	_address.placeholder_text = "friend's address (to join), e.g. 100.64.0.2"
	_address.text = "127.0.0.1"
	box.add_child(_row("Friend's address", _address))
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
	help.text = ("The host clicks Host and sends \"Your address\" to their friend, who types it in and clicks Join."
			+ " Both must be in the same VPN network (Hamachi, Radmin, Tailscale) or on the same LAN."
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
		if visible:
			_refresh_own_address()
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


## Looks the address up again (the VPN may have been started since).
func _refresh_own_address() -> void:
	var found: Array[String] = find_own_address(IP.get_local_interfaces())
	_own_address.text = found[0]
	_own_label.text = "Your %s address" % found[1] if found[1] != "" else "Your address"
	_copy_button.text = "Copy"
	_copy_button.disabled = found[0] == ""


func _copy_own_address() -> void:
	DisplayServer.clipboard_set(_own_address.text)
	_copy_button.text = "Copied"


## The address a friend should join, and what kind it is ("VPN" or "LAN"),
## from IP.get_local_interfaces(). A VPN's wins; ["", ""] if there is none.
static func find_own_address(interfaces: Array[Dictionary]) -> Array[String]:
	var lan: String = ""
	for adapter: Dictionary in interfaces:
		var adapter_name: String = str(adapter["friendly"]).to_lower()
		var is_vpn: bool = VPN_NAMES.any(func(n: String) -> bool: return adapter_name.contains(n))
		for address: String in adapter["addresses"]:
			# IPv4 only, without loopback and unconfigured adapters.
			if address.contains(":") or address.begins_with("127.") or address.begins_with("169.254."):
				continue
			if is_vpn:
				return [address, "VPN"]
			if lan == "":
				lan = address
	return [lan, "LAN" if lan != "" else ""]


func _row(label_text: String, control: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label_text
	l.custom_minimum_size = Vector2(150, 0)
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
