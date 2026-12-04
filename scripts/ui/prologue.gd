extends CanvasLayer
## Cinematic opening cutscene that plays before a NEW run enters the dungeon.
## Owns the whole presentation (art cross-dissolve, Ken Burns pan, letterbox
## bars, staged subtitles, music) and emits `finished` when done.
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

# Letterbox bar height (top + bottom).
const LETTERBOX_H := 40.0

# The story text sits on the lower third of the frame, on the dark end of
# the scrim, like film subtitles.
const SCRIM_TOP := 300.0
const HEADING_Y := 340.0
const BODY_Y := 396.0

const BEAT_HEADING_SIZE := 30
const BEAT_BODY_SIZE := 19
const BODY_MAX_W := 900.0
const BODY_H := 180.0

const BEAT_INDICATOR_X := 26.0
const BEAT_INDICATOR_Y := SCREEN_H - LETTERBOX_H - 26.0
const PROMPT_W := 320.0
const PROMPT_Y := SCREEN_H - LETTERBOX_H - 26.0

# ------------------------------------------------------------------ timing
const LETTERBOX_SECONDS := 0.6
const FADE_SECONDS := 0.35
const CROSS_DISSOLVE_SECONDS := 0.45
const BEAT_HOLD_SECONDS := 0.10
const CHUNK_GAP_SECONDS := 0.80
const CHUNK_FADE_SECONDS := 0.45
const KEN_BURNS_SECONDS := 6.0

# ------------------------------------------------------------------ beats
# Panels used: beat_01, beat_02, beat_03, beat_05, beat_06, beat_07 (beat_04
# stays in the repo but is unused; the DUNGEON beat is folded into HATMAN).
# Body chunks are revealed one after another automatically.
const BEATS := [
	{
		"heading": "THE MELODIA",
		"panel": "beat_01",
		"chunks": [
			"Long ago, the world ran on one song. People called it the Melodia.",
			"Every river, town and forest moved in time with it, and the days had a shape because the song gave them one.",
		],
		"drift": Vector2(-20.0, 0.0),
	},
	{
		"heading": "THE BREAKING",
		"panel": "beat_02",
		"chunks": [
			"Then one night the song broke. The places that depended on it went quiet and sank into the dark.",
			"The ones left behind named them the Lost Worlds, and called the silence that swallowed them the Echo - all that was left of the music was a faint sound fading away.",
		],
		"drift": Vector2(0.0, -20.0),
	},
	{
		"heading": "THE HATMAN",
		"panel": "beat_03",
		"chunks": [
			"The Hatman was once a conductor. He kept the beat for the old court in a black coat and a tall hat.",
			"He was there the night the song broke, and he could not hold the beat. He has blamed himself ever since.",
			"Now he is the only one who remembers how the song is meant to go, and he carries that memory down into the dungeon, where the broken pieces of the song fell and turned to stone.",
		],
		"drift": Vector2(20.0, 0.0),
	},
	{
		"heading": "THE QUIET CHANGED THEM",
		"panel": "beat_05",
		"chunks": [
			"The creatures here were not always monsters. They once listened to the music, and when it stopped, the silence changed them.",
			"Slimes creep the cistern. Mushrooms stand in the crypt like a choir that forgot its song. Bats and rats nest in the forge and the vault, and flying eyes drift over the well.",
			"Goblins bang on scraps of metal in their den, copying a rhythm they cannot remember. Mimics wait in the dark, pretending to be treasure because they forgot what they used to be.",
		],
		"drift": Vector2(0.0, 20.0),
	},
	{
		"heading": "PLAYING ALONG",
		"panel": "beat_06",
		"chunks": [
			"They do not fight with weapons. They fight with rhythm, because rhythm is the only thing left in them.",
			"So the Hatman does not strike them down. He walks up to each one and plays along until the two are in time.",
			"Keep the tempo and his hit is clean; miss, and he feels it. Every creature that finds the beat again gives up a piece of the lost song, and the sealed doors open so he can go deeper.",
		],
		"drift": Vector2(-15.0, -15.0),
	},
	{
		"heading": "THE PILLAR",
		"panel": "beat_07",
		"chunks": [
			"At the very end, a pillar rises out of the stone in the bone hall at the center, humming one steady note: the last part of the Melodia, still trying to start over.",
			"When the Hatman touches it, the dungeon resets. The rooms close, the creatures return, and he wakes up at the beginning again.",
			"He does not know if the pillar is kind or cruel. He only knows the song is not finished, and that somewhere in the loop he has to find the one note that ends the Echo and brings the music back.",
		],
		"drift": Vector2(15.0, 15.0),
	},
]


var _root: Control
var _backdrop: ColorRect
var _letter_top: ColorRect
var _letter_bottom: ColorRect
var _art_front: TextureRect
var _art_back: TextureRect
var _scrim: TextureRect
var _heading: Label
var _body: Label
var _indicator: Label
var _prompt: Label
var _tween: Tween
var _text_tween: Tween
var _pan_tween: Tween
var _beat_index: int = 0
var _skipping: bool = false
var _awaiting_input: bool = false


func _ready() -> void:
	layer = 200
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	Audio.play_music("res://audio/Music/Deep Resonance.wav")
	# Letterbox bars slide in over ~0.6s when the cutscene opens.
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_letter_top, "modulate:a", 1.0, LETTERBOX_SECONDS)
	tw.tween_property(_letter_bottom, "modulate:a", 1.0, LETTERBOX_SECONDS)
	# First panel arrives once the bars are in, not on top of them.
	tw.tween_callback(func(): _show_beat(0)).set_delay(LETTERBOX_SECONDS)
	_tween = tw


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

	# Letterbox bars: slide in when the cutscene opens, slide out at the end.
	var letter_wrap := Control.new()
	letter_wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	letter_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(letter_wrap)

	_letter_top = ColorRect.new()
	_letter_top.color = Color.BLACK
	_letter_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_letter_top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_letter_top.offset_bottom = -LETTERBOX_H
	_letter_top.modulate.a = 0.0
	letter_wrap.add_child(_letter_top)

	_letter_bottom = ColorRect.new()
	_letter_bottom.color = Color.BLACK
	_letter_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_letter_bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_letter_bottom.offset_top = -LETTERBOX_H
	_letter_bottom.modulate.a = 0.0
	letter_wrap.add_child(_letter_bottom)

	# Two full-rect art layers for cross-dissolve; only one is visible at a time.
	_art_back = _make_art_layer()
	_art_back.modulate.a = 0.0
	_root.add_child(_art_back)
	_art_front = _make_art_layer()
	_art_front.modulate.a = 1.0
	_root.add_child(_art_front)

	# Gradient scrim: transparent at the top -> near-black at the bottom, so
	# the subtitles read like film credits. Code-only, no asset file.
	var grad := Gradient.new()
	grad.colors = [
		Color(0.02, 0.02, 0.04, 0.0),
		Color(0.02, 0.02, 0.04, 0.85),
		Color(0.02, 0.02, 0.04, 0.90),
		Color(0.02, 0.02, 0.04, 0.92),
	]
	var offsets := [0.0, 0.12, 0.22, 1.0]
	grad.offsets = offsets
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_LINEAR
	_scrim = TextureRect.new()
	_scrim.texture = gt
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scrim.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_scrim.offset_top = SCRIM_TOP
	_scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_scrim.stretch_mode = TextureRect.STRETCH_SCALE
	_scrim.modulate.a = 1.0
	_root.add_child(_scrim)

	# Heading: cyan, subtitle-style upper area.
	_heading = GothUI.label("", BEAT_HEADING_SIZE, GothUI.CYAN)
	_heading.position = Vector2(60.0, HEADING_Y)
	_heading.size = Vector2(BODY_MAX_W, 48.0)
	_root.add_child(_heading)

	# Body: light, wrapped, left aligned under the heading.
	_body = GothUI.label("", BEAT_BODY_SIZE, GothUI.TEXT)
	_body.position = Vector2(60.0, BODY_Y)
	_body.size = Vector2(BODY_MAX_W, BODY_H)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD
	_root.add_child(_body)

	# Beat counter ("1 / 6").
	_indicator = GothUI.label("1 / 6", 16, GothUI.DIM)
	_indicator.position = Vector2(BEAT_INDICATOR_X, BEAT_INDICATOR_Y)
	_indicator.size = Vector2(60.0, 20.0)
	_root.add_child(_indicator)

	# Prompt, bottom right, right aligned.
	_prompt = GothUI.label("PRESS ANY KEY - ESC TO SKIP", 14, GothUI.MUTED)
	_prompt.position = Vector2(SCREEN_W - 26.0 - PROMPT_W, PROMPT_Y)
	_prompt.size = Vector2(PROMPT_W, 20.0)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_root.add_child(_prompt)


func _make_art_layer() -> TextureRect:
	var t := TextureRect.new()
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Painted panels, not pixel art: NEAREST shimmers (looks shaky) at the
	# fractional 1.125x display scale, LINEAR pans smoothly.
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return t


## Show beat `idx`: cross-dissolve art onto the hidden layer, start the Ken
## Burns pan, then stage the first subtitle chunk.
func _show_beat(idx: int) -> void:
	if idx >= BEATS.size():
		_finish()
		return
	_beat_index = idx

	# The previous beat's tweens must not carry over: a stale dissolve
	# callback would restart the pan (or the text) on top of the new beat.
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if _pan_tween != null and _pan_tween.is_valid():
		_pan_tween.kill()
		_pan_tween = null

	var beat := BEATS[idx] as Dictionary
	var drift: Vector2 = beat["drift"]
	_indicator.text = str(idx + 1) + " / " + str(BEATS.size())

	# Cross-dissolve: put new texture on the hidden layer, fade it in while
	# the current front fades out. Screen is never transparent.
	var hidden := _art_back if _art_front.modulate.a > 0.5 else _art_front
	var visible := _art_front if hidden == _art_back else _art_back
	_set_art_layer(hidden, beat["panel"])
	hidden.modulate.a = 0.0
	visible.modulate.a = 1.0
	# The incoming panel starts centred and slightly zoomed in, so the pan
	# always has room to move without showing an edge.
	hidden.pivot_offset = Vector2(SCREEN_W * 0.5, SCREEN_H * 0.5)
	hidden.scale = Vector2.ONE * 1.08
	hidden.position = -drift * 0.5

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(hidden, "modulate:a", 1.0, CROSS_DISSOLVE_SECONDS)
	tw.tween_property(visible, "modulate:a", 0.0, CROSS_DISSOLVE_SECONDS)
	# Swap which layer is "front" once the dissolve completes.
	tw.tween_callback(func():
		_art_front = hidden
		_art_back = visible
		# Start the Ken Burns pan on the new front layer.
		_start_ken_burns(_art_front, drift)
	).set_delay(CROSS_DISSOLVE_SECONDS)

	_awaiting_input = false
	_skipping = false

	# Heading comes in with the first chunk.
	_heading.text = beat["heading"]
	_heading.modulate.a = 0.0
	_body.text = ""
	_body.modulate.a = 0.0

	tw.tween_callback(_show_first_chunk).set_delay(CROSS_DISSOLVE_SECONDS + BEAT_HOLD_SECONDS)
	_tween = tw


## Start the subtitle chain unless a fast reader already revealed the text.
func _show_first_chunk() -> void:
	if not _awaiting_input:
		_show_chunk(0)


## Apply a texture (or the dark-gradient fallback) to an art layer.
func _set_art_layer(layer: TextureRect, name: String) -> void:
	# Remove any stale fallback children first.
	while layer.get_child_count() > 0:
		layer.get_child(0).queue_free()

	var tex := _load_panel(name)
	if tex != null:
		layer.texture = tex
		layer.stretch_mode = TextureRect.STRETCH_SCALE
		layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		layer.modulate.a = 1.0
		return

	# Fallback: dark gradient panel with a faint note ornament.
	layer.texture = null
	layer.modulate.a = 1.0
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(holder)
	var grad := ColorRect.new()
	grad.color = Color(0.09, 0.07, 0.12, 1.0)
	grad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(grad)
	var note := GothUI.ornament(GothUI.ORN_CROSS, Color(0.3, 0.28, 0.4, 0.35))
	note.modulate.a = 0.0
	holder.add_child(note)
	var tw := create_tween()
	tw.tween_property(note, "modulate:a", 0.35, 1.0)


func _load_panel(name: String) -> Texture2D:
	var paths := [
		"res://Assets/UI/prologue/" + name + ".png",
		"res://Assets/UI/prologue/" + name + ".jpg",
		"res://Assets/UI/prologue/" + name + ".webp",
	]
	for p in paths:
		var res := load(p)
		if res is Texture2D:
			return res as Texture2D
	return null


## Slow Ken Burns: scale 1.08 -> 1.14 over ~6s, pivot centre, plus a small
## drift in a per-beat direction so edges never show.
func _start_ken_burns(layer: TextureRect, drift: Vector2) -> void:
	layer.pivot_offset = Vector2(SCREEN_W * 0.5, SCREEN_H * 0.5)
	layer.scale = Vector2.ONE * 1.08
	layer.position = -drift * 0.5
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(layer, "scale", Vector2.ONE * 1.14, KEN_BURNS_SECONDS)
	tw.tween_property(layer, "position", drift * 0.5, KEN_BURNS_SECONDS)
	_pan_tween = tw


## Reveal subtitle chunk `ci` with a fade + small 12px rise.
func _show_chunk(ci: int) -> void:
	var beat := BEATS[_beat_index] as Dictionary
	var chunks := beat["chunks"] as Array
	if ci >= chunks.size():
		_awaiting_input = true
		return

	# Chunks stack up: each new line is added to the ones already read.
	var text := ""
	for i in range(ci + 1):
		if i > 0:
			text += "\n"
		text += str(chunks[i])
	_body.text = text
	_body.position = Vector2(60.0, BODY_Y - 12.0)

	var tw := create_tween()
	tw.set_parallel(true)
	if ci == 0:
		# Heading comes in with the first chunk.
		_heading.modulate.a = 0.0
		_body.modulate.a = 0.0
		tw.tween_property(_heading, "modulate:a", 1.0, CHUNK_FADE_SECONDS)
		tw.tween_property(_body, "modulate:a", 1.0, CHUNK_FADE_SECONDS)
		tw.tween_property(_body, "position:y", BODY_Y, CHUNK_FADE_SECONDS)
	else:
		# Later chunks brighten the whole block instead of re-fading it.
		_body.modulate.a = 0.6
		tw.tween_property(_body, "modulate:a", 1.0, CHUNK_FADE_SECONDS)
	# The whole chunk chain lives in this one tween (fade -> gap -> next
	# chunk), so killing it stops every pending reveal. No dangling timers.
	tw.chain().tween_interval(CHUNK_GAP_SECONDS)
	tw.chain().tween_callback(func(): _show_chunk(ci + 1))
	_text_tween = tw


func _input(event: InputEvent) -> void:
	if _skipping:
		return
	if event is InputEventKey:
		if event.pressed and not event.echo:
			if event.keycode == KEY_ESCAPE:
				_skip()
			else:
				_advance()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		if event.pressed:
			_advance()
			get_viewport().set_input_as_handled()


## A press while text is still revealing finishes the text instead of eating
## the input; the next press advances the beat.
func _reveal_all_chunks() -> void:
	if _text_tween != null and _text_tween.is_valid():
		_text_tween.kill()
	_text_tween = null
	var beat := BEATS[_beat_index] as Dictionary
	var chunks := beat["chunks"] as Array
	var text := ""
	for i in chunks.size():
		if i > 0:
			text += "\n"
		text += str(chunks[i])
	_body.text = text
	_body.position = Vector2(60.0, BODY_Y)
	_heading.modulate.a = 1.0
	_body.modulate.a = 1.0
	_awaiting_input = true


## Advance to the next beat (the text reveals itself; no per-chunk click).
func _advance() -> void:
	if _skipping:
		return
	if not _awaiting_input:
		_reveal_all_chunks()
		return
	_awaiting_input = false
	if _text_tween != null and _text_tween.is_valid():
		_text_tween.kill()
	# The panel cross-dissolves into the next beat, so there is no dip to
	# black and the title screen never shows through.
	_show_beat(_beat_index + 1)


## ESC skips straight to the end (quick fade out, then emit finished).
func _skip() -> void:
	if _skipping:
		return
	_skipping = true
	_awaiting_input = false
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if _text_tween != null and _text_tween.is_valid():
		_text_tween.kill()
	if _pan_tween != null and _pan_tween.is_valid():
		_pan_tween.kill()
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_art_front, "modulate:a", 0.0, FADE_SECONDS * 0.5)
	tw.tween_property(_art_back, "modulate:a", 0.0, FADE_SECONDS * 0.5)
	tw.tween_property(_scrim, "modulate:a", 0.0, FADE_SECONDS * 0.5)
	tw.tween_property(_heading, "modulate:a", 0.0, FADE_SECONDS * 0.5)
	tw.tween_property(_body, "modulate:a", 0.0, FADE_SECONDS * 0.5)
	tw.tween_property(_indicator, "modulate:a", 0.0, FADE_SECONDS * 0.5)
	tw.tween_property(_prompt, "modulate:a", 0.0, FADE_SECONDS * 0.5)
	tw.tween_property(_letter_top, "modulate:a", 0.0, FADE_SECONDS * 0.5)
	tw.tween_property(_letter_bottom, "modulate:a", 0.0, FADE_SECONDS * 0.5)
	tw.tween_callback(func(): _finish()).set_delay(FADE_SECONDS * 0.5 + BEAT_HOLD_SECONDS)
	_tween = tw


func _finish() -> void:
	_awaiting_input = false
	_skipping = true
	queue_free()
	finished.emit()
