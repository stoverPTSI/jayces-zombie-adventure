class_name TouchControls
extends Control

signal interact_pressed
signal reload_pressed

var enabled := false
var move_vec := Vector2.ZERO # x: -1..1 right, y: -1..1 up
var last_dir := Vector2.RIGHT

var attack_held := false
var dig_held := false
var jump_held := false
var world_touch_active := false
var world_touch_pos := Vector2.ZERO

var interact_label := ""
var show_reload := false
var ui_exclusion_rects: Array[Rect2] = []

var _joy_finger := -1
var _attack_finger := -1
var _dig_finger := -1
var _jump_finger := -1
var _action_finger := -1
var _reload_finger := -1
var _world_finger := -1
var _pulse := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_pulse += delta
	if visible and enabled:
		queue_redraw()


func has_active_world_or_pad_touch() -> bool:
	return (
		_joy_finger != -1
		or _attack_finger != -1
		or _dig_finger != -1
		or _jump_finger != -1
		or _action_finger != -1
		or _reload_finger != -1
		or _world_finger != -1
	)


func reset_touches() -> void:
	_joy_finger = -1
	_attack_finger = -1
	_dig_finger = -1
	_jump_finger = -1
	_action_finger = -1
	_reload_finger = -1
	_world_finger = -1
	move_vec = Vector2.ZERO
	attack_held = false
	dig_held = false
	jump_held = false
	world_touch_active = false
	queue_redraw()


func _get_layout() -> Dictionary:
	var w := size.x
	var h := size.y
	if w <= 10.0 or h <= 10.0:
		var vs := get_viewport().get_visible_rect().size
		w = vs.x
		h = vs.y
	return {
		"joy_center": Vector2(108.0, h - 122.0),
		"joy_radius": 66.0,
		"joy_knob_r": 26.0,
		"joy_hit_r": 92.0,
		"attack_center": Vector2(w - 92.0, h - 108.0),
		"attack_r": 46.0,
		"dig_center": Vector2(w - 192.0, h - 86.0),
		"dig_r": 38.0,
		"jump_center": Vector2(w - 186.0, h - 176.0),
		"jump_r": 32.0,
		"action_center": Vector2(w - 88.0, h - 208.0),
		"action_r": 38.0,
		"reload_center": Vector2(w - 258.0, h - 134.0),
		"reload_r": 27.0,
	}


func _hits_ui_exclusion(pos: Vector2) -> bool:
	for rect in ui_exclusion_rects:
		if rect.has_point(pos):
			return true
	return false


func _input(event: InputEvent) -> void:
	if not visible or not enabled:
		return

	if event is InputEventScreenTouch:
		var te := event as InputEventScreenTouch
		var pos := te.position
		var idx := te.index
		var lay := _get_layout()

		if te.pressed:
			if _hits_ui_exclusion(pos):
				return

			if _joy_finger == -1 and pos.distance_to(lay["joy_center"]) <= float(lay["joy_hit_r"]):
				_joy_finger = idx
				_update_joy(pos, lay)
				get_viewport().set_input_as_handled()
				return

			if _attack_finger == -1 and pos.distance_to(lay["attack_center"]) <= float(lay["attack_r"]) + 8.0:
				_attack_finger = idx
				attack_held = true
				get_viewport().set_input_as_handled()
				return

			if _dig_finger == -1 and pos.distance_to(lay["dig_center"]) <= float(lay["dig_r"]) + 8.0:
				_dig_finger = idx
				dig_held = true
				get_viewport().set_input_as_handled()
				return

			if _jump_finger == -1 and pos.distance_to(lay["jump_center"]) <= float(lay["jump_r"]) + 8.0:
				_jump_finger = idx
				jump_held = true
				get_viewport().set_input_as_handled()
				return

			if interact_label != "" and _action_finger == -1 and pos.distance_to(lay["action_center"]) <= float(lay["action_r"]) + 8.0:
				_action_finger = idx
				interact_pressed.emit()
				get_viewport().set_input_as_handled()
				return

			if show_reload and _reload_finger == -1 and pos.distance_to(lay["reload_center"]) <= float(lay["reload_r"]) + 8.0:
				_reload_finger = idx
				reload_pressed.emit()
				get_viewport().set_input_as_handled()
				return

			if _world_finger == -1:
				_world_finger = idx
				world_touch_active = true
				world_touch_pos = pos
				get_viewport().set_input_as_handled()
		else:
			if idx == _joy_finger:
				_joy_finger = -1
				move_vec = Vector2.ZERO
			elif idx == _attack_finger:
				_attack_finger = -1
				attack_held = false
			elif idx == _dig_finger:
				_dig_finger = -1
				dig_held = false
			elif idx == _jump_finger:
				_jump_finger = -1
				jump_held = false
			elif idx == _action_finger:
				_action_finger = -1
			elif idx == _reload_finger:
				_reload_finger = -1
			elif idx == _world_finger:
				_world_finger = -1
				world_touch_active = false

	elif event is InputEventScreenDrag:
		var de := event as InputEventScreenDrag
		if de.index == _joy_finger:
			_update_joy(de.position, _get_layout())
			get_viewport().set_input_as_handled()
		elif de.index == _world_finger:
			world_touch_pos = de.position
			get_viewport().set_input_as_handled()


func _update_joy(pos: Vector2, lay: Dictionary) -> void:
	var center: Vector2 = lay["joy_center"]
	var outer_r: float = lay["joy_radius"]
	var delta := pos - center
	var dist := delta.length()
	var norm := Vector2.ZERO
	if dist > 0.001:
		var clamped := minf(dist, outer_r) / outer_r
		if clamped >= 0.15:
			norm = (delta / dist) * clamped
	# Convert screen Y-down to game Y-up
	move_vec = Vector2(norm.x, -norm.y)
	if move_vec.length() > 0.22:
		last_dir = move_vec.normalized()


func _draw() -> void:
	if not visible or not enabled:
		return
	var lay := _get_layout()
	var font := ThemeDB.fallback_font

	# Left virtual thumbstick
	var jc: Vector2 = lay["joy_center"]
	var jr: float = lay["joy_radius"]
	var kr: float = lay["joy_knob_r"]
	var joy_active := _joy_finger != -1
	draw_circle(jc, jr, Color(0.06, 0.09, 0.15, 0.56 if joy_active else 0.40))
	draw_arc(jc, jr, 0.0, TAU, 40, Color(0.75, 0.88, 1.0, 0.65 if joy_active else 0.38), 2.5, true)
	var knob_pos := jc + Vector2(move_vec.x, -move_vec.y) * (jr - kr * 0.65)
	draw_circle(knob_pos, kr, Color(0.95, 0.98, 1.0, 0.72 if joy_active else 0.48))
	draw_arc(knob_pos, kr, 0.0, TAU, 28, Color(0.22, 0.88, 1.0, 0.90 if joy_active else 0.50), 2.0, true)

	# ATTACK button
	_draw_btn(
		lay["attack_center"],
		lay["attack_r"],
		"ATTACK",
		Color(0.94, 0.32, 0.22),
		attack_held,
		font,
		13,
	)

	# DIG button
	_draw_btn(
		lay["dig_center"],
		lay["dig_r"],
		"DIG",
		Color(0.96, 0.68, 0.12),
		dig_held,
		font,
		13,
	)

	# JUMP button
	_draw_btn(
		lay["jump_center"],
		lay["jump_r"],
		"JUMP",
		Color(0.25, 0.76, 1.0),
		jump_held,
		font,
		12,
	)

	# Contextual ACTION button
	if interact_label != "":
		var pulse_amt := 0.5 + sin(_pulse * 6.0) * 0.5
		var ar: float = float(lay["action_r"]) + pulse_amt * 2.5
		_draw_btn(
			lay["action_center"],
			ar,
			interact_label,
			Color(0.18, 0.88, 0.44),
			_action_finger != -1,
			font,
			12,
		)

	# Reload button for ranged weapons
	if show_reload:
		_draw_btn(
			lay["reload_center"],
			lay["reload_r"],
			"RLD",
			Color(0.22, 0.90, 0.95),
			_reload_finger != -1,
			font,
			11,
		)


func _draw_btn(
	center: Vector2,
	radius: float,
	label: String,
	tint: Color,
	active: bool,
	font: Font,
	font_size: int,
) -> void:
	var fill := Color(tint.r * 0.45, tint.g * 0.45, tint.b * 0.45, 0.72 if active else 0.46)
	var ring := Color(tint.r, tint.g, tint.b, 0.98 if active else 0.75)
	draw_circle(center, radius, fill)
	draw_arc(center, radius, 0.0, TAU, 36, ring, 3.0 if active else 2.2, true)
	draw_string(
		font,
		center + Vector2(-radius, font_size * 0.36),
		label,
		HORIZONTAL_ALIGNMENT_CENTER,
		radius * 2.0,
		font_size,
		Color(1.0, 1.0, 1.0, 0.96),
	)
