extends CanvasLayer
## Title screen, built entirely in code.
##
## Uses the hand-made Canva artwork (corner flourish, skull, "Echo" title) from
## res://Assets/UI/start_screen/. Buttons, subtitle and overlays are still built
## in code through gothic_ui.gd.

const MAIN_SCENE := "res://scenes/Main.tscn"
const GothUI := preload("res://scripts/ui/gothic_ui.gd")
const CanvaUI := preload("res://scripts/ui/canva_ui.gd")
const Prologue := preload("res://scripts/ui/prologue.gd")

const ART_DIR := CanvaUI.ART_DIR

## On-screen width of each image in game pixels (1152x648 space). Height
## follows the image's own aspect ratio, so this works whatever size the PNGs
		## were exported at. Taken from the Canva design (1920 wide) x 0.6.
const SKULL_W := CanvaUI.SKULL_W
const TITLE_W := 275.0
const CORNER_W := 80.0

# --- colours taken from the Canva design
const BG_COLOR := CanvaUI.BG_COLOR
const MAROON := CanvaUI.MAROON
const FRAME_COLOR := MAROON

const MENU_W := 222.0
const MENU_H := 54.0
const MENU_SEP := 10
const BUTTON_FONT_SIZE := 20

# Distance of the corner flourishes from the screen edges.
const CORNER_INSET := Vector2(118.0, 58.0)

var _settings: Control
var _controls: Control
var _buttons: Array[Button] = []
var _fullscreen_btn: Button
var _difficulty_btn: Button


func _ready() -> void:
	Audio.play_title_music()
	for child in get_children():
		child.free()
	_build_menu()


func _build_menu() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var bg := ColorRect.new()
	bg.color = BG_COLOR
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)

	var reveal: Array[Control] = []

	# Maroon frame line around the screen (left/right 100, top 42, bottom 36).
	var frame := Panel.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = 100.0
	frame.offset_right = -100.0
	frame.offset_top = 42.0
	frame.offset_bottom = -36.0
	var frame_style := StyleBoxFlat.new()
	frame_style.draw_center = false
	frame_style.border_color = FRAME_COLOR
	frame_style.set_border_width_all(2)
	frame_style.anti_aliasing = false
	frame.add_theme_stylebox_override("panel", frame_style)
	root.add_child(frame)

	# Corner flourishes: one image, mirrored for the other three corners.
	var corner_tex := CanvaUI.crop(load(ART_DIR + "corner.png") as Texture2D)
	for c in [[0.0, 0.0], [1.0, 0.0], [0.0, 1.0], [1.0, 1.0]]:
		var corner := _corner(corner_tex, c[0], c[1])
		root.add_child(corner)
		reveal.append(corner)

	# Skull with music notes, sitting on the top edge of the frame.
	var skull := CanvaUI.centered_tex(ART_DIR + "skull.png", 5.0, SKULL_W)
	root.add_child(skull)
	reveal.append(skull)

	# "Echo" title image.
	var title := CanvaUI.centered_tex(ART_DIR + "title.png", 84.0, TITLE_W)
	root.add_child(title)
	reveal.append(title)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.offset_left = -MENU_W * 0.5
	box.offset_right = MENU_W * 0.5
	box.offset_top = 257
	box.offset_bottom = 570
	box.add_theme_constant_override("separation", MENU_SEP)
	root.add_child(box)

	_add_button(box, "continue", "continue", reveal)
	_add_button(box, "new game", "new", reveal)
	_add_button(box, "restart", "restart", reveal)
	_add_button(box, "controls", "controls", reveal)
	_add_button(box, "exit", "exit", reveal)

	_add_gear(root, reveal)
	_build_controls(root)
	_build_settings(root)
	_stagger(reveal)
	call_deferred("_focus_first")


## A corner flourish. (ax, ay) is 0 or 1 for left/right and top/bottom; the
## image is flipped to suit, so only the top-left artwork is needed.
func _corner(tex: Texture2D, ax: float, ay: float) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.flip_h = ax == 1.0
	t.flip_v = ay == 1.0
	var s := CanvaUI.fit(tex, CORNER_W)
	t.anchor_left = ax
	t.anchor_right = ax
	t.anchor_top = ay
	t.anchor_bottom = ay
	t.offset_left = CORNER_INSET.x if ax == 0.0 else -CORNER_INSET.x - s.x
	t.offset_right = t.offset_left + s.x
	t.offset_top = CORNER_INSET.y if ay == 0.0 else -CORNER_INSET.y - s.y
	t.offset_bottom = t.offset_top + s.y
	return t


## Fades the title block in, then the rows, for a calm entrance.
func _stagger(nodes: Array[Control]) -> void:
	var tw := create_tween()
	tw.set_parallel(true)
	var i := 0
	for n in nodes:
		n.modulate.a = 0.0
		tw.tween_property(n, "modulate:a", 1.0, 0.32).set_delay(0.04 + i * 0.055)
		i += 1


func _add_button(box: VBoxContainer, text: String, action: String,
		reveal: Array[Control]) -> void:
	var b := GothUI.make_button(text, Vector2(MENU_W, MENU_H), BUTTON_FONT_SIZE)
	CanvaUI.skin_button(b)
	b.pressed.connect(_on_menu.bind(action))
	box.add_child(b)
	_buttons.append(b)
	reveal.append(b)


func _add_gear(root: Control, reveal: Array[Control]) -> void:
	var gear := GothUI.gear_button(46.0)
	# Drop the maroon plate/outline so only the gear icon shows.
	for state in ["normal", "hover", "pressed", "disabled"]:
		var flat := StyleBoxFlat.new()
		flat.draw_center = false
		flat.set_border_width_all(0)
		gear.add_theme_stylebox_override(state, flat)
	for c in gear.get_children():
		if c is Panel:  # the bevel hairlines make_button adds
			c.queue_free()
	gear.anchor_left = 1.0
	gear.anchor_right = 1.0
	gear.offset_left = -66
	gear.offset_right = -20
	gear.offset_top = 20
	gear.offset_bottom = 66
	gear.pressed.connect(_on_menu.bind("settings"))
	root.add_child(gear)
	_buttons.append(gear)
	reveal.append(gear)


func _focus_first() -> void:
	if not _buttons.is_empty():
		_buttons[0].grab_focus()


func _on_menu(action: String) -> void:
	match action:
		"continue":
			if SaveManager.has_run:
				SaveManager.load_save()
			_start_game()
		"new", "restart":
			SaveManager.clear_save()
			GameState.reset(true)
			_play_prologue()
		"settings":
			_settings.visible = true
			_sync_settings()
			if _fullscreen_btn != null:
				_fullscreen_btn.grab_focus()
		"controls":
			_controls.visible = true
		"exit":
			get_tree().quit()


func _start_game() -> void:
	var transition: Node = get_node("/root/SceneTransition")
	await transition.call("change_scene", MAIN_SCENE,
			Callable(Audio, "play_dungeon_music"))


## Plays the prologue story sequence, then starts the game when it finishes.
## The prologue consumes its own input (ESC skips to the end) and frees itself.
func _play_prologue() -> void:
	var p := Prologue.new()
	add_child(p)
	p.finished.connect(_start_game)


# ---------------------------------------------------------------- overlays

## A full-screen modal page: dimmed backdrop plus whatever the caller puts on
## top. Hidden until the caller shows it.
func _overlay(root: Control) -> Control:
	var page := Control.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.visible = false
	root.add_child(page)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.01, 0.04, 0.86)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.add_child(dim)
	return page


## The control card: keys and what they do, one line each. No tutorial prose -
## just the cheat sheet the menu used to be missing.
func _build_controls(root: Control) -> void:
	_controls = _overlay(root)
	var panel := CanvaUI.modal_panel(_controls, Vector2(620.0, 430.0))

	CanvaUI.heading(panel, ART_DIR + "controls_title.png", "Controls", 50.0, 52.0, 36)

	var rows := [
		["W A S D", "move"],
		["K", "strike"],
		["E", "use, bench, doors"],
		["TAB", "map    (Q / E turn the page)"],
		["F G J K", "duel rails"],
		["ESC", "back"],
	]
	if OS.has_feature("mobile"):
		rows = [
			["STICK", "move    (left half of the screen)"],
			["E", "strike, use, bench, doors"],
			["CHEST", "items    (middle of the left edge)"],
			["M", "map    (below the chest)"],
			["TAP", "duel lanes    (hold for long notes)"],
			["II", "pause and settings    (top left)"],
		]
	var y := 122.0
	for r in rows:
		var keys := GothUI.label(str(r[0]), 22, GothUI.CYAN)
		keys.position = Vector2(72, y)
		keys.size = Vector2(170, 28)
		panel.add_child(keys)
		var what := GothUI.label(str(r[1]), 18, GothUI.TEXT)
		what.position = Vector2(252, y + 4)
		what.size = Vector2(320, 24)
		panel.add_child(what)
		y += 44.0

	var x_button := CanvaUI.plain_close(40.0, _close_controls)
	x_button.anchor_left = 1.0
	x_button.anchor_right = 1.0
	x_button.offset_left = -65.0
	x_button.offset_right = -25.0
	x_button.offset_top = 26.0
	x_button.offset_bottom = 66.0
	panel.add_child(x_button)


func _build_settings(root: Control) -> void:
	_settings = _overlay(root)
	var panel := CanvaUI.modal_panel(_settings, Vector2(760.0, 430.0))

	CanvaUI.skull_banner(panel)

	# "Settings" uses settings_title.png (the serif pixel lettering from the
	# design) and falls back to the game font if the file is not there.
	CanvaUI.heading(panel, ART_DIR + "settings_title.png", "Settings", 50.0,
			52.0, 36)

	CanvaUI.slider_row(panel, "music", 156.0, _bus_linear("Music"),
			_set_bus.bind("Music"))
	CanvaUI.slider_row(panel, "sound", 205.0, _bus_linear("SFX"),
			_set_bus.bind("SFX"))
	CanvaUI.slider_row(panel, "note speed", 254.0, Settings.note_speed,
			func(v: float) -> void: Settings.set_note_speed(v), 0.0, 1.0, 12.0, 0.5)

	_difficulty_btn = GothUI.make_button("difficulty: normal", Vector2(342.0, 50.0), 20)
	CanvaUI.skin_button(_difficulty_btn)
	_difficulty_btn.anchor_left = 0.5
	_difficulty_btn.anchor_right = 0.5
	_difficulty_btn.offset_left = -171.0
	_difficulty_btn.offset_right = 171.0
	_difficulty_btn.offset_top = 296.0
	_difficulty_btn.offset_bottom = 346.0
	_difficulty_btn.pressed.connect(_toggle_difficulty)
	panel.add_child(_difficulty_btn)

	_fullscreen_btn = GothUI.make_button("full screen", Vector2(342.0, 50.0), 20)
	CanvaUI.skin_button(_fullscreen_btn)
	_fullscreen_btn.anchor_left = 0.5
	_fullscreen_btn.anchor_right = 0.5
	_fullscreen_btn.offset_left = -171.0
	_fullscreen_btn.offset_right = 171.0
	_fullscreen_btn.offset_top = 358.0
	_fullscreen_btn.offset_bottom = 408.0
	_fullscreen_btn.pressed.connect(_toggle_fullscreen)
	panel.add_child(_fullscreen_btn)

	var x_button := CanvaUI.plain_close(40.0, _close_settings)
	x_button.anchor_left = 1.0
	x_button.anchor_right = 1.0
	x_button.offset_left = -65.0
	x_button.offset_right = -25.0
	x_button.offset_top = 26.0
	x_button.offset_bottom = 66.0
	panel.add_child(x_button)


func _bus_linear(bus: String) -> float:
	return Settings.music if bus == "Music" else Settings.sfx


func _set_bus(value: float, bus: String) -> void:
	if bus == "Music":
		Settings.set_music(value)
	else:
		Settings.set_sfx(value)


func _toggle_difficulty() -> void:
	Settings.set_difficulty(0 if int(Settings.difficulty) >= 1 else 1)
	_sync_settings()


func _toggle_fullscreen() -> void:
	var want := not Settings.fullscreen
	var ok := Settings.set_fullscreen(want)
	_sync_settings()
	# Toggle the label even if the OS refused the resize (the editor's embedded
	# game view cannot own its window); the tooltip explains the limit.
	_fullscreen_btn.tooltip_text = "" if ok else \
		"Fullscreen is unavailable in the editor preview. Run the game in its own window."


func _sync_settings() -> void:
	if _fullscreen_btn == null:
		return
	_fullscreen_btn.text = "full screen: on" if Settings.fullscreen else "full screen: off"
	if _difficulty_btn != null:
		_difficulty_btn.text = "difficulty: expert" \
				if int(Settings.difficulty) >= 1 else "difficulty: normal"


func _close_settings() -> void:
	_settings.visible = false
	_focus_first()


func _close_controls() -> void:
	_controls.visible = false
	_focus_first()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if _controls != null and _controls.visible:
		_close_controls()
		get_viewport().set_input_as_handled()
		return
	if _settings != null and _settings.visible:
		_close_settings()
		get_viewport().set_input_as_handled()
