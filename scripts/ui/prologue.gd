extends CanvasLayer
signal finished

const GothUI := preload("res://scripts/ui/gothic_ui.gd")

var _root: Control
var _art: TextureRect
var _scrim: ColorRect
var _heading: Label
var _body: Label
var _indicator: Label
var _prompt: Label
var _tween: Tween
var _fallback: Control = null
var _beat_index: int = 0
var _skipping: bool = false
var _awaiting_input: bool = false

# ------------------------------------------------------------------ layout
const SCREEN_W := 1152.0
const SCREEN_H := 648.0

# Bottom scrim covers the lower half so the story text stays readable over the art.
const SCRIM_TOP := 330.0

const BEAT_HEADING_SIZE := 34
const BEAT_BODY_SIZE := 20
const BODY_MAX_W := 960.0

const BEAT_INDICATOR_X := 26.0
const BEAT_INDICATOR_Y := SCREEN_H - 30.0
const PROMPT_W := 320.0
const PROMPT_MARGIN := 26.0
const PROMPT_Y := SCREEN_H - 30.0

# ------------------------------------------------------------------ timing
const FADE_SECONDS := 0.35
const BEAT_HOLD_SECONDS := 0.10

# ------------------------------------------------------------------ beats
const BEATS := [
	{
		"heading": "THE MELODIA",
		"body": "Long ago, the world ran on one song. People called it the Melodia. Every river, town and forest moved in time with it, and the days had a shape because the song gave them one.",
		"panel": "beat_01",
	},
	{
		"heading": "THE BREAKING",
		"body": "Then one night the song broke. The places that depended on it went quiet and sank into the dark. The ones left behind named them the Lost Worlds, and called the silence that swallowed them the Echo - all that was left of the music was a faint sound, fading away.",
		"panel": "beat_02",
	},
	{
		"heading": "THE HATMAN",
		"body": "The Hatman was once a conductor. He kept the beat for the old court in a black coat and a tall hat. He was there the night the song broke, and he could not hold the beat. He has blamed himself ever since. Now he is the only one who remembers how the song is meant to go, and he carries that memory down into the dungeon.",
		"panel": "beat_03",
	},
	{
		"heading": "THE DUNGEON",
		"body": "The dungeon formed where the broken pieces of the song fell and turned to stone. Its halls are cold and glow blue-green, and the floors sound wrong, like a thousand bad notes waiting under the stones.",
		"panel": "beat_04",
	},
	{
		"heading": "THE QUIET CHANGED THEM",
		"body": "The creatures here were not always monsters. They once listened to the music, and when it stopped, the silence changed them. Slimes creep the cistern. Mushrooms stand in the crypt like a choir that forgot its song. Bats and rats nest in the forge and the vault. Flying eyes drift over the well. Goblins bang on scraps of metal in their den, copying a rhythm they cannot remember. Mimics wait in the dark, pretending to be treasure because they forgot what they used to be.",
		"panel": "beat_05",
	},
	{
		"heading": "PLAYING ALONG",
		"body": "They do not fight with weapons. They fight with rhythm, because rhythm is the only thing left in them, and each one holds a small piece of the Melodia inside its broken beat. So the Hatman does not strike them down. He walks up to each one and plays along until the two are in time. Keep the tempo and his hit is clean; miss, and he feels it. Every creature that finds the beat again gives up a piece of the lost song, and the sealed doors open so he can go deeper - toward the bone hall at the center, where the biggest and oldest silence waits.",
		"panel": "beat_06",
	},
	{
		"heading": "THE PILLAR",
		"body": "At the very end, a pillar rises out of the stone, humming one steady note: the last part of the Melodia, still trying to start over. When the Hatman touches it, the dungeon resets. The rooms close, the creatures return, and he wakes up at the beginning again. He does not know if the pillar is kind or cruel. He only knows the song is not finished, and that somewhere in the loop he has to find the one note that ends the Echo and brings the music back.",
		"panel": "beat_07",
	},
]


func _ready() -> void:
	layer = 200
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_show_beat(0)

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	_art = TextureRect.new()
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_SCALE
	_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_art.modulate.a = 0.0
	_root.add_child(_art)
	_scrim = ColorRect.new()
	_scrim.color = Color(0.02, 0.03, 0.06, 0.78)
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scrim.offset_top = SCRIM_TOP
	_scrim.modulate.a = 0.0
	_root.add_child(_scrim)
	_heading = GothUI.label("", BEAT_HEADING_SIZE, GothUI.CYAN)
	_heading.position = Vector2(60.0, SCREEN_H - 380.0)
	_heading.size = Vector2(SCREEN_W - 120.0, 60.0)
	_root.add_child(_heading)

	_body = GothUI.label("", BEAT_BODY_SIZE, GothUI.TEXT)
	_body.position = Vector2(60.0, 330.0)
	_body.size = Vector2(BODY_MAX_W, 290.0)
	_root.add_child(_body)

	_indicator = GothUI.label("1 / 7", 16, GothUI.DIM)
	_indicator.position = Vector2(BEAT_INDICATOR_X, BEAT_INDICATOR_Y)
	_indicator.size = Vector2(60.0, 20.0)
	_root.add_child(_indicator)

	_prompt = GothUI.label("CONTINUE - press any key", 14, GothUI.MUTED)
	_prompt.size = Vector2(PROMPT_W, 20.0)
	_prompt.position = Vector2(SCREEN_W - PROMPT_MARGIN - PROMPT_W, PROMPT_Y)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_root.add_child(_prompt)

func _show_beat(idx: int) -> void:
	if idx >= BEATS.size():
		queue_free()
		finished.emit()
		return

	var beat := BEATS[idx] as Dictionary
	_indicator.text = str(idx + 1) + " / " + str(BEATS.size())
	_heading.text = beat["heading"]
	_body.text = beat["body"]
	_set_art(beat["panel"])

	_heading.autowrap_mode = TextServer.AUTOWRAP_WORD
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD

	_awaiting_input = false
	_skipping = false

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_art, "modulate:a", 1.0, FADE_SECONDS)
	tw.tween_property(_scrim, "modulate:a", 1.0, FADE_SECONDS)
	tw.tween_property(_heading, "modulate:a", 1.0, FADE_SECONDS)
	tw.tween_property(_body, "modulate:a", 1.0, FADE_SECONDS)
	tw.tween_property(_indicator, "modulate:a", 1.0, FADE_SECONDS)
	tw.tween_property(_prompt, "modulate:a", 1.0, FADE_SECONDS)
	tw.tween_callback(func(): _awaiting_input = true)
	_tween = tw


## Load a beat panel by name, trying several extensions; falls back to null so
## the caller can draw a fallback panel instead.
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


## Show the beat's illustration (or a dark gradient fallback panel when the
## image is missing), fading in with the rest of the beat.
func _set_art(name: String) -> void:
	# A missing panel leaves a fallback behind; drop it before the next beat.
	if _fallback != null and is_instance_valid(_fallback):
		_fallback.queue_free()
		_fallback = null
	var tex := _load_panel(name)
	if tex != null:
		_art.texture = tex
		_art.stretch_mode = TextureRect.STRETCH_SCALE
		_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_art.modulate.a = 0.0
		return

	# Fallback: dark gradient panel with a faint note ornament.
	_art.texture = null
	_art.modulate.a = 1.0
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.add_child(holder)
	_fallback = holder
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


func _input(event: InputEvent) -> void:
	if not _awaiting_input or _skipping:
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


func _advance() -> void:
	if _skipping:
		return
	_skipping = true
	_awaiting_input = false

	var next_idx := _beat_index + 1
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_art, "modulate:a", 0.0, FADE_SECONDS)
	tw.tween_property(_scrim, "modulate:a", 0.0, FADE_SECONDS)
	tw.tween_property(_heading, "modulate:a", 0.0, FADE_SECONDS)
	tw.tween_property(_body, "modulate:a", 0.0, FADE_SECONDS)
	tw.tween_property(_indicator, "modulate:a", 0.0, FADE_SECONDS)
	tw.tween_property(_prompt, "modulate:a", 0.0, FADE_SECONDS)
	tw.tween_callback(func(): _show_beat(next_idx)).set_delay(FADE_SECONDS + BEAT_HOLD_SECONDS)
	_tween = tw
	_beat_index = next_idx


## ESC skips the story straight to the end without quitting or closing the title.
func _skip() -> void:
	if _skipping or not _awaiting_input:
		return
	_skipping = true
	_awaiting_input = false
	if is_instance_valid(_tween):
		_tween.kill()
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_art, "modulate:a", 0.0, FADE_SECONDS * 0.5)
	tw.tween_property(_scrim, "modulate:a", 0.0, FADE_SECONDS * 0.5)
	tw.tween_property(_heading, "modulate:a", 0.0, FADE_SECONDS * 0.5)
	tw.tween_property(_body, "modulate:a", 0.0, FADE_SECONDS * 0.5)
	tw.tween_property(_indicator, "modulate:a", 0.0, FADE_SECONDS * 0.5)
	tw.tween_property(_prompt, "modulate:a", 0.0, FADE_SECONDS * 0.5)
	tw.tween_callback(func(): _finish()).set_delay(FADE_SECONDS * 0.5 + BEAT_HOLD_SECONDS)
	_tween = tw


func _finish() -> void:
	_awaiting_input = false
	_skipping = true
	queue_free()
	finished.emit()

