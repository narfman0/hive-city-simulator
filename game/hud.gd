class_name HiveHud
extends CanvasLayer
## The spike's interface: figures, deck and speed controls, overlays, build tools, and what is
## under the pointer. Built in code; it only reports choices through signals.

signal tool_picked(id: String)
signal overlay_picked(id: String)
signal speed_picked(speed: int)
signal deck_stepped(by: int)
signal exterior_toggled

const TOOLS: Array = [
	["inspect", "Inspect"], ["floor", "Floor"], ["hab", "Hab"], ["manufactory", "Manufactory"],
	["pump", "Pump"], ["riser", "Riser"], ["cistern", "Cistern"], ["stack", "Stack"],
	["stack_wide", "Trunk stack"], ["chute", "Chute"], ["reclaimer", "Reclaimer"],
	["column", "Column"], ["column_heavy", "Heavy column"], ["bulldoze", "Bulldoze"],
]
const OVERLAY_NAMES := {"none": "None", "stench": "Stench", "water": "Water", "sewage": "Sewage", "structure": "Structure"}
const SPEEDS: Array = [[0, "Pause"], [1, "1x"], [4, "4x"], [16, "16x"]]

var _stats: Label
var _deck: Label
var _hover: Label
var _events: Label
var _tool_buttons := {}
var _overlay_buttons := {}
var _speed_buttons := {}


func _init() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var top_left := _panel(root, Control.PRESET_TOP_LEFT, Vector2(12, 12))
	var title := Label.new()
	title.text = "HIVE CITY SIMULATOR"
	title.add_theme_font_size_override("font_size", 18)
	top_left.add_child(title)
	_stats = Label.new()
	top_left.add_child(_stats)

	var top_right := _panel(root, Control.PRESET_TOP_RIGHT, Vector2(-12, 12))
	_deck = Label.new()
	_deck.add_theme_font_size_override("font_size", 18)
	top_right.add_child(_deck)
	var deck_row := HBoxContainer.new()
	top_right.add_child(deck_row)
	_button(deck_row, "Deck up", func() -> void: deck_stepped.emit(1))
	_button(deck_row, "Deck down", func() -> void: deck_stepped.emit(-1))
	_button(deck_row, "Outside", func() -> void: exterior_toggled.emit())
	var speed_row := HBoxContainer.new()
	top_right.add_child(speed_row)
	for s: Array in SPEEDS:
		var b := _button(speed_row, s[1], func() -> void: speed_picked.emit(s[0]))
		b.toggle_mode = true
		_speed_buttons[s[0]] = b
	var ov_label := Label.new()
	ov_label.text = "Overlay"
	top_right.add_child(ov_label)
	var ov_row := HBoxContainer.new()
	top_right.add_child(ov_row)
	for id: String in HiveView.OVERLAYS:
		var b := _button(ov_row, OVERLAY_NAMES[id], func() -> void: overlay_picked.emit(id))
		b.toggle_mode = true
		_overlay_buttons[id] = b
	_events = Label.new()
	_events.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_events.custom_minimum_size = Vector2(330, 0)
	_events.add_theme_color_override("font_color", Color(1.0, 0.7, 0.5))
	top_right.add_child(_events)

	var bottom := _panel(root, Control.PRESET_CENTER_BOTTOM, Vector2(0, -12))
	var tools := HBoxContainer.new()
	bottom.add_child(tools)
	for t: Array in TOOLS:
		var b := _button(tools, t[1], func() -> void: tool_picked.emit(t[0]))
		b.toggle_mode = true
		_tool_buttons[t[0]] = b
	var help := Label.new()
	help.text = "WASD pan   Q/E turn   R/F tilt   wheel zoom   PgUp/PgDn deck   Tab outside   Space pause   1-5 overlays"
	help.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
	help.add_theme_font_size_override("font_size", 12)
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bottom.add_child(help)

	var bottom_left := _panel(root, Control.PRESET_BOTTOM_LEFT, Vector2(12, -96))
	_hover = Label.new()
	_hover.custom_minimum_size = Vector2(300, 84)
	bottom_left.add_child(_hover)
	show_hover("")


func _panel(root: Control, preset: Control.LayoutPreset, offset: Vector2) -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.06, 0.82)
	style.border_color = Color(0.45, 0.33, 0.18)
	style.set_border_width_all(1)
	style.set_content_margin_all(10)
	style.set_corner_radius_all(3)
	panel.add_theme_stylebox_override("panel", style)
	root.add_child(panel)
	panel.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE)
	panel.position += offset
	match preset:
		Control.PRESET_TOP_RIGHT:
			panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		Control.PRESET_BOTTOM_LEFT:
			panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
		Control.PRESET_CENTER_BOTTOM:
			panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
			panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	panel.add_child(box)
	return box


func _button(parent: Control, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	parent.add_child(b)
	return b


static func _n(v: float) -> String:
	if v >= 1000000.0:
		return "%.1fM" % (v / 1000000.0)
	if v >= 10000.0:
		return "%.0fk" % (v / 1000.0)
	if v >= 1000.0:
		return "%.1fk" % (v / 1000.0)
	return "%.0f" % v


func show_state(hv: Hive, focus: int, exterior: bool, tool: String, overlay: String, speed: int) -> void:
	var s := hv.stats
	var refuse := 0.0
	var effluent := 0.0
	var smog := 0.0
	for y in maxi(hv.top, hv.loose_top) + 1:
		var f := hv.deck_filth(y)
		refuse += f[0]
		effluent += f[1]
		smog += f[2]
	var demand := float(s.get("water_demand", 0.0))
	var served := float(s.get("water_served", 0.0))
	_stats.text = "Tick %d    People %s    Goods made %s\nWater %s of %s (%d%%)    Pump work %s\nLoose filth: refuse %s, effluent %s, smog %s\nIn the sump: %s    Worst column %d%%" % [
		hv.tick_no, _n(float(s.get("pop", 0.0))), _n(hv.goods_total),
		_n(served), _n(demand), int(100.0 * served / demand) if demand > 0.0 else 100, _n(hv.energy),
		_n(refuse), _n(effluent), _n(smog), _n(hv.deck_filth(0)[1]), int(hv.max_stress * 100.0),
	]
	_deck.text = "Outside view" if exterior else "Deck %d of %d built%s" % [focus, hv.top, "  (sump)" if focus == 0 else ""]
	for id: String in _tool_buttons:
		(_tool_buttons[id] as Button).button_pressed = id == tool
	for id: String in _overlay_buttons:
		(_overlay_buttons[id] as Button).button_pressed = id == overlay
	for sp: int in _speed_buttons:
		(_speed_buttons[sp] as Button).button_pressed = sp == speed
	var lines: Array[String] = []
	var count := 0
	var i := hv.events.size() - 1
	while i >= 0 and lines.size() < 4:
		var e := hv.events[i]
		# Fold a run of floor sections falling in one tick into one line.
		if e["type"] == "slab_fell":
			count = 1
			while i > 0 and hv.events[i - 1]["type"] == "slab_fell" and hv.events[i - 1]["tick"] == e["tick"]:
				i -= 1
				count += 1
			lines.append("Tick %d: %d floor sections fell on deck %d." % [e["tick"], count, hv.cell_y(e["cell"])])
		else:
			lines.append("Tick %d: %s" % [e["tick"], e["text"]])
		i -= 1
	_events.text = "\n".join(lines)


func show_hover(text: String) -> void:
	_hover.text = text
	(_hover.get_parent().get_parent() as Control).visible = text != ""
