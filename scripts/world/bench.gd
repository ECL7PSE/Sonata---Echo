extends Node2D

## Bench = checkpoint. Resting saves the run and heals the player.

const GothUI := preload("res://scripts/ui/gothic_ui.gd")
const CanvaUI := preload("res://scripts/ui/canva_ui.gd")
const InteractPrompt := preload("res://scripts/ui/interact_prompt.gd")

const REACH := 44.0
const BENCH_SCALE := 0.55
const PANEL_SIZE := Vector2(470.0, 388.0)
const PANEL_DROP := 10.0
const BTN_SIZE := Vector2(144.0, 63.0)

var _prompt: Label
var _menu: Control
var _player: Node2D
var _near := false
var _t := 0.0
var _resting := false


func _ready() -> void:
	z_index = 3
	scale = Vector2(BENCH_SCALE, BENCH_SCALE)
	var body := StaticBody2D.new()
	body.name = "BenchBody"
	body.collision_layer = 1
	body.collision_mask = 0
	var body_shape := CollisionShape2D.new()
	body_shape.name = "CollisionShape2D"
	var body_box := RectangleShape2D.new()
	body_box.size = Vector2(62, 30)
	body_shape.shape = body_box
	body_shape.position = Vector2(0, 2)
	body.add_child(body_shape)
	add_child(body)
	if not InputMap.has_action("interact"):
		InputMap.add_action("interact")
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_E
		InputMap.action_add_event("interact", ev)
	_build_prompt()
	_build_menu()


func _draw() -> void:
	# Stone bench with a candle. Local px; the Dungeon is scaled 2x, so this
	# reads as ~90 screen px wide. Drawn to sit on the 16px tile grid.
	var seat_top := Color("#6b5f73")
	var seat := Color("#3c3444")
	var seat_dark := Color("#241f2b")
	var gold := Color("#d9cf9a")

	# Warm pool of light on the floor, so the bench reads as a safe spot.
	var flick := 1.0 + sin(_t * 7.0) * 0.06
	draw_circle(Vector2(0, 16), 30.0 * flick, Color(1.0, 0.68, 0.28, 0.07))
	draw_circle(Vector2(0, 16), 18.0 * flick, Color(1.0, 0.72, 0.32, 0.10))

	# Back rest: two uprights, a top rail and three slats.
	draw_rect(Rect2(-21, -20, 4, 20), seat_dark)
	draw_rect(Rect2(17, -20, 4, 20), seat_dark)
	draw_rect(Rect2(-23, -22, 46, 4), seat)
	draw_rect(Rect2(-23, -22, 46, 1), seat_top)
	for i in 3:
		draw_rect(Rect2(-14 + i * 11, -18, 6, 14), Color("#2f2939"))

	# Seat slab with a lit top edge.
	draw_rect(Rect2(-25, -4, 50, 6), seat_dark)
	draw_rect(Rect2(-25, -6, 50, 4), seat)
	draw_rect(Rect2(-25, -6, 50, 1), seat_top)

	# Legs.
	draw_rect(Rect2(-20, 0, 4, 14), seat_dark)
	draw_rect(Rect2(16, 0, 4, 14), seat_dark)
	draw_rect(Rect2(-20, 13, 4, 1), seat_top)
	draw_rect(Rect2(16, 13, 4, 1), seat_top)

	# Candle, flame and its close glow.
	draw_rect(Rect2(8, -16, 4, 10), gold)
	draw_rect(Rect2(8, -16, 1, 10), Color("#f2ecc4"))
	draw_circle(Vector2(10, -19), 2.5 * flick, Color("#ffd166"))
	draw_circle(Vector2(10, -19), 6.0 * flick, Color(1.0, 0.72, 0.3, 0.20))

	# Faint cyan rune on the front of the seat: this is what ties the bench to
	# the gothic menu it opens.
	draw_rect(Rect2(-4, -3, 8, 1), GothUI.CYAN)
	draw_rect(Rect2(-1, -3, 2, 3), GothUI.CYAN)


func _build_prompt() -> void:
	_prompt = InteractPrompt.make("E to Rest", Vector2(-80, -66))
	add_child(_prompt)

func _build_menu() -> void:
	var page := CanvasLayer.new()
	page.layer = 32
	page.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(page)

	_menu = Control.new()
	_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu.visible = false
	page.add_child(_menu)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.01, 0.04, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu.add_child(dim)

	var panel := CanvaUI.modal_panel(_menu, PANEL_SIZE, false, PANEL_DROP)
	CanvaUI.skull_banner(panel, 179.0)

	var title := CanvaUI.serif_label("Bench", 56, CanvaUI.TEAL)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.anchor_right = 1.0
	title.offset_top = 58.0
	title.offset_bottom = 136.0
	panel.add_child(title)

	var close := CanvaUI.plain_close(42.0, _close)
	close.anchor_left = 1.0
	close.anchor_right = 1.0
	close.offset_left = -83.0
	close.offset_right = -41.0
	close.offset_top = 20.0
	close.offset_bottom = 62.0
	panel.add_child(close)

	var rest := _bench_button("Rest", Vector2(82.0, 216.0))
	rest.pressed.connect(_on_rest)
	panel.add_child(rest)

	var leave := _bench_button("Leave", Vector2(244.0, 216.0))
	leave.pressed.connect(_close)
	panel.add_child(leave)


func _bench_button(text: String, pos: Vector2) -> Button:
	var b := GothUI.make_button(text, BTN_SIZE, 28)
	CanvaUI.style_serif_button(b, 28)
	b.position = pos
	b.size = BTN_SIZE
	return b


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()  # candle flicker
	if _player == null or not is_instance_valid(_player):
		_player = _find_player()
	if _player == null:
		return
	_near = global_position.distance_to(_player.global_position) <= REACH
	_prompt.visible = _near and not _menu.visible


func _find_player() -> Node2D:
	for n in get_tree().get_nodes_in_group("player"):
		return n
	var found: Node2D = null
	var stack: Array[Node] = [get_tree().root]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		if n is CharacterBody2D and n.has_method("do_attack"):
			found = n
			break
		for c in n.get_children():
			stack.append(c)
	return found


func _unhandled_input(event: InputEvent) -> void:
	if _menu.visible:
		if event.is_action_pressed("ui_cancel"):
			_close()
			get_viewport().set_input_as_handled()
		return
	if _near and event.is_action_pressed("interact"):
		_open()
		get_viewport().set_input_as_handled()


func _open() -> void:
	_menu.visible = true
	get_tree().paused = true


func _close() -> void:
	_menu.visible = false
	get_tree().paused = false


func _on_rest() -> void:
	if _resting or _player == null:
		return
	_resting = true
	var transition := get_node_or_null("/root/SceneTransition")
	if transition == null or not transition.has_method("run_action"):
		_perform_rest()
		_resting = false
		return
	var success: bool = await transition.call("run_action",
			Callable(self, "_perform_rest"), false)
	if not success:
		_close()
	_resting = false


func _perform_rest() -> void:
	if _player == null or not is_instance_valid(_player):
		_player = _find_player()
	if _player == null:
		return
	_player.call("reset_health")
	var save_manager := get_node_or_null("/root/SaveManager")
	if save_manager != null:
		save_manager.call("save_run", _player, true)
