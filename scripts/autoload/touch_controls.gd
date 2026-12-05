extends Node
## On-screen controls for touch devices: a floating stick on the left half of
## the screen drives movement, and three small buttons sit around it - the
## action button bottom-right (strike + interact on one key, like E on the
## keyboard), a chest on the middle-left that opens the map, and a pause
## button top-right.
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

# Border colours borrowed from the battle HUD so the plates read as one UI.
const RED := Color(0.83, 0.14, 0.20, 0.9)
const TEAL := Color(0.31, 0.92, 0.82, 0.8)
const GOLD := Color(0.94, 0.71, 0.16, 0.85)
const GREY := Color(0.56, 0.64, 0.72, 0.7)

var _canvas: Control
var _on := false
var _stick_touch := -1
var _stick_origin := Vector2.ZERO
var _stick_vector := Vector2.ZERO
var _touches := {}  # touch index -> "action" | "chest" | "map" | "settings"
var _pressed := {}  # action name -> true while a touch holds it
var _boxes := {}  # edge colour -> cached StyleBoxFlat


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
	# T toggles the overlay on desktop, so touch controls can be tried (and
	# mouse-clicked) without a device or a command-line flag.
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_T:
		_on = not _on
		return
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
	# Upper-right corner, opposite the player's health bar (top-left).
	# Uses canvas size so it stays correct on any mobile viewport/aspect ratio.
	return Vector2(_canvas.size.x - EDGE - SETTINGS_RADIUS, EDGE + SETTINGS_RADIUS)


func _centred(centre: Vector2, size: float) -> Rect2:
	return Rect2(centre - Vector2(size, size) * 0.5, Vector2(size, size))


func _action_rect() -> Rect2:
	return _centred(_action_center(), ACTION_RADIUS * 2.0)


func _chest_rect() -> Rect2:
	return _centred(_chest_center(), CHEST_RADIUS * 2.0)


func _settings_rect() -> Rect2:
	return _centred(_settings_center(), SETTINGS_RADIUS * 2.0)


func _map_rect() -> Rect2:
	return _centred(_map_center(), MAP_RADIUS * 2.0)


## Fingers are fatter than plates, so every button is hit with extra padding.
func _hit(rect: Rect2, pos: Vector2, pad := 16.0) -> bool:
	return rect.grow(pad).has_point(pos)


func _touch_down(index: int, pos: Vector2) -> void:
	if _hit(_settings_rect(), pos):
		_touches[index] = "settings"
		var pause := get_node_or_null("/root/PauseMenu")
		if pause != null:
			if bool(pause.call("is_open")):
				pause.call("close")
			else:
				pause.call("open")
		return
	if _hit(_chest_rect(), pos, 14.0):
		_touches[index] = "chest"
		# Chest button opens the inventory panel. InventoryUI is a scene node
		# in the dungeon, not an autoload.
		var scene := get_tree().current_scene
		var items: Node = scene.get_node_or_null("InventoryUI") if scene != null else null
		if items == null:
			items = get_node_or_null("/root/InventoryUI")
		if items != null:
			items.call("toggle")
		return
	if _hit(_map_rect(), pos, 14.0):
		_touches[index] = "map"
		var save := get_node_or_null("/root/SaveManager")
		if save != null:
			save.call("toggle_map")
		return
	if _hit(_action_rect(), pos):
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
	_stick_art()
	_button(_action_rect(), RED, "E", 40)
	_button(_chest_rect(), GOLD, "", 24)
	_chest_icon()
	_button(_map_rect(), TEAL, "M", 24)
	_button(_settings_rect(), GREY, "II", 20)


## One pixel plate, the same flat panel the HUD uses: 2px border, no rounding,
## so the touch controls sit in the same art style as the rest of the UI.
func _plate(rect: Rect2, edge: Color, fill_alpha: float) -> void:
	var box: StyleBoxFlat = _boxes.get(edge)
	if box == null:
		box = StyleBoxFlat.new()
		box.border_color = edge
		box.set_border_width_all(2)
		box.anti_aliasing = false
		_boxes[edge] = box
	box.bg_color = Color(0.075, 0.102, 0.173, fill_alpha)
	_canvas.draw_style_box(box, rect)


func _button(rect: Rect2, edge: Color, text: String, px: int) -> void:
	_plate(rect, edge, 0.72)
	if text == "":
		return
	var size := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
	var pos := rect.position + (rect.size - size) * 0.5
	pos.y += size.y * 0.72
	_canvas.draw_string(FONT, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px,
			Color(0.95, 0.97, 1.0, 0.95))


func _chest_icon() -> void:
	var centre := _chest_center()
	var h := CHEST_RADIUS * 1.15
	var w := h * float(CHEST_ICON.get_width()) / maxf(float(CHEST_ICON.get_height()), 1.0)
	_canvas.draw_texture_rect(CHEST_ICON,
			Rect2(centre - Vector2(w, h) * 0.5, Vector2(w, h)), false)


## A floating stick in blocky pixel shapes: while idle only a small cross hint
## sits in the corner, and the full base + knob plates appear under the thumb.
func _stick_art() -> void:
	if _stick_touch >= 0:
		var base := _stick_origin
		_plate(Rect2(base - Vector2(STICK_RADIUS, STICK_RADIUS),
				Vector2(STICK_RADIUS, STICK_RADIUS) * 2.0), GREY, 0.14)
		var knob := base + _stick_vector * STICK_RADIUS
		_plate(Rect2(knob - Vector2(28.0, 28.0), Vector2(56.0, 56.0)), TEAL, 0.6)
		return
	# A quiet hint so the zone is discoverable: compact plate with a cross.
	var home := _stick_home()
	var s := 92.0
	_plate(Rect2(home - Vector2(s, s) * 0.5, Vector2(s, s)), GREY, 0.16)
	var arm := 7.0
	var reach := 26.0
	_canvas.draw_rect(Rect2(home - Vector2(reach, arm), Vector2(reach * 2.0, arm * 2.0)),
			Color(TEAL, 0.45))
	_canvas.draw_rect(Rect2(home - Vector2(arm, reach), Vector2(arm * 2.0, reach * 2.0)),
			Color(TEAL, 0.45))
