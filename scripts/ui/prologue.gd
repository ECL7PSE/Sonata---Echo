extends CanvasLayer
## Cinematic opening cutscene played before a NEW run enters the dungeon.
##
## One continuous camera move, not a slide deck: a single slow zoom (with a
## slight rise) runs across the whole intro, painted panels cross-dissolve
## beneath it, and each beat shows exactly one line of story text. Opens on
## black with a slow-breathing glow, closes on an "ECHO" title card, then
## emits `finished` exactly once so start_screen.gd can start the run.
##
## Any key/click jumps to the next beat; ESC skips straight to the end.
##
## Usage (from start_screen.gd):
##     var p := load("res://scripts/ui/prologue.gd").new()
##     add_child(p)
##     p.finished.connect(_start_game)

signal finished

const GothUI := preload("res://scripts/ui/gothic_ui.gd")

# ------------------------------------------------------------------ layout
const SCREEN_W := 1152.0
const SCREEN_H := 648.0
const CENTER := Vector2(SCREEN_W * 0.5, SCREEN_H * 0.5)

const LETTERBOX_H := 40.0

# The one story line per beat: centered on the lower third, over the scrim.
const LINE_X := 146.0
const LINE_Y := 436.0
const LINE_W := 860.0
const LINE_H := 96.0
const LINE_SIZE := 20

# Title card.
const TITLE_W := 420.0
const TITLE_Y := 226.0
const TITLE_SIZE := 72
const TITLE_ORN_W := 320.0
const TITLE_ORN_Y := 344.0

const BEAT_INDICATOR_X := 26.0
const BEAT_INDICATOR_Y := SCREEN_H - LETTERBOX_H - 26.0
const PROMPT_W := 320.0
const PROMPT_Y := SCREEN_H - LETTERBOX_H - 26.0

# ------------------------------------------------------------------ pacing
# Per beat: panel dissolves in (0.0-1.4), text fades in (1.0-1.9), holds,
# text fades out (7.0-8.0), next beat's dissolve takes over seamlessly.
const OPEN_SECONDS := 3.2        # breathing glow on black before panel 1
const BEAT_SECONDS := 8.0        # full life of one beat
const DISSOLVE_SECONDS := 1.4    # panel cross-dissolve
const TEXT_IN_DELAY := 1.0       # text waits for the panel to resolve
const TEXT_IN_SECONDS := 0.9
const TEXT_OUT_SECONDS := 1.0
# Keep positive: the quiet middle of each beat.
const BEAT_HOLD_SECONDS := BEAT_SECONDS - TEXT_IN_DELAY - TEXT_IN_SECONDS - TEXT_OUT_SECONDS
const TITLE_FADE_SECONDS := 1.6  # panels sink to black before the card
const TITLE_IN_SECONDS := 1.8
const TITLE_HOLD_SECONDS := 4.5  # the ECHO card holds before handing back
const FINISH_SECONDS := 0.6
const LETTERBOX_SECONDS := 0.6

# The camera: one tween for the whole intro, one direction. Zoom only grows,
# drift only rises, so the motion never reverses and never pops at a beat
# change. Both art layers receive the exact same transform every frame, so
# cross-dissolves are pixel-continuous by construction.
const CAM_ZOOM_START := 1.06
const CAM_ZOOM_END := 1.26
const CAM_DRIFT_Y_START := 8.0
const CAM_DRIFT_Y_END := -10.0

# Breathing glow (open + title card).
const GLOW_SIZE := 760.0
const GLOW_A_LOW := 0.10
const GLOW_A_HIGH := 0.22
const GLOW_BREATH_SECONDS := 3.4

# ------------------------------------------------------------------ beats
# One panel + one line each. beat_04/beat_06 stay in the repo, unused. A
# missing texture degrades to a dark gradient + ornament, never a crash.
const BEATS := [
	{
		"panel": "beat_01",
		"text": "Long ago, the world ran on one song. They called it the Melodia.",
	},
	{
		"panel": "beat_02",
		"text": "Then one night, the song broke. The silence that followed was called the Echo.",
	},
	{
		"panel": "beat_03",
		"text": "The Hatman kept the beat for the old court. He was there when it broke. He has blamed himself ever since.",
	},
	{
		"panel": "beat_05",
		"text": "The creatures of the deep hold pieces of the lost song. Play along, and they let go.",
	},
	{
		"panel": "beat_07",
		"text": "Below it all, a pillar hums one steady note. Find the note that ends the Echo.",
	},
]

var _root: Control
var _backdrop: ColorRect
var _letter_top: ColorRect
var _letter_bottom: ColorRect
var _glow: TextureRect
var _art_a: TextureRect
var _art_b: TextureRect
var _art_cur: TextureRect
var _scrim: TextureRect
var _line: Label
var _title: Label
var _title_orn: Control
var _indicator: Label
var _prompt: Label

var _seq: Tween        # beat pacing: text in/hold/out, auto-advance, title
var _dissolve: Tween   # current panel cross-dissolve (killed before reborn)
var _cam: Tween        # the one continuous camera move
var _glow_tw: Tween    # breathing loop
var _letter_tw: Tween  # letterbox slide-in

var _beat_index: int = -1
var _done: bool = false


func _ready() -> void:
	layer = 200
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	Audio.play_music("res://audio/Music/Deep Resonance.wav")
	_start_glow()
	_start_camera()
	_run_sequence(0)
	# Letterbox bars slide in over the art while the glow breathes.
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_letter_top, "modulate:a", 1.0, LETTERBOX_SECONDS)
	tw.tween_property(_letter_bottom, "modulate:a", 1.0, LETTERBOX_SECONDS)
	_letter_tw = tw


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	# Opaque near-black backdrop so the title screen can never show through.
	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.02, 0.024, 0.039, 1.0)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_backdrop)

	# Breathing glow: a code-made radial bloom behind everything. It opens
	# the intro on black and returns behind the final title card.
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

	# Two full-rect art layers for cross-dissolve; both are driven by the
	# one camera, so whichever pair is mid-dissolve stays in lockstep.
	_art_a = _make_art_layer()
	_art_a.modulate.a = 0.0
	_root.add_child(_art_a)
	_art_b = _make_art_layer()
	_art_b.modulate.a = 0.0
	_root.add_child(_art_b)
	_art_cur = _art_a

	# Gradient scrim: transparent at the top -> near-black at the bottom, so
	# the story line reads like film subtitles. Code-only, no asset file.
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
	_scrim.offset_top = 300.0
	_scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_scrim.stretch_mode = TextureRect.STRETCH_SCALE
	_root.add_child(_scrim)

	# Letterbox bars drawn OVER the art, so the frame reads as cinema.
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

	# The single story line, centered like a film subtitle.
	_line = GothUI.label("", LINE_SIZE, GothUI.TEXT)
	_line.position = Vector2(LINE_X, LINE_Y)
	_line.size = Vector2(LINE_W, LINE_H)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.modulate.a = 0.0
	_root.add_child(_line)

	# Final title card, hidden until the last beat has sunk to black.
	_title = GothUI.label("ECHO", TITLE_SIZE, GothUI.CYAN)
	_title.position = Vector2((SCREEN_W - TITLE_W) * 0.5, TITLE_Y)
	_title.size = Vector2(TITLE_W, 96.0)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.pivot_offset = Vector2(TITLE_W * 0.5, 48.0)
	_title.modulate.a = 0.0
	_root.add_child(_title)

	var orn_holder := Control.new()
	orn_holder.position = Vector2((SCREEN_W - TITLE_ORN_W) * 0.5, TITLE_ORN_Y)
	orn_holder.size = Vector2(TITLE_ORN_W, 30.0)
	orn_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	orn_holder.modulate.a = 0.0
	orn_holder.add_child(GothUI.ornament(GothUI.ORN_DIVIDER, GothUI.BORDER_DIM,
			GothUI.CRIMSON))
	_title_orn = orn_holder
	_root.add_child(_title_orn)

	# Beat counter ("1 / 5"), blank until the first panel lands.
	_indicator = GothUI.label("", 16, GothUI.DIM)
	_indicator.position = Vector2(BEAT_INDICATOR_X, BEAT_INDICATOR_Y)
	_indicator.size = Vector2(60.0, 20.0)
	_root.add_child(_indicator)

	# Prompt, bottom right, right aligned.
	_prompt = GothUI.label("PRESS ANY KEY - ESC TO SKIP", 14, GothUI.MUTED)
	_prompt.position = Vector2(SCREEN_W - 26.0 - PROMPT_W, PROMPT_Y)
	_prompt.size = Vector2(PROMPT_W, 20.0)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_root.add_child(_prompt)

	# Park the camera at its opening framing until the move begins.
	_apply_camera(0.0)


func _make_art_layer() -> TextureRect:
	var t := TextureRect.new()
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Painted panels, not pixel art: NEAREST shimmers (looks shaky) at the
	# fractional display scale, LINEAR pans smoothly.
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return t


# ------------------------------------------------------------------ pacing

## The whole intro as ONE sequential tween: open beat -> beats -> title card.
## Input kills and rebuilds this from any beat; the camera never restarts.
func _run_sequence(start_i: int, skip_open: bool = false) -> void:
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
	tw.tween_interval(TITLE_HOLD_SECONDS)
	tw.tween_callback(_finish)
	_seq = tw


## Beat `i` begins: load its panel onto the hidden layer and cross-dissolve.
## Both layers share the camera transform, so the dissolve is seamless even
## when a fast reader cuts the previous one short.
func _begin_beat(i: int) -> void:
	_beat_index = i
	var beat := BEATS[i] as Dictionary
	var nxt := _art_b if _art_cur == _art_a else _art_a
	_set_art_layer(nxt, str(beat["panel"]))
	_line.text = str(beat["text"])
	_line.modulate.a = 0.0
	_indicator.text = str(i + 1) + " / " + str(BEATS.size())

	if _dissolve != null and _dissolve.is_valid():
		_dissolve.kill()
	var tw := create_tween()
	tw.set_parallel(true)
	tw.set_trans(Tween.TRANS_SINE)
	tw.set_ease(Tween.EASE_IN_OUT)
	# Fade from the CURRENT alphas: no snapping, even mid-dissolve.
	tw.tween_property(nxt, "modulate:a", 1.0, DISSOLVE_SECONDS)
	tw.tween_property(_art_cur, "modulate:a", 0.0, DISSOLVE_SECONDS)
	# The open glow gives way to the first panel.
	if _glow_tw != null and _glow_tw.is_valid():
		_glow_tw.kill()
		_glow_tw = null
	if _glow.modulate.a > 0.005:
		tw.tween_property(_glow, "modulate:a", 0.0, DISSOLVE_SECONDS)
	_dissolve = tw
	_art_cur = nxt


## The finale: panels sink to black, ECHO rises on the glow, holds, and the
## sequence tween calls _finish.
func _show_title() -> void:
	_beat_index = BEATS.size()
	_line.text = ""
	_indicator.text = ""
	_prompt.text = "PRESS ANY KEY"
	if _dissolve != null and _dissolve.is_valid():
		_dissolve.kill()
	var tw := create_tween()
	tw.set_parallel(true)
	tw.set_trans(Tween.TRANS_SINE)
	tw.set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_art_a, "modulate:a", 0.0, TITLE_FADE_SECONDS)
	tw.tween_property(_art_b, "modulate:a", 0.0, TITLE_FADE_SECONDS)
	tw.tween_property(_scrim, "modulate:a", 0.0, TITLE_FADE_SECONDS)
	_start_glow()
	_title.modulate.a = 0.0
	_title.scale = Vector2.ONE * 1.10
	_title_orn.modulate.a = 0.0
	tw.tween_property(_title, "modulate:a", 1.0, TITLE_IN_SECONDS)
	tw.tween_property(_title, "scale", Vector2.ONE, TITLE_IN_SECONDS) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(_title_orn, "modulate:a", 1.0, TITLE_IN_SECONDS) \
			.set_delay(TITLE_IN_SECONDS * 0.5)
	_dissolve = tw


## The slow-breathing glow: alpha and scale rise and fall on a sine loop.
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


## ONE camera tween for the whole intro: it starts after the open and runs
## across all five beats. Beat changes never touch it, so the move is
## continuous no matter how fast the player advances.
func _start_camera() -> void:
	var total: float = BEAT_SECONDS * float(BEATS.size())
	var tw := create_tween()
	var step := tw.tween_method(_apply_camera, 0.0, 1.0, total)
	step.set_delay(OPEN_SECONDS)
	step.set_trans(Tween.TRANS_SINE)
	step.set_ease(Tween.EASE_IN_OUT)
	_cam = tw


## Both art layers get the same transform from one progress value, so a
## cross-dissolve is two copies of the same frame fading - never a pop.
## Zoom grows monotonically and the rise never reverses.
func _apply_camera(t: float) -> void:
	var s: float = lerpf(CAM_ZOOM_START, CAM_ZOOM_END, t)
	var y: float = lerpf(CAM_DRIFT_Y_START, CAM_DRIFT_Y_END, t)
	var arts: Array[TextureRect] = [_art_a, _art_b]
	for art in arts:
		art.pivot_offset = CENTER
		art.scale = Vector2(s, s)
		art.position = Vector2(0.0, y)


# ------------------------------------------------------------------ panels

## Apply a texture (or the dark-gradient fallback) to an art layer. Alpha is
## owned by the dissolve tween and is never touched here.
func _set_art_layer(art: TextureRect, panel_name: String) -> void:
	# Remove any stale fallback children first.
	while art.get_child_count() > 0:
		art.get_child(0).queue_free()

	var tex := _load_panel(panel_name)
	if tex != null:
		art.texture = tex
		return

	# Fallback: dark gradient panel with a faint ornament.
	art.texture = null
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.add_child(holder)
	var fill := ColorRect.new()
	fill.color = Color(0.09, 0.07, 0.12, 1.0)
	fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(fill)
	var note := GothUI.ornament(GothUI.ORN_CROSS, Color(0.3, 0.28, 0.4, 0.35))
	note.modulate.a = 0.0
	holder.add_child(note)
	# Bound to the note, so it dies with it on fast clicking.
	var tw := note.create_tween()
	tw.tween_property(note, "modulate:a", 0.35, 1.0)


func _load_panel(panel_name: String) -> Texture2D:
	var paths := [
		"res://Assets/UI/prologue/" + panel_name + ".png",
		"res://Assets/UI/prologue/" + panel_name + ".jpg",
		"res://Assets/UI/prologue/" + panel_name + ".webp",
	]
	for p in paths:
		var res := load(p)
		if res is Texture2D:
			return res as Texture2D
	return null


# ------------------------------------------------------------------ input

func _input(event: InputEvent) -> void:
	if _done:
		return
	if event is InputEventKey:
		if event.pressed and not event.echo:
			if event.keycode == KEY_ESCAPE:
				_finish()
			else:
				_advance()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		if event.pressed:
			_advance()
			get_viewport().set_input_as_handled()


## Any key/click: jump to the next beat (the camera keeps its own pace), or
## end the hold early once the title card is up.
func _advance() -> void:
	if _done:
		return
	var next_i: int = _beat_index + 1
	if next_i >= BEATS.size():
		_finish()
		return
	# A press during the black open (index -1) starts the first panel now
	# instead of queueing another full open wait.
	_run_sequence(next_i, _beat_index == -1)


## ESC or the natural end: one quick fade to black, then `finished` exactly
## once. The dungeon music is already the same file, so the handover is
## seamless on the audio side too.
func _finish() -> void:
	if _done:
		return
	_done = true
	_kill_all()
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_art_a, "modulate:a", 0.0, FINISH_SECONDS)
	tw.tween_property(_art_b, "modulate:a", 0.0, FINISH_SECONDS)
	tw.tween_property(_glow, "modulate:a", 0.0, FINISH_SECONDS)
	tw.tween_property(_scrim, "modulate:a", 0.0, FINISH_SECONDS)
	tw.tween_property(_line, "modulate:a", 0.0, FINISH_SECONDS)
	tw.tween_property(_title, "modulate:a", 0.0, FINISH_SECONDS)
	tw.tween_property(_title_orn, "modulate:a", 0.0, FINISH_SECONDS)
	tw.tween_property(_indicator, "modulate:a", 0.0, FINISH_SECONDS)
	tw.tween_property(_prompt, "modulate:a", 0.0, FINISH_SECONDS)
	tw.tween_property(_letter_top, "modulate:a", 0.0, FINISH_SECONDS)
	tw.tween_property(_letter_bottom, "modulate:a", 0.0, FINISH_SECONDS)
	tw.chain().tween_callback(_emit_finished)
	_seq = tw


func _emit_finished() -> void:
	queue_free()
	finished.emit()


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
	if _cam != null and _cam.is_valid():
		_cam.kill()
	_cam = null
	if _glow_tw != null and _glow_tw.is_valid():
		_glow_tw.kill()
	_glow_tw = null
	if _letter_tw != null and _letter_tw.is_valid():
		_letter_tw.kill()
	_letter_tw = null
