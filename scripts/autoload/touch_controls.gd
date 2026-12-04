extends Node
## On-screen controls for touch devices: a floating stick on the left half of the
## screen drives movement, and three small buttons sit around it - the action
## button bottom-right (strike + interact on one key, like E on the keyboard),
## a chest on the middle-left for the inventory, and a pause button top-left.
##
## Raw InputEventScreenTouch/Drag are read here instead of using GUI controls so
## several fingers work at once (walking while attacking). Everything is drawn
## in the 1152x648 design space, under the PauseMenu (30) layer, stays hidden on
## keyboard builds, and disappears completely during a duel - the duel owns the
## whole screen and taps its own lanes.

const FONT := preload("res://Assets/UI/pixel_ui/font/pixel_ui_font.fnt")
const CHEST_ICON := preload("res://Assets/UI/pixel_ui/icons/chest.png")

const STICK_RADIUS := 84.0
const STICK_KNOB := 32.0
const STICK_DEADZONE := 0.22
const ACTION_RADIUS := 66.0
const CHEST_RADIUS := 36.0
const MAP_RADIUS := 30.0
const SETTINGS_RADIUS := 26.0
const EDGE := 46.0

var _canvas: Control
var _on := false
var _stick_touch := -1
var _stick_origin := Vector2.ZERO
var _stick_vector := Vector2.ZERO
var _touches := {}  # touch index -> "action" | "chest" | "map" | "settings"
var _pressed := {}  # action name -> true while a touch holds it


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_on = OS.has_feature("mobile") or OS.has_feature("web_android") \
			or OS.has_feature("web_ios") or "--touch" in OS.get_cmdline_args()
	var layer := CanvasLayer.new()
	layer.layer = 10
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	_canvas = Control.new()
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_controls)
	layer.add_child(_canvas)


func _process(_delta: float) -> void:
	# A duel or an open menu takes the screen: hide everything and drop every
	# held action so the player does not keep walking into a wall behind it.
	var shown := _visible_now()
	_canvas.visible = shown
	if not shown:
		_release_all()
		return
	_canvas.queue_redraw()


func _input(event: InputEvent) -> void:
	if not _on or not _visible_now():
		return
	if event is InputEventScreenTouch:
		get_viewport().set_input_as_handled()
		if event.pressed:
			_touch_down(event.index, event.position)
		else:
			_touch_up(event.index)
	elif event is InputEventScreenDrag and event.index == _stick_touch:
		get_viewport().set_input_as_handled()
		_stick_to(event.position)


func _visible_now() -> bool:
	if not _on:
		return false
	if get_tree().paused:
		return false
	if not (get_tree().current_scene is Node2D):
		return false
	var battle := get_node_or_null("/root/Battle")
	return battle == null or not bool(battle.call("is_active"))


## Screen-space anchors, all measured off the design-space canvas.
func _stick_home() -> Vector2:
	return Vector2(EDGE + STICK_RADIUS, _canvas.size.y - EDGE - STICK_RADIUS)


func _action_center() -> Vector2:
	return Vector2(_canvas.size.x - 120.0, _canvas.size.y - 116.0)


func _chest_center() -> Vector2:
	return Vector2(EDGE + CHEST_RADIUS, _canvas.size.y * 0.5)


func _map_center() -> Vector2:
	# Under the chest, still on the left edge and clear of the stick zone.
	return Vector2(EDGE + MAP_RADIUS, _canvas.size.y * 0.5 + 96.0)


func _settings_center() -> Vector2:
	# Below the heart row, which owns the very top-left corner.
	return Vector2(EDGE + SETTINGS_RADIUS, EDGE + SETTINGS_RADIUS + 34.0)


func _touch_down(index: int, pos: Vector2) -> void:
	if pos.distance_to(_settings_center()) <= SETTINGS_RADIUS + 16.0:
		_touches[index] = "settings"
		var pause := get_node_or_null("/root/PauseMenu")
		if pause != null:
			if bool(pause.call("is_open")):
				pause.call("close")
			else:
				pause.call("open")
		return
	if pos.distance_to(_chest_center()) <= CHEST_RADIUS + 14.0:
		_touches[index] = "chest"
		var scene := get_tree().current_scene
		var items := scene.get_node_or_null("InventoryUI") if scene != null else null
		if items != null:
			items.call("toggle")
		return
	if pos.distance_to(_map_center()) <= MAP_RADIUS + 14.0:
		_touches[index] = "map"
		var save := get_node_or_null("/root/SaveManager")
		if save != null:
			save.call("toggle_map")
		return
	if pos.distance_to(_action_center()) <= ACTION_RADIUS + 16.0:
		_touches[index] = "action"
		# One button does what E and the strike key do on a keyboard.
		_hold_action("attack")
		_hold_action("interact")
		return
	# Anywhere on the left half below the HUD becomes the stick, so the thumb
	# never has to find a fixed spot.
	if _stick_touch < 0 and pos.x < _canvas.size.x * 0.5 \
			and pos.y > _canvas.size.y * 0.3:
		_stick_touch = index
		_stick_origin = pos
		_stick_vector = Vector2.ZERO
		_apply_move()


func _touch_up(index: int) -> void:
	if index == _stick_touch:
		_stick_touch = -1
		_stick_vector = Vector2.ZERO
		_apply_move()
		return
	var kind: String = _touches.get(index, "")
	_touches.erase(index)
	if kind == "action":
		_release_action("attack")
		_release_action("interact")


func _stick_to(pos: Vector2) -> void:
	var v := (pos - _stick_origin) / STICK_RADIUS
	if v.length() > 1.0:
		v = v.normalized()
	_stick_vector = v
	_apply_move()


func _apply_move() -> void:
	var v := _stick_vector
	_set_move("move_left", v.x < -STICK_DEADZONE)
	_set_move("move_right", v.x > STICK_DEADZONE)
	_set_move("move_up", v.y < -STICK_DEADZONE)
	_set_move("move_down", v.y > STICK_DEADZONE)


func _set_move(action: String, pressed: bool) -> void:
	if pressed:
		_hold_action(action)
	else:
		_release_action(action)


## Actions are only pressed once per touch so a held button does not re-trigger
## a just-pressed check every frame.
func _hold_action(action: String) -> void:
	if _pressed.has(action) or not InputMap.has_action(action):
		return
	_pressed[action] = true
	Input.action_press(action)
	# Benches, merchants and doors read event.is_action_pressed("interact"),
	# which a bare action_press never delivers - it only moves the action state.
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)


func _release_action(action: String) -> void:
	if not _pressed.has(action):
		return
	_pressed.erase(action)
	Input.action_release(action)


func _release_all() -> void:
	for action in _pressed.keys():
		Input.action_release(action)
	_pressed.clear()
	_touches.clear()
	_stick_touch = -1
	_stick_vector = Vector2.ZERO


func _draw_controls() -> void:
	var base := _stick_home() if _stick_touch < 0 else _stick_origin
	var alpha := 0.20 if _stick_touch < 0 else 0.42
	_canvas.draw_circle(base, STICK_RADIUS, Color(0.04, 0.06, 0.12, 0.32))
	_canvas.draw_arc(base, STICK_RADIUS, 0.0, TAU, 48,
			Color(0.78, 0.92, 1.0, alpha + 0.16), 2.0, true)
	_canvas.draw_circle(base + _stick_vector * STICK_RADIUS, STICK_KNOB,
			Color(0.78, 0.92, 1.0, alpha))
	_ring_button(_action_center(), ACTION_RADIUS,
			Color(0.62, 0.12, 0.16, 0.42), "E")
	_ring_button(_settings_center(), SETTINGS_RADIUS,
			Color(0.1, 0.12, 0.2, 0.42), "II")
	_chest_button()
	_ring_button(_map_center(), MAP_RADIUS,
			Color(0.08, 0.14, 0.22, 0.5), "M")


func _chest_button() -> void:
	var centre := _chest_center()
	_canvas.draw_circle(centre, CHEST_RADIUS, Color(0.2, 0.15, 0.07, 0.5))
	_canvas.draw_arc(centre, CHEST_RADIUS, 0.0, TAU, 40,
			Color(0.95, 0.84, 0.55, 0.45), 2.0, true)
	var h := CHEST_RADIUS * 1.15
	var w := h * float(CHEST_ICON.get_width()) / maxf(float(CHEST_ICON.get_height()), 1.0)
	_canvas.draw_texture_rect(CHEST_ICON,
			Rect2(centre - Vector2(w, h) * 0.5, Vector2(w, h)), false)


func _ring_button(centre: Vector2, radius: float, fill: Color, text: String) -> void:
	_canvas.draw_circle(centre, radius, fill)
	_canvas.draw_arc(centre, radius, 0.0, TAU, 40, Color(0.9, 0.95, 1.0, 0.35),
			2.0, true)
	var size := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24)
	_canvas.draw_string(FONT, centre - size * 0.5 + Vector2(0.0, size.y * 0.72),
			text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(0.95, 0.97, 1.0, 0.9))
