extends CanvasLayer
## The ending sequence, played once the Lich King falls.
##
## Structurally this mirrors prologue.gd: painted panels cross-dissolve under
## one slow camera move while a single story line fades in and out beneath a
## film scrim. The panels are original ending art kept in ending/ - the boss
## chamber, the deep at rest, the Hatman, then the valley above - so the run
## closes where the story opened without repeating the intro's images.
##
## Any key advances a beat; ESC skips to the final card. The final card waits
## for a key and returns to the title screen. The underscore key (Shift + -)
## plays the sequence at any time as a preview, without clearing the current run.

signal finished

const GothUI := preload("res://scripts/ui/gothic_ui.gd")
const EndingPanel := preload("res://scripts/ui/ending_panel.gd")

const TITLE_SCENE := "res://scenes/start_screen.tscn"
const ENDING_MUSIC := "res://audio/Music/Crying Echos.wav"

# ------------------------------------------------------------------ layout
const SCREEN_W := 1152.0
const SCREEN_H := 648.0
const CENTER := Vector2(SCREEN_W * 0.5, SCREEN_H * 0.5)

const LETTERBOX_H := 40.0

const LINE_X := 146.0
const LINE_Y := 436.0
const LINE_W := 860.0
const LINE_H := 112.0
const LINE_SIZE := 20

const TITLE_W := 760.0
const TITLE_Y := 208.0
const TITLE_SIZE := 56
const ORN_W := 320.0
const ORN_Y := 300.0
const SUBTITLE_Y := 338.0

const INDICATOR_X := 26.0
const INDICATOR_Y := SCREEN_H - LETTERBOX_H - 26.0
const PROMPT_W := 420.0
const PROMPT_Y := SCREEN_H - LETTERBOX_H - 26.0

# ------------------------------------------------------------------ pacing
const FADE_IN_SECONDS := 1.4
const OPEN_SECONDS := 1.2
const BEAT_SECONDS := 7.5
const DISSOLVE_SECONDS := 1.4
const TEXT_IN_DELAY := 0.9
const TEXT_IN_SECONDS := 0.9
const TEXT_OUT_SECONDS := 1.0
const BEAT_HOLD_SECONDS := BEAT_SECONDS - TEXT_IN_DELAY - TEXT_IN_SECONDS - TEXT_OUT_SECONDS
const TITLE_FADE_SECONDS := 1.8
const TITLE_IN_SECONDS := 1.8
const PROMPT_IN_SECONDS := 0.6

# One slow camera move, identical on both art layers so dissolves stay clean.
const CAM_ZOOM_START := 1.04
const CAM_ZOOM_END := 1.12
const CAM_DRIFT_Y_START := 6.0
const CAM_DRIFT_Y_END := -8.0

# Breathing glow behind the final card.
const GLOW_SIZE := 760.0
const GLOW_A_LOW := 0.10
const GLOW_A_HIGH := 0.22
const GLOW_BREATH_SECONDS := 3.4

# ------------------------------------------------------------------ beats
# Four original panels. The boss chamber first, the valley last: the camera
# climbs out of the deep with the player.
const BEATS := [
	{
		"panel": "ending_01",
		"text": "The last note lands. The Lich King's staff falls silent, and the pillar's hum ends.",
	},
	{
		"panel": "ending_02",
		"text": "The deep grows quiet. Not empty - at rest. The creatures let the song go.",
	},
	{
		"panel": "ending_03",
		"text": "The Hatman hears it. For the first time since it broke, the beat is whole.",
	},
	{
		"panel": "ending_04",
		"text": "Above, the valley wakes to a melody it had almost forgotten.",
	},
]

var _root: Control
var _black: ColorRect
var _letter_top: ColorRect
var _letter_bottom: ColorRect
var _glow: TextureRect
var _art_a: TextureRect
var _art_b: TextureRect
var _art_cur: TextureRect
var _scrim: TextureRect
var _line: Label
var _title: Label
var _subtitle: Label
var _title_orn: Control
var _indicator: Label
var _prompt: Label

var _seq: Tween
var _dissolve: Tween
var _cam: Tween
var _glow_tw: Tween
var _fade: Tween
var _prompt_tw: Tween

var _beat_index: int = -1
var _playing := false
var _done := false
var _preview := false


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


## Plays the ending. Returns false when it cannot run (headless or already up).
## `preview` is the underscore-key path: it leaves the current run's save untouched.
func play(preview := false) -> bool:
	if _playing or DisplayServer.get_name() == "headless":
		return false
	_ensure_ui()
	_playing = true
	_done = false
	_preview = preview
	_beat_index = -1
	visible = true
	get_tree().paused = true
	Audio.play_music(ENDING_MUSIC)
	_reset_ui()
	_start_glow()
	_start_camera()
	_run_sequence(0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_black, "modulate:a", 1.0, FADE_IN_SECONDS)
	tw.tween_property(_letter_top, "modulate:a", 1.0, FADE_IN_SECONDS)
	tw.tween_property(_letter_bottom, "modulate:a", 1.0, FADE_IN_SECONDS)
	_fade = tw
	return true


# ------------------------------------------------------------------ build

func _ensure_ui() -> void:
	if _root != null and is_instance_valid(_root):
		return

	_root = Control.new()
	_root.name = "EndingRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	# Opaque black behind everything. It fades in from the dungeon, so the
	# handover from the boss's death animation is a slow sink to black.
	_black = ColorRect.new()
	_black.color = Color.BLACK
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_black)

	# Breathing cyan bloom, as on the opening title card.
	var grad := Gradient.new()
	grad.set_color(0, Color(0.486, 0.965, 1.0, 0.5))
	grad.set_color(1, Color(0.486, 0.965, 1.0, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	gt.width = 512
	gt.height = 512
	_glow = TextureRect.new()
	_glow.texture = gt
	_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_glow.stretch_mode = TextureRect.STRETCH_SCALE
	_glow.size = Vector2(GLOW_SIZE, GLOW_SIZE)
	_glow.position = CENTER - Vector2(GLOW_SIZE, GLOW_SIZE) * 0.5
	_glow.pivot_offset = Vector2(GLOW_SIZE, GLOW_SIZE) * 0.5
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glow.modulate.a = 0.0
	_root.add_child(_glow)

	# Two full-rect art layers for cross-dissolves, both driven by one camera.
	_art_a = _make_art_layer()
	_root.add_child(_art_a)
	_art_b = _make_art_layer()
	_root.add_child(_art_b)
	_art_cur = _art_a

	# Bottom scrim so the story line reads like a film subtitle.
	var sgrad := Gradient.new()
	sgrad.colors = [
		Color(0.02, 0.02, 0.04, 0.0),
		Color(0.02, 0.02, 0.04, 0.85),
		Color(0.02, 0.02, 0.04, 0.90),
		Color(0.02, 0.02, 0.04, 0.92),
	]
	sgrad.offsets = [0.0, 0.12, 0.22, 1.0]
	var sgt := GradientTexture2D.new()
	sgt.gradient = sgrad
	sgt.fill = GradientTexture2D.FILL_LINEAR
	_scrim = TextureRect.new()
	_scrim.texture = sgt
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scrim.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_scrim.offset_top = 280.0
	_scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_scrim.stretch_mode = TextureRect.STRETCH_SCALE
	_root.add_child(_scrim)

	# Letterbox bars drawn over the art, like the prologue.
	_letter_top = ColorRect.new()
	_letter_top.color = Color.BLACK
	_letter_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_letter_top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_letter_top.offset_bottom = LETTERBOX_H
	_letter_top.modulate.a = 0.0
	_root.add_child(_letter_top)

	_letter_bottom = ColorRect.new()
	_letter_bottom.color = Color.BLACK
	_letter_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_letter_bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_letter_bottom.offset_top = -LETTERBOX_H
	_letter_bottom.modulate.a = 0.0
	_root.add_child(_letter_bottom)

	_line = GothUI.label("", LINE_SIZE, GothUI.TEXT)
	_line.position = Vector2(LINE_X, LINE_Y)
	_line.size = Vector2(LINE_W, LINE_H)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_line.modulate.a = 0.0
	_root.add_child(_line)

	_title = GothUI.label("THE ECHO ENDS", TITLE_SIZE, GothUI.CYAN)
	_title.position = Vector2((SCREEN_W - TITLE_W) * 0.5, TITLE_Y)
	_title.size = Vector2(TITLE_W, 80.0)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.pivot_offset = Vector2(TITLE_W * 0.5, 40.0)
	_title.modulate.a = 0.0
	_root.add_child(_title)

	_subtitle = GothUI.label("the Melodia is whole again", 22, GothUI.DIM)
	_subtitle.position = Vector2((SCREEN_W - TITLE_W) * 0.5, SUBTITLE_Y)
	_subtitle.size = Vector2(TITLE_W, 30.0)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.modulate.a = 0.0
	_root.add_child(_subtitle)

	var orn_holder := Control.new()
	orn_holder.position = Vector2((SCREEN_W - ORN_W) * 0.5, ORN_Y)
	orn_holder.size = Vector2(ORN_W, 30.0)
	orn_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	orn_holder.modulate.a = 0.0
	orn_holder.add_child(GothUI.ornament(GothUI.ORN_DIVIDER, GothUI.BORDER_DIM,
			GothUI.CRIMSON))
	_title_orn = orn_holder
	_root.add_child(_title_orn)

	_indicator = GothUI.label("", 16, GothUI.DIM)
	_indicator.position = Vector2(INDICATOR_X, INDICATOR_Y)
	_indicator.size = Vector2(80.0, 20.0)
	_root.add_child(_indicator)

	_prompt = GothUI.label("PRESS ANY KEY - ESC TO SKIP", 14, GothUI.MUTED)
	_prompt.position = Vector2(SCREEN_W - 26.0 - PROMPT_W, PROMPT_Y)
	_prompt.size = Vector2(PROMPT_W, 20.0)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_root.add_child(_prompt)

	_apply_camera(0.0)


func _make_art_layer() -> TextureRect:
	var t := TextureRect.new()
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Painted panels, not pixel art: LINEAR pans smoothly at fractional scales.
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	t.modulate.a = 0.0
	return t


# ------------------------------------------------------------------ pacing

func _run_sequence(start_i: int, skip_open := false) -> void:
	_kill_seq()
	var tw := create_tween()
	if start_i == 0 and not skip_open:
		tw.tween_interval(OPEN_SECONDS)
	for i in range(start_i, BEATS.size()):
		tw.tween_callback(_begin_beat.bind(i))
		tw.tween_property(_line, "modulate:a", 1.0, TEXT_IN_SECONDS) \
				.set_delay(TEXT_IN_DELAY).set_trans(Tween.TRANS_SINE) \
				.set_ease(Tween.EASE_IN_OUT)
		tw.tween_interval(BEAT_HOLD_SECONDS)
		tw.tween_property(_line, "modulate:a", 0.0, TEXT_OUT_SECONDS) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(_show_title)
	_seq = tw


func _begin_beat(i: int) -> void:
	_beat_index = i
	var beat := BEATS[i] as Dictionary
	var nxt := _art_b if _art_cur == _art_a else _art_a
	_set_art_layer(nxt, str(beat["panel"]))
	_line.text = str(beat["text"])
	_line.modulate.a = 0.0
	_indicator.text = str(i + 1) + " / " + str(BEATS.size())
	_prompt.text = "PRESS ANY KEY - ESC TO SKIP"

	if _dissolve != null and _dissolve.is_valid():
		_dissolve.kill()
	var tw := create_tween()
	tw.set_parallel(true)
	tw.set_trans(Tween.TRANS_SINE)
	tw.set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(nxt, "modulate:a", 1.0, DISSOLVE_SECONDS)
	tw.tween_property(_art_cur, "modulate:a", 0.0, DISSOLVE_SECONDS)
	if _glow_tw != null and _glow_tw.is_valid():
		_glow_tw.kill()
		_glow_tw = null
	if _glow.modulate.a > 0.005:
		tw.tween_property(_glow, "modulate:a", 0.0, DISSOLVE_SECONDS)
	_dissolve = tw
	_art_cur = nxt


func _show_title() -> void:
	_beat_index = BEATS.size()
	_line.text = ""
	_indicator.text = ""
	if _dissolve != null and _dissolve.is_valid():
		_dissolve.kill()
	if _cam != null and _cam.is_valid():
		_cam.kill()
		_cam = null
	var tw := create_tween()
	tw.set_parallel(true)
	tw.set_trans(Tween.TRANS_SINE)
	tw.set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_art_a, "modulate:a", 0.0, TITLE_FADE_SECONDS)
	tw.tween_property(_art_b, "modulate:a", 0.0, TITLE_FADE_SECONDS)
	tw.tween_property(_scrim, "modulate:a", 0.0, TITLE_FADE_SECONDS)
	tw.tween_property(_line, "modulate:a", 0.0, TITLE_FADE_SECONDS)
	_start_glow()
	_title.modulate.a = 0.0
	_title.scale = Vector2.ONE * 1.10
	_title_orn.modulate.a = 0.0
	_subtitle.modulate.a = 0.0
	tw.tween_property(_title, "modulate:a", 1.0, TITLE_IN_SECONDS)
	tw.tween_property(_title, "scale", Vector2.ONE, TITLE_IN_SECONDS) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(_title_orn, "modulate:a", 1.0, TITLE_IN_SECONDS) \
			.set_delay(TITLE_IN_SECONDS * 0.4)
	tw.tween_property(_subtitle, "modulate:a", 1.0, TITLE_IN_SECONDS) \
			.set_delay(TITLE_IN_SECONDS * 0.7)
	_prompt.text = ""
	_prompt.modulate.a = 0.0
	if _prompt_tw != null and _prompt_tw.is_valid():
		_prompt_tw.kill()
	var pt := create_tween()
	pt.tween_interval(TITLE_IN_SECONDS + 0.7)
	pt.tween_callback(_show_return_prompt)
	_prompt_tw = pt
	_dissolve = tw


func _show_return_prompt() -> void:
	_prompt.text = "PRESS ANY KEY TO RETURN TO THE TITLE"
	_prompt.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_prompt, "modulate:a", 1.0, PROMPT_IN_SECONDS)
	_prompt_tw = tw


func _start_glow() -> void:
	if _glow_tw != null and _glow_tw.is_valid():
		_glow_tw.kill()
	var tw := create_tween()
	tw.set_loops()
	tw.set_parallel(true)
	tw.tween_property(_glow, "modulate:a", GLOW_A_HIGH, GLOW_BREATH_SECONDS) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_glow, "scale", Vector2.ONE * 1.06, GLOW_BREATH_SECONDS) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.chain().tween_property(_glow, "modulate:a", GLOW_A_LOW, GLOW_BREATH_SECONDS) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(_glow, "scale", Vector2.ONE, GLOW_BREATH_SECONDS) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_glow_tw = tw


func _start_camera() -> void:
	var total: float = OPEN_SECONDS + BEAT_SECONDS * float(BEATS.size())
	var tw := create_tween()
	tw.tween_method(_apply_camera, 0.0, 1.0, total) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_cam = tw


func _apply_camera(t: float) -> void:
	if _art_a == null or _art_b == null:
		return
	var s: float = lerpf(CAM_ZOOM_START, CAM_ZOOM_END, t)
	var y: float = lerpf(CAM_DRIFT_Y_START, CAM_DRIFT_Y_END, t)
	for art in [_art_a, _art_b]:
		art.pivot_offset = CENTER
		art.scale = Vector2(s, s)
		art.position = Vector2(0.0, y)


# ------------------------------------------------------------------ panels

func _set_art_layer(art: TextureRect, panel_name: String) -> void:
	for child in art.get_children():
		art.remove_child(child)
		child.queue_free()
	art.texture = null
	var panel := EndingPanel.new()
	panel.scene = _scene_index(panel_name)
	art.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _scene_index(panel_name: String) -> int:
	match panel_name:
		"ending_02":
			return 2
		"ending_03":
			return 3
		"ending_04":
			return 4
		_:
			return 1


# ------------------------------------------------------------------ input

func _input(event: InputEvent) -> void:
	if not _playing:
		if _is_end_shortcut(event) and _can_preview():
			play(true)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		if event.pressed and not event.echo:
			if event.keycode == KEY_ESCAPE:
				if _beat_index >= BEATS.size():
					_return_to_title()
				else:
					_show_title()
			else:
				_advance()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed:
		_advance()
		get_viewport().set_input_as_handled()


func _advance() -> void:
	if _done or not _playing:
		return
	if _beat_index >= BEATS.size():
		_return_to_title()
		return
	var next_i := _beat_index + 1
	if next_i >= BEATS.size():
		_show_title()
		return
	_run_sequence(next_i, _beat_index == -1)


func _is_end_shortcut(event: InputEvent) -> bool:
	if not (event is InputEventKey):
		return false
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return false
	# Underscore is Shift + minus on most layouts; accept either the produced
	# character or the shifted physical key so the preview is easy to hit.
	return key.keycode == KEY_UNDERSCORE \
			or key.physical_keycode == KEY_UNDERSCORE \
			or (key.physical_keycode == KEY_MINUS and key.shift_pressed)


func _can_preview() -> bool:
	if not is_inside_tree():
		return false
	var transition := get_node_or_null("/root/SceneTransition")
	if transition != null and transition.has_method("is_transitioning") \
			and bool(transition.call("is_transitioning")):
		return false
	var battle := get_node_or_null("/root/Battle")
	if battle != null and battle.has_method("is_active") \
			and bool(battle.call("is_active")):
		# Let the duel finish; the real victory will play the ending itself.
		return false
	return true


# ------------------------------------------------------------------ return

func _return_to_title() -> void:
	if _done:
		return
	_done = true
	_kill_all()
	if not _preview:
		# A finished run has no checkpoint to continue from.
		SaveManager.clear_save()
		GameState.reset()
	var transition := get_node_or_null("/root/SceneTransition")
	if transition != null and transition.has_method("change_scene"):
		await transition.call("change_scene", TITLE_SCENE,
				Callable(self, "_hide_after_return"))
	else:
		_hide_after_return()
		get_tree().change_scene_to_file(TITLE_SCENE)


func _hide_after_return() -> void:
	_playing = false
	_done = false
	visible = false
	if _root != null and is_instance_valid(_root):
		_root.visible = false
	get_tree().paused = false
	finished.emit()


func _clear_art(art: TextureRect) -> void:
	art.texture = null
	for child in art.get_children():
		art.remove_child(child)
		child.queue_free()


# ------------------------------------------------------------------ reset

func _reset_ui() -> void:
	_kill_all()
	_root.visible = true
	_black.modulate.a = 0.0
	_clear_art(_art_a)
	_clear_art(_art_b)
	_art_a.modulate.a = 0.0
	_art_b.modulate.a = 0.0
	_art_a.scale = Vector2.ONE
	_art_b.scale = Vector2.ONE
	_art_a.position = Vector2.ZERO
	_art_b.position = Vector2.ZERO
	_art_cur = _art_a
	_scrim.modulate.a = 1.0
	_line.text = ""
	_line.modulate.a = 0.0
	_title.modulate.a = 0.0
	_title.scale = Vector2.ONE * 1.10
	_subtitle.modulate.a = 0.0
	_title_orn.modulate.a = 0.0
	_indicator.text = ""
	_indicator.modulate.a = 1.0
	_prompt.text = "PRESS ANY KEY - ESC TO SKIP"
	_prompt.modulate.a = 1.0
	_letter_top.modulate.a = 0.0
	_letter_bottom.modulate.a = 0.0
	_glow.modulate.a = 0.0
	_glow.scale = Vector2.ONE
	_apply_camera(0.0)


# ------------------------------------------------------------------ tweens

func _kill_seq() -> void:
	if _seq != null and _seq.is_valid():
		_seq.kill()
	_seq = null
	if _dissolve != null and _dissolve.is_valid():
		_dissolve.kill()
	_dissolve = null


func _kill_all() -> void:
	_kill_seq()
	for tw in [_cam, _glow_tw, _fade, _prompt_tw]:
		if tw != null and tw.is_valid():
			tw.kill()
	_cam = null
	_glow_tw = null
	_fade = null
	_prompt_tw = null
