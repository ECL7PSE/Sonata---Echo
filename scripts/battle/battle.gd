extends CanvasLayer
## Continuous rhythm duel. Notes stay live against the song clock; no turn waits
## or score-based slime kills remain.
##
## Registered as the `Battle` autoload. Headless runs (the test suites) never
## build the UI and never start a duel, so game logic tests stay deterministic.

signal finished

const PIXEL_FONT := preload("res://Assets/UI/pixel_ui/font/pixel_ui_font.fnt")
const ART_DIR := "res://Assets/UI/battle/"
const HP_DIR := "res://Assets/UI/Health_Bar/"
const DuelData := preload("res://scripts/battle/duel_content.gd")
const GemPickup := preload("res://scripts/items/gem_pickup.gd")

const ATTACK := 0
const IDLE := 1
const FEINT := 2
## The fourth rail: a heavy strike that lands harder than the rest.
const HEAVY := 3
const LANES := 4

# Vertical highway: four lanes, notes fall from the top to the judge line.
const TRACK_X := 344.0
const TRACK_W := 464.0
const LANE_W := 116.0
const TRACK_TOP := 112.0
const JUDGE_Y := 506.0
const NOTE_SIZE := 64.0
const LANE_CENTER := [402.0, 518.0, 634.0, 750.0]
const SPEED := 430.0
const BEAT_DOTS := 4
const NOTE_TRAVEL_TIME := (JUDGE_Y - TRACK_TOP) / SPEED
const START_DELAY := 3.0
const PRE_ROLL := START_DELAY if START_DELAY > NOTE_TRAVEL_TIME else NOTE_TRAVEL_TIME
const PERFECT_WINDOW := 0.10
const GOOD_WINDOW := 0.24
const CHART_SYNC_OFFSET := 0.10
const INPUT_OFFSET := -CHART_SYNC_OFFSET
const HOLD_MIN_BEATS := 1
const HOLD_MAX_BEATS := 3
const HOLD_CHANCE := 0.20
const HOLD_END_WINDOW := 0.12
const HOLD_TICK_SCORE := 5
const HOLD_TICK_INTERVAL := 0.5
const HIT_SFX_VOLUME_DB := -12.0
const HOLD_TICK_VOLUME_DB := -18.0
const HOLD_TICK_SFX_MIN_INTERVAL := 0.35
const MISS_SFX_VOLUME_DB := -12.0
const BLACK_NOTE_HIT_VOLUME_DB := -10.0
const HOLD_BREAK_SFX_VOLUME_DB := -12.0
const MUSIC_VOLUME_DB := 0.0
const SFX_BUS_VOLUME_DB := -6.0
const CHART_SEED := 20261204
const BLACK_NOTE_CHANCE := 0.40
const BLACK_NOTE_MIN_GAP := 2.4
const BLACK_NOTE_DAMAGE := 1
const MISS_DAMAGE := 1
const MIN_COINS := 40
const MAX_COINS := 53
# Duel HP bars: a red pill fill, with the skull frame laid over the player side.
# Sized to stay clear of the highway on the left rather than crowding its lanes.
const BAR_W := 240.0
const BAR_H := 20.0
const BAR_X := 48.0
const BAR_Y := 86.0
const BAR_GAP := 12.0
const BAR_FRAME_W := 260.0
## Where the duelists stand, and how big they are drawn. The player keeps a
## fixed left margin; the enemy is centered in the free strip to the right of
## the board (see _enemy_home_x).
const PORTRAIT_X_PLAYER := 190.0
const PORTRAIT_Y := 430.0
## Clear space kept between a wide enemy sprite and the board / screen edge.
const PORTRAIT_GAP := 20.0
const PORTRAIT_H := 215.0
const ROW_COLORS := [Color("#d42434"), Color("#f2eef7"), Color("#9a6cf0"), Color("#f0b429")]
const RED := Color("#d42434")
const TEAL := Color("#4fead1")
const CYAN := Color("#4fead1")
# Judgement SFX: one hit thud per lane, a perfect sparkle, and a dull miss.
const SFX_HIT := ["res://audio/sfx/hit_attack.wav", "res://audio/sfx/hit_rest.wav",
	"res://audio/sfx/hit_feint.wav", "res://audio/sfx/hit_attack.wav"]
const SFX_PERFECT := "res://audio/sfx/perfect.wav"
const SFX_MISS := "res://audio/sfx/miss.wav"
const SFX_POOL := 4

var _active := false
var _ending := false
var last_result: StringName = &""
var _root: Control
var _enemy: Node
var _player: Node2D
var _beat_sec := 0.5
var _pattern: Array = []
var _judged: Array = []
var _notes: Array = []
var _black_pattern: Array = []
var _black_judged: Array = []
var _black_notes: Array = []
var _penalty := 1
var _feedback: Label
var _combo_label: Label
var _countdown_label: Label
var _hit_line: ColorRect
var _hit_glow: ColorRect
var _enemy_name: Label
var _pbar_fill: TextureRect
var _hud: Node
var _music: AudioStreamPlayer
var _sfx: Array[AudioStreamPlayer] = []
var _sfx_cache: Dictionary = {}
var _player_portrait: Node2D
var _enemy_portrait: Node2D
var _beat_dots: Array[Control] = []
var _pip_tex: Array[Texture2D] = []
var _lane_glow: Array[ColorRect] = []
var _bob := 0.0
# Note fall speed for this duel, from the player's note-speed setting.
var _speed := SPEED
# Recoil kick on the enemy portrait when the player lands a note.
var _enemy_recoil := 0.0
var _combo := 0
var _score := 0
var _p_target := 1.0
var _p_show := 1.0
var _art_cache: Dictionary = {}
# Active long notes, one slot per lane: the charts allow a few holds at once,
# and cross-lane taps never cancel them.
var _hold_note: Array[int] = [-1, -1, -1, -1]
var _hold_key: Array[int] = [0, 0, 0, 0]
var _hold_start_time: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _hold_tick_index: Array[int] = [0, 0, 0, 0]
var _hold_last_tick_sfx_time: Array[float] = [-1.0e20, -1.0e20, -1.0e20, -1.0e20]
var _hold_delta_time: Array[float] = [0.0, 0.0, 0.0, 0.0]
# Which finger is holding each lane down on a touchscreen (the keyboard uses
# _hold_key); either source counts as holding the lane.
var _lane_touch: Array[int] = [-1, -1, -1, -1]
var _chart_time := -PRE_ROLL
var _lead_started_usec := 0
var _song_started := false
var _song_length := 0.0
var _coin_reward := 0
var _player_process_mode_before_victory := Node.PROCESS_MODE_INHERIT
# Duel actors are drawn as portraits over a dimmed dungeon, so their world
# bodies are hidden for the length of the fight and restored afterwards.
var _player_was_visible := true
var _enemy_was_visible := true
var _chart_rng := RandomNumberGenerator.new()
var _duel_bus_mix_saved := false
var _previous_music_bus_volume_db := 0.0
var _previous_sfx_bus_volume_db := 0.0
## Current boss duel phase: 1 for the opening rhythm battle, 2 for the final
## rhythm battle after the Lich King's transformation. Kept at 1 for every
## non-boss species.
var _phase := 1
## Set once phase 2 has begun so the transformation can never run a second time.
var _phase_2_started := false
## Horizontal offset applied to the rhythm board so its outer frame stays
## centered on the actual viewport width. Recalculated whenever the window
## changes size; exactly zero at the 1152px desktop design width.
var _track_offset_x := 0.0
## The highway layer. Every board element lives here so one position shift keeps
## the whole board centered. Lane centres are the design-space values.
var _board: Control = null
var _lane_centers: Array[float] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	if DisplayServer.get_name() == "headless":
		return
	_build()


func is_active() -> bool:
	return _active


func start(enemy: Node, player: Node2D, phase: int = 1) -> void:
	if _active or _ending or enemy == null or player == null:
		return
	if DisplayServer.get_name() == "headless":
		return
	if not is_instance_valid(enemy) or not is_instance_valid(player):
		return
	var transition := get_node_or_null("/root/SceneTransition")
	if transition == null:
		push_error("Battle requires the SceneTransition autoload.")
		return
	if transition.is_transitioning():
		return

	_enemy = enemy
	_player = player
	_phase = maxi(phase, int(enemy.get("phase"))) if bool(enemy.get("boss")) else phase
	_phase_2_started = _phase >= 2
	_active = true
	last_result = &""

	var transitioned: bool = await transition.run_action(
			Callable(self, "_prepare_battle"), true)
	if not transitioned:
		_active = false
		_enemy = null
		_player = null
		return
	_start_chart()


func _prepare_battle() -> void:
	_combo = 0
	_score = 0
	_coin_reward = 0
	_clear_hold()
	_refresh_combo()
	_penalty = MISS_DAMAGE
	_enemy_name.text = _species_key()
	_hud = get_tree().current_scene.get_node_or_null("HealthUI")
	if _hud != null:
		_hud.visible = false
	var health_callable := Callable(self, "_refresh_player_bar")
	if _player.has_signal("health_changed") \
			and not _player.is_connected("health_changed", health_callable):
		_player.health_changed.connect(_refresh_player_bar)
	_refresh_player_bar()
	_clear_duelists()
	_build_duelists()
	# The camera parks on the player while the duel runs, which would freeze the
	# dungeon sprite right in the middle of the highway. The portraits carry the
	# fight, so the world bodies stay hidden until the duel ends.
	_player_was_visible = _player.visible
	_player.visible = false
	if _enemy != null and is_instance_valid(_enemy):
		_enemy_was_visible = _enemy.visible
		_enemy.visible = false
	_root.visible = true
	_root.modulate.a = 1.0
	var death_callable := Callable(self, "_on_player_died")
	if _player.has_signal("died") and not _player.is_connected("died", death_callable):
		_player.died.connect(_on_player_died)


## Crops the transparent export margin off a Canva PNG and caches the result.
func _art(file_name: String, dir := ART_DIR) -> Texture2D:
	var key := dir + file_name
	if _art_cache.has(key):
		return _art_cache[key]
	var tex: Texture2D = load(key)
	if tex == null:
		return null
	var img := tex.get_image()
	if img == null:
		return tex
	var used := img.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0:
		return tex
	var atlas := AtlasTexture.new()
	atlas.atlas = tex
	atlas.region = Rect2(used)
	_art_cache[key] = atlas
	return atlas


## The white serif letter inside a keycap export, with the thin red frame
## trimmed away (the frame is drawn in code so it stays crisp at HUD scale).
func _key_letter(file_name: String) -> Texture2D:
	var key := "key:" + file_name
	if _art_cache.has(key):
		return _art_cache[key]
	var tex: Texture2D = load(ART_DIR + file_name)
	if tex == null:
		return null
	var img := tex.get_image()
	if img == null:
		return tex
	var used := img.get_used_rect()
	var art := img.get_region(used)
	var inset := maxi(2, int(minf(art.get_width(), art.get_height()) * 0.06))
	var inner := art.get_region(Rect2i(inset, inset,
			art.get_width() - inset * 2, art.get_height() - inset * 2))
	var letter := inner.get_used_rect()
	var atlas := AtlasTexture.new()
	atlas.atlas = tex
	atlas.region = Rect2(used.position + Vector2i(inset, inset) + letter.position,
			letter.size)
	_art_cache[key] = atlas
	return atlas


## turn_pip.png holds all four sparkles in one strip; slice them apart so each
## lane can be tinted with its own row colour.
func _make_pips() -> void:
	if not _pip_tex.is_empty():
		return
	var tex: Texture2D = load(ART_DIR + "turn_pip.png")
	if tex == null:
		return
	var img := tex.get_image()
	if img == null:
		return
	var used := img.get_used_rect()
	var art := img.get_region(used)
	for i in BEAT_DOTS:
		var x0 := int(float(art.get_width()) * i / BEAT_DOTS)
		var x1 := int(float(art.get_width()) * (i + 1) / BEAT_DOTS)
		var part := art.get_region(Rect2i(x0, 0, x1 - x0, art.get_height()))
		var u := part.get_used_rect()
		var atlas := AtlasTexture.new()
		atlas.atlas = tex
		atlas.region = Rect2(used.position + Vector2i(x0, 0) + u.position, u.size)
		_pip_tex.append(atlas)


func _make_beat_markers() -> void:
	_make_pips()
	var dot_w := 30.0
	var dot_h := 46.0
	var dot_gap := 22.0
	var total := float(BEAT_DOTS) * dot_w \
			+ float(BEAT_DOTS - 1) * dot_gap
	for i in _pip_tex.size():
		var d := TextureRect.new()
		d.texture = _pip_tex[i]
		d.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		d.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		d.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		d.position = Vector2(
				576.0 - total * 0.5 + float(i) * (dot_w + dot_gap), 14.0)
		d.size = Vector2(dot_w, dot_h)
		d.pivot_offset = d.size * 0.5
		d.modulate = Color(ROW_COLORS[i], 0.85)
		d.z_index = 5
		_board.add_child(d)
		_beat_dots.append(d)


func _note_tex(kind: int) -> Texture2D:
	match kind:
		ATTACK:
			return _art("note_fight.png")
		FEINT:
			return _art("note_feint.png")
		HEAVY:
			# No fourth export: the heavy rail reuses the pale note art and is
			# recoloured gold by the caller, so it never reads as the red strike.
			return _art("note_rest.png")
		_:
			return _art("note_rest.png")


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", PIXEL_FONT)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# ---------------------------------------------------------------- UI build

func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.visible = false
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.01, 0.04, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)

	# The board lives on its own full-rect layer so it can slide horizontally to
	# stay centered in any viewport width (wide windows and mobile). At the
	# 1152px desktop design width the computed offset is exactly zero. It is
	# added after the dim so the whole highway stays above the backdrop.
	_board = Control.new()
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_board)
	_layout_board()
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_layout_board):
		vp.size_changed.connect(_layout_board)
	# Lane centres are design-space values; the board layer carries the offset.
	_lane_centers = []
	for i in LANES:
		_lane_centers.append(TRACK_X + LANE_W * (i + 0.5))

	_init_sfx()
	_build_highway()
	_build_hud()
	_build_player_bar()


## Slides the highway layer so the board's outer frame is centered in the
## visible viewport. Called at build time and again whenever the window resizes.
func _layout_board() -> void:
	if _board == null or not is_inside_tree():
		return
	var vp := get_viewport()
	if vp == null:
		return
	var width := vp.get_visible_rect().size.x
	# The frame spans TRACK_X - 10 .. TRACK_X + TRACK_W + 10.
	_track_offset_x = width * 0.5 - (TRACK_W + 20.0) * 0.5 - (TRACK_X - 10.0)
	_board.position = Vector2(_track_offset_x, 0.0)
	_reposition_duelists()


## Keeps the duelists framed against the centered board when the window changes
## size. The player keeps its left margin; the enemy mirrors it on the right.
func _reposition_duelists() -> void:
	if _player_portrait != null and is_instance_valid(_player_portrait):
		_player_portrait.position.x = PORTRAIT_X_PLAYER
		_player_portrait.set_meta("home_x", PORTRAIT_X_PLAYER)
	if _enemy_portrait != null and is_instance_valid(_enemy_portrait):
		_apply_portrait_fit(_enemy_portrait)
		var x := _enemy_home_x()
		_enemy_portrait.position.x = x
		_enemy_portrait.set_meta("home_x", x)


func _build_highway() -> void:
	var frame := Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.03, 0.06, 0.55)
	style.border_color = TEAL
	style.set_border_width_all(2)
	style.set_corner_radius_all(0)
	frame.add_theme_stylebox_override("panel", style)
	frame.position = Vector2(TRACK_X - 10, TRACK_TOP - 10)
	frame.size = Vector2(TRACK_W + 20, JUDGE_Y + 94 - (TRACK_TOP - 10))
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.add_child(frame)

	var lane_h := JUDGE_Y - TRACK_TOP
	for i in LANES:
		var lane_x := TRACK_X + i * LANE_W
		var glow := ColorRect.new()
		glow.color = Color(ROW_COLORS[i], 0.0)
		glow.position = Vector2(lane_x, TRACK_TOP)
		glow.size = Vector2(LANE_W, lane_h)
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_board.add_child(glow)
		_lane_glow.append(glow)

		if i > 0:
			var div := ColorRect.new()
			div.color = Color(TEAL, 0.55)
			div.position = Vector2(lane_x, TRACK_TOP)
			div.size = Vector2(1, lane_h)
			div.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_board.add_child(div)

	# winged skull crest straddling the highway's top edge, sitting just above
	# the border and small enough to clear the beat markers and the health bars
	var crest := _art("duel_crest.png")
	if crest != null:
		var cw := 170.0
		var ch := cw * crest.get_height() / crest.get_width()
		var c := TextureRect.new()
		c.texture = crest
		c.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		c.stretch_mode = TextureRect.STRETCH_SCALE
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.position = Vector2(576.0 - cw * 0.5, TRACK_TOP - ch * 0.5 - 22.0)
		c.size = Vector2(cw, ch)
		_board.add_child(c)

	_hit_glow = ColorRect.new()
	_hit_glow.color = Color(TEAL, 0.13)
	_hit_glow.position = Vector2(TRACK_X, JUDGE_Y - 10)
	_hit_glow.size = Vector2(TRACK_W, 20)
	_hit_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.add_child(_hit_glow)

	_hit_line = ColorRect.new()
	_hit_line.color = TEAL
	_hit_line.position = Vector2(TRACK_X, JUDGE_Y - 1)
	_hit_line.size = Vector2(TRACK_W, 2)
	_hit_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.add_child(_hit_line)

	_countdown_label = _label("", 22, Color.WHITE)
	_countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_label.position = Vector2(TRACK_X, (TRACK_TOP + JUDGE_Y) * 0.5 - 17.0)
	_countdown_label.size = Vector2(TRACK_W, 34.0)
	_countdown_label.z_index = 20
	_countdown_label.visible = false
	_board.add_child(_countdown_label)

	# Four beat markers above the rail, retained as a live rhythm cue.
	_make_beat_markers()

	# judgement keys, one under each lane. All four letters use the pixel font
	# so F/G/J/K read identically; the exported keycap art only matches F/G.
	var letters := ["F", "G", "J", "K"]
	for i in LANES:
		var cap := Control.new()
		cap.position = Vector2(_lane_centers[i] - 31.0, JUDGE_Y + 8.0)
		cap.size = Vector2(62.0, 50.0)
		cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cap.z_index = 5
		var plate := Panel.new()
		plate.size = cap.size
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ps := StyleBoxFlat.new()
		ps.bg_color = Color("#131a2c")
		ps.border_color = RED
		ps.set_border_width_all(2)
		ps.anti_aliasing = false
		plate.add_theme_stylebox_override("panel", ps)
		cap.add_child(plate)
		var key_text := _label(letters[i], 26, Color("#f2eef7"))
		key_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		# The pixel font carries a right side bearing, so nudge the glyph to sit
		# optically centred in its cap rather than a couple of pixels left.
		key_text.position = Vector2(2.0, 8.0)
		key_text.size = Vector2(62.0, 34.0)
		cap.add_child(key_text)
		_board.add_child(cap)


func _build_hud() -> void:
	_feedback = _label("", 32, TEAL)
	_feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback.anchor_left = 0.5
	_feedback.anchor_right = 0.5
	_feedback.offset_left = -260.0
	_feedback.offset_right = 260.0
	_feedback.offset_top = 452
	_feedback.offset_bottom = 504
	_feedback.z_index = 6
	_root.add_child(_feedback)

	var you := _label("YOU", 18, Color("#f2eef7"))
	you.offset_left = BAR_X
	you.offset_right = BAR_X + BAR_W
	you.offset_top = 42
	you.offset_bottom = 66
	_root.add_child(you)

	_enemy_name = _label("ENEMY", 18, RED)
	_enemy_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_enemy_name.anchor_left = 1.0
	_enemy_name.anchor_right = 1.0
	_enemy_name.offset_left = -BAR_X - BAR_W
	_enemy_name.offset_right = -BAR_X
	_enemy_name.offset_top = 42
	_enemy_name.offset_bottom = 66
	_root.add_child(_enemy_name)

	_combo_label = _label("", 24, TEAL)
	_combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Centred under the rail: the old right-hand box clipped the score at the
	# screen edge and left a stray letter beside the enemy.
	_combo_label.offset_left = TRACK_X
	_combo_label.offset_right = TRACK_X + TRACK_W
	_combo_label.offset_top = 568
	_combo_label.offset_bottom = 608
	_combo_label.visible = false
	_combo_label.z_index = 6
	_board.add_child(_combo_label)

func _clear_duelists() -> void:
	for p in [_player_portrait, _enemy_portrait]:
		if p != null and is_instance_valid(p):
			p.queue_free()
	_player_portrait = null
	_enemy_portrait = null


# One shared duelist box, derived from the player's visible body so the enemy
# can never read bigger than the player. Set once by _build_duelists.
var _duel_box_w := 0.0

func _build_duelists() -> void:
	# Derive the shared duelist box fresh from the current player's visible body.
	_duel_box_w = 0.0
	# Both duelists face the camera: the rail is the fight, not a side view.
	_player_portrait = _portrait_from(_player, false, PORTRAIT_X_PLAYER)
	_enemy_portrait = _portrait_from(_enemy, true, _enemy_home_x())


## The space to the right of the board, inset from its frame and from the screen
## edge. Every enemy is centered inside it, so the portrait stays clear of the
## lanes no matter how wide its sprite is.
func _enemy_slot() -> Vector2:
	var width := 1152.0
	var vp := get_viewport()
	if vp != null:
		width = vp.get_visible_rect().size.x
	var left := TRACK_X + TRACK_W + 10.0 + _track_offset_x + PORTRAIT_GAP
	var right := width - PORTRAIT_GAP
	return Vector2(left, maxf(left, right))


## The enemy mirrors the player across the centered board: it is placed in the
## middle of the free strip on the right. At the 1152 design width this is 985,
## and it follows the board on any wider viewport.
func _enemy_home_x() -> float:
	var slot := _enemy_slot()
	return (slot.x + slot.y) * 0.5


## `leans_left` only steers the battered lean toward the centre of the screen.
func _portrait_from(actor: Node, leans_left: bool, x: float) -> Node2D:
	if actor == null or not is_instance_valid(actor):
		return null
	var s: Node2D = null
	var ps = actor.get("icon")
	if ps is Sprite2D and ps.texture != null:
		var c := Sprite2D.new()
		c.texture = ps.texture
		c.hframes = ps.hframes
		c.vframes = ps.vframes
		# Column 0 of the player sheet faces the camera.
		c.frame = 0
		c.flip_h = false
		c.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var fw := float(ps.texture.get_width()) / maxf(1.0, float(ps.hframes))
		var fh := float(ps.texture.get_height()) / maxf(1.0, float(ps.vframes))
		var sheet: Image = ps.texture.get_image()
		var cell: Image = null
		if sheet != null:
			cell = sheet.get_region(Rect2i(0, 0, int(fw), int(fh)))
		_fit_portrait(c, cell, fw, fh)
		s = c
	else:
		var es = actor.get("sprite")
		if es is AnimatedSprite2D and es.sprite_frames != null and es.sprite_frames.get_animation_names().size() > 0:
			var anim: String = es.animation
			if not es.sprite_frames.has_animation(anim):
				anim = es.sprite_frames.get_animation_names()[0]
			var c2 := AnimatedSprite2D.new()
			c2.sprite_frames = es.sprite_frames
			c2.animation = anim
			c2.frame = es.frame
			c2.flip_h = false
			c2.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			var tex: Texture2D = es.sprite_frames.get_frame_texture(anim, es.frame)
			if tex != null:
				_fit_portrait(c2, _frame_image(tex),
					float(tex.get_width()), float(tex.get_height()), true)
			s = c2
	if s == null:
		return null
	s.position = Vector2(x, PORTRAIT_Y)
	# Remember the resting spot and shape so animations can always return to it.
	s.set_meta("home_x", x)
	s.set_meta("home_scale", s.scale)
	s.set_meta("lean_left", leans_left)
	s.set_meta("tint", Color.WHITE)
	s.set_meta("slump", 0.0)
	_root.add_child(s)
	return s


## Scales a portrait so its VISIBLE body fits the shared duelist box and is
## centred on PORTRAIT_Y. The player sets the box from its own visible body;
## the enemy is scaled to fit inside it (visible width AND height both <= the
## player's), so a wide monster can never read bigger than the player.
func _fit_portrait(node: CanvasItem, img: Image, fw: float, fh: float, is_enemy: bool = false) -> void:
	var centre := Vector2.ZERO
	var body_h := fh
	var body_w := fw
	if img != null:
		var used := img.get_used_rect()
		if used.size.x > 0 and used.size.y > 0:
			centre = Vector2(used.get_center()) - Vector2(fw, fh) * 0.5
			body_h = float(used.size.y)
			body_w = float(used.size.x)
	# The player sets the shared box; the enemy is fitted into it below.
	if not is_enemy:
		_duel_box_w = PORTRAIT_H * body_w / body_h
	node.set_meta("fit_centre", centre)
	node.set_meta("fit_body_w", body_w)
	node.set_meta("fit_body_h", body_h)
	node.set_meta("fit_is_enemy", is_enemy)
	_apply_portrait_fit(node)


## Scales a portrait to the shared duelist box. An enemy is additionally capped
## to the free strip right of the board, so a wide sprite (a bat's wings, say)
## is pulled in instead of overlapping the lanes.
func _apply_portrait_fit(node: CanvasItem) -> void:
	if node == null or not is_instance_valid(node):
		return
	var body_w := float(node.get_meta("fit_body_w", 1.0))
	var body_h := float(node.get_meta("fit_body_h", 1.0))
	var centre: Vector2 = node.get_meta("fit_centre", Vector2.ZERO)
	var is_enemy := bool(node.get_meta("fit_is_enemy", false))
	var portrait_scale := clampf(PORTRAIT_H / body_h, 0.5, 12.0)
	if is_enemy and _duel_box_w > 0:
		# Enemies keep the player's height so the two duelists read at one size;
		# only a sprite too wide for its strip is pulled in further.
		var slot := _enemy_slot()
		var slot_w := maxf(48.0, slot.y - slot.x)
		portrait_scale = clampf(minf(PORTRAIT_H / body_h,
				minf(_duel_box_w * 2.0, slot_w) / body_w), 0.5, 12.0)
	node.scale = Vector2.ONE * portrait_scale
	node.set("offset", -centre)


## The pixels of one animation frame, cropped out of its atlas.
func _frame_image(tex: Texture2D) -> Image:
	if tex == null:
		return null
	if tex is AtlasTexture:
		var at := tex as AtlasTexture
		var atlas := at.atlas.get_image()
		if atlas == null:
			return null
		return atlas.get_region(at.region)
	return tex.get_image()


## A short punch toward the note board and back. The run is always measured from
## the portrait's resting spot, so a lunge that starts before the previous one
## has settled can never ratchet the duelist across the screen.
func _lunge(which: Node2D, dirn: float) -> void:
	if which == null or not is_instance_valid(which):
		return
	if which.has_meta("lunge_tween"):
		var prev = which.get_meta("lunge_tween")
		if prev is Tween and (prev as Tween).is_valid():
			(prev as Tween).kill()
	var home := float(which.get_meta("home_x", which.position.x))
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(which, "position:x", home + dirn * 18.0, 0.07)
	tw.tween_property(which, "position:x", home, 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	which.set_meta("lunge_tween", tw)


## Forward lean, in radians, that a battered duelist holds.
func _slump(which: Node2D) -> float:
	var dirn := -1.0 if bool(which.get_meta("lean_left", false)) else 1.0
	return dirn * float(which.get_meta("slump", 0.0))


## Below a third health a duelist looks bruised, and the slump deepens as they
## near the floor. Called whenever a health bar is refreshed.
func _apply_battered(which: Node2D, frac: float) -> void:
	if which == null or not is_instance_valid(which):
		return
	var tint := Color.WHITE
	var slump := 0.0
	if frac <= 0.34:
		tint = Color(1.0, 0.78, 0.74)
		slump = 0.05
	if frac <= 0.15:
		tint = Color(1.0, 0.60, 0.56)
		slump = 0.09
	which.set_meta("tint", tint)
	which.set_meta("slump", slump)
	which.modulate = tint
	which.rotation = _slump(which)
func _duel_bar(right_aligned: bool, with_frame: bool) -> TextureRect:
	var bar := Control.new()
	bar.name = "EnemyHealthBar" if right_aligned else "PlayerHealthBar"
	# Each bar sits in its own top corner.
	if right_aligned:
		bar.anchor_left = 1.0
		bar.anchor_right = 1.0
		bar.offset_left = -BAR_X - BAR_W
		bar.offset_right = -BAR_X
	else:
		bar.offset_left = BAR_X
		bar.offset_right = BAR_X + BAR_W
	bar.offset_top = BAR_Y
	bar.offset_bottom = BAR_Y + BAR_H
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bar)

	var track := Panel.new()
	track.size = Vector2(BAR_W, BAR_H)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ts := StyleBoxFlat.new()
	ts.bg_color = Color("#1a1018")
	ts.border_color = Color.BLACK
	ts.set_border_width_all(1)
	ts.set_corner_radius_all(int(BAR_H * 0.5))
	ts.anti_aliasing = false
	track.add_theme_stylebox_override("panel", ts)
	bar.add_child(track)

	var fill := TextureRect.new()
	fill.texture = _art("health_fill.png", HP_DIR)
	fill.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fill.stretch_mode = TextureRect.STRETCH_SCALE
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.position = Vector2.ZERO
	fill.size = Vector2(BAR_W, BAR_H)
	bar.add_child(fill)

	if with_frame:
		var frame := _art("health_frame.png", HP_DIR)
		if frame != null:
			var fw := BAR_FRAME_W
			var fh := fw * frame.get_height() / frame.get_width()
			var f := TextureRect.new()
			f.texture = frame
			f.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			f.stretch_mode = TextureRect.STRETCH_SCALE
			f.mouse_filter = Control.MOUSE_FILTER_IGNORE
			f.position = Vector2((BAR_W - fw) * 0.5, (BAR_H - fh) * 0.5 - 7.0)
			f.size = Vector2(fw, fh)
			f.modulate = Color.WHITE
			bar.add_child(f)
	return fill


func _start_music() -> bool:
	_stop_music()
	var species := _species_key()
	var path := ""
	if species == "BOSS" and _phase == 2:
		path = str(DuelData.SONG_BY_SPECIES.get("BOSS_PHASE_2", ""))
	else:
		path = str(DuelData.SONG_BY_SPECIES.get(species, ""))
	if path.is_empty():
		push_error("No duel soundtrack is mapped for species: " + species)
		return false
	if not ResourceLoader.exists(path):
		push_error("Battle soundtrack is missing: " + path)
		return false
	var stream := load(path) as AudioStream
	if stream == null:
		push_error("Battle soundtrack could not be loaded: " + path)
		return false
	_configure_duel_audio_buses()
	if stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	elif stream is AudioStreamMP3 or stream is AudioStreamOggVorbis:
		stream.loop = false
	_music = AudioStreamPlayer.new()
	_music.stream = stream
	_music.bus = "Music"
	_music.volume_db = MUSIC_VOLUME_DB
	_music.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_music)
	_song_length = stream.get_length()
	_music.finished.connect(_on_song_finished)
	var audio := get_node_or_null("/root/Audio")
	if audio != null and audio.has_method("duck_music"):
		audio.call("duck_music", true)
	return true


func _ensure_audio_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return
	var index := AudioServer.bus_count
	AudioServer.add_bus(index)
	AudioServer.set_bus_name(index, bus_name)
	AudioServer.set_bus_send(index, "Master")


func _configure_duel_audio_buses() -> void:
	_ensure_audio_bus("Music")
	_ensure_audio_bus("SFX")
	var music_bus := AudioServer.get_bus_index("Music")
	var sfx_bus := AudioServer.get_bus_index("SFX")
	if not _duel_bus_mix_saved:
		_previous_music_bus_volume_db = AudioServer.get_bus_volume_db(music_bus)
		_previous_sfx_bus_volume_db = AudioServer.get_bus_volume_db(sfx_bus)
		_duel_bus_mix_saved = true
	# Apply the duel balance as a TRIM on top of the player's own volume. Setting
	# the buses to absolute levels here used to ignore the pause-menu sliders, so
	# a low music or sound setting still blasted at full level during a duel.
	AudioServer.set_bus_volume_db(music_bus,
			_previous_music_bus_volume_db + MUSIC_VOLUME_DB)
	AudioServer.set_bus_volume_db(sfx_bus,
			_previous_sfx_bus_volume_db + SFX_BUS_VOLUME_DB)


func _restore_duel_audio_buses() -> void:
	if not _duel_bus_mix_saved:
		return
	var music_bus := AudioServer.get_bus_index("Music")
	var sfx_bus := AudioServer.get_bus_index("SFX")
	if music_bus >= 0:
		AudioServer.set_bus_volume_db(music_bus, _previous_music_bus_volume_db)
	if sfx_bus >= 0:
		AudioServer.set_bus_volume_db(sfx_bus, _previous_sfx_bus_volume_db)
	_duel_bus_mix_saved = false


func _stop_music() -> void:
	if _music != null and is_instance_valid(_music):
		_music.stop()
		_music.queue_free()
		_music = null
	var audio := get_node_or_null("/root/Audio")
	if audio != null and audio.has_method("duck_music"):
		audio.call("duck_music", false)


## Rhythm-game note speed: the setting is a level, and the level fixes how long
## a note stays on screen before the judge line (approach time) over the fixed
## field height. Level 5 keeps the shipped feel; higher falls faster. Chart
## timing is untouched, so only the visuals change.
func _note_speed_px() -> float:
	var level := maxf(float(Settings.note_speed), 1.0)
	var approach := clampf(4.5 / level, 0.28, 2.6)
	return (JUDGE_Y - TRACK_TOP) / approach


func _start_chart() -> void:
	_song_started = false
	_speed = _note_speed_px()
	if not _start_music():
		call_deferred("_end", &"aborted")
		return
	_pattern.clear()
	var species := _species_key()
	var beatmap_path := ""
	if species == "BOSS" and _phase == 2:
		beatmap_path = str(DuelData.BEATMAP_BY_SPECIES.get("BOSS_PHASE_2", ""))
	else:
		beatmap_path = str(DuelData.BEATMAP_BY_SPECIES.get(species, ""))
	var rows := _load_beatmap(beatmap_path, species)
	_beat_sec = _estimate_beat_seconds(rows)
	rows = _difficulty_rows(rows)
	_build_chart_pattern(rows)
	_build_black_pattern(rows)
	_judged.clear()
	for _note in _pattern:
		_judged.append(false)
	_black_judged.clear()
	for _note in _black_pattern:
		_black_judged.append(false)
	_build_notes()
	_build_black_notes()
	_lead_started_usec = Time.get_ticks_usec()
	_chart_time = -PRE_ROLL
	_song_started = false
	if _countdown_label != null:
		_countdown_label.text = ""
		_countdown_label.visible = false
	var first_note_time := float(_pattern[0]["time"]) if not _pattern.is_empty() else -1.0
	print(("duel head start species=%s delay=%.1fs first_note=%.3fs "
			+ "Music=%.1fdB SFX=%.1fdB")
			% [species, PRE_ROLL, first_note_time,
			MUSIC_VOLUME_DB, SFX_BUS_VOLUME_DB])
	print(("duel chart species=%s difficulty=%s song=%s beatmap=%s rows=%d normal=%d "
			+ "holds=%d black=%d song_length=%.3fs")
			% [species, "expert" if int(Settings.difficulty) >= 1 else "normal",
			str(DuelData.SONG_BY_SPECIES[species]), beatmap_path,
			rows.size(), _pattern.size() - _hold_count(), _hold_count(),
			_black_pattern.size(), _song_length])
	for note in _pattern:
		if note.has("hold_seconds"):
			print("hold lane=%d start=%.3f end=%.3f"
					% [int(note["lane"]), float(note["time"]),
					float(note["time"]) + float(note["hold_seconds"])])
	var black_times: Array[String] = []
	for note in _black_pattern:
		black_times.append("%.3f" % float(note["time"]))
	print("black note times: ", ", ".join(black_times))
	_validate_hold_clearance()


## Prepares and starts the Phase 2 rhythm board: rebuilds the duelists, loads
## the Phase 2 music and beatmap, and starts the countdown. Called from a
## SceneTransition run_action so the board fades in after the transformation.
func _setup_phase_2_chart() -> void:
	_phase = 2
	_phase_2_started = true
	_active = true
	_ending = false
	last_result = &""
	_prepare_battle()
	_start_chart()


func _is_boss_phase_1() -> bool:
	if not _phase_2_started and _enemy != null and is_instance_valid(_enemy):
		if bool(_enemy.get("boss")) and int(_enemy.get("phase")) == 1:
			return true
	return false


func _species_key() -> String:
	if _enemy != null and is_instance_valid(_enemy) and bool(_enemy.get("boss")):
		return "BOSS"
	var species := str(_enemy.get("species")).to_upper() if _enemy != null else ""
	return "BOSS" if species == "LICH_KING" else species


func _load_beatmap(path: String, species: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if path.is_empty():
		push_error("No beatmap is mapped for species: " + species)
		return result
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Duel beatmap could not be opened: " + path)
		return result
	var header := file.get_csv_line()
	var seconds_column := header.find("seconds")
	if seconds_column < 0:
		push_error("Duel beatmap has no seconds column: " + path)
		return result
	var row_number := 1
	while not file.eof_reached():
		var row := file.get_csv_line()
		row_number += 1
		if row.size() == 1 and row[0].is_empty():
			continue
		if seconds_column >= row.size() or not row[seconds_column].is_valid_float():
			push_warning("Ignoring malformed %s beatmap row %d."
					% [species, row_number])
			continue
		var seconds := row[seconds_column].to_float()
		if is_nan(seconds) or is_inf(seconds) or seconds < 0.0 \
				or seconds >= _song_length:
			push_warning("Ignoring out-of-range %s beatmap time on row %d."
					% [species, row_number])
			continue
		result.append({"time": seconds})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["time"]) < float(b["time"]))
	print("%s beatmap: %d valid note rows" % [species, result.size()])
	return result


## Expert charts double the density of each song's own grid. Charts written as a
## flat pulse (one note per beat) get a note on every half beat; charts that
## already carry subdivisions (the boss) get their structural holes filled
## instead, so expert never outruns the music's own finest grid.
func _difficulty_rows(rows: Array[Dictionary]) -> Array[Dictionary]:
	if int(Settings.difficulty) < 1 or rows.size() < 3:
		return rows
	var min_gap := INF
	for i in range(1, rows.size()):
		min_gap = minf(min_gap, float(rows[i]["time"]) - float(rows[i - 1]["time"]))
	var flat := min_gap > _beat_sec * 0.75
	var half := _beat_sec * 0.5
	if flat and half < 0.19:
		return rows
	var threshold := half if flat else _beat_sec * 1.5
	var filled: Array[Dictionary] = []
	for i in rows.size():
		var time := float(rows[i]["time"])
		filled.append({"time": time})
		if i + 1 >= rows.size():
			break
		var next := float(rows[i + 1]["time"])
		if next - time >= threshold:
			filled.append({"time": (time + next) * 0.5})
	return filled


func _estimate_beat_seconds(rows: Array[Dictionary]) -> float:
	var gaps: Array[float] = []
	for i in range(1, rows.size()):
		var gap := float(rows[i]["time"]) - float(rows[i - 1]["time"])
		if gap > 0.0:
			gaps.append(gap)
	if gaps.is_empty():
		return 0.6
	gaps.sort()
	return gaps[gaps.size() / 2]


func _build_chart_pattern(rows: Array[Dictionary]) -> void:
	if rows.is_empty():
		push_warning("Duel beatmap has no valid note rows for " + _species_key())
		return
	var stable_hash := 0
	for byte in _species_key().to_ascii_buffer():
		stable_hash = int((stable_hash * 31 + byte) % 2147483647)
	_chart_rng.seed = CHART_SEED + stable_hash
	var lane_counts: Array[int] = [0, 0, 0, 0]
	var previous_lanes: Array[int] = []
	var active_hold_ends: Array[float] = [-1.0, -1.0, -1.0, -1.0]
	for i in rows.size():
		var row: Dictionary = rows[i]
		var time := float(row["time"])
		var active_hold_count := 0
		for hold_end in active_hold_ends:
			if time <= hold_end:
				active_hold_count += 1
		var allowed: Array[int] = []
		for lane in LANES:
			if time <= active_hold_ends[lane]:
				continue
			if previous_lanes.size() >= 2 \
					and previous_lanes[-1] == lane \
					and previous_lanes[-2] == lane:
				continue
			allowed.append(lane)
		if allowed.is_empty():
			for lane in LANES:
				if time > active_hold_ends[lane]:
					allowed.append(lane)
		var minimum_count := 2147483647
		for lane in allowed:
			minimum_count = mini(minimum_count, lane_counts[lane])
		var balanced: Array[int] = []
		for lane in allowed:
			if lane_counts[lane] == minimum_count:
				balanced.append(lane)
		var lane := balanced[_chart_rng.randi_range(0, balanced.size() - 1)]
		lane_counts[lane] += 1
		previous_lanes.append(lane)
		if previous_lanes.size() > 2:
			previous_lanes.pop_front()
		var note := {"time": time, "lane": lane}
		var eligible := i >= 4 and i + HOLD_MIN_BEATS < rows.size() \
				and time > active_hold_ends[lane] \
				and active_hold_count < LANES - 1
		if eligible and _chart_rng.randf() < HOLD_CHANCE:
			var beats := _chart_rng.randi_range(HOLD_MIN_BEATS, HOLD_MAX_BEATS)
			var end_index := i + beats
			if end_index < rows.size():
				var end_time := float(rows[end_index]["time"])
				var hold_seconds := end_time - time
				if hold_seconds > 0.0 and end_time <= _song_length - 2.0:
					note["hold_seconds"] = hold_seconds
					active_hold_ends[lane] = end_time
		_pattern.append(note)


func _build_black_pattern(rows: Array[Dictionary]) -> void:
	_black_pattern.clear()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	# Expert leans on the heavy notes too: more of them, packed closer.
	var expert := int(Settings.difficulty) >= 1
	var chance := 0.60 if expert else BLACK_NOTE_CHANCE
	var min_gap := 1.6 if expert else BLACK_NOTE_MIN_GAP
	var last_black := -min_gap
	for i in range(rows.size() - 1):
		var start := float(rows[i]["time"])
		var end := float(rows[i + 1]["time"])
		var time := (start + end) * 0.5
		if time <= 0.0 or time >= _song_length - 2.0 \
				or time - last_black < min_gap \
				or rng.randf() >= chance:
			continue
		var candidates: Array[int] = [0, 1, 2, 3]
		for candidate_index in range(candidates.size() - 1, -1, -1):
			var lane: int = candidates[candidate_index]
			var blocked := false
			for normal in _pattern:
				if int(normal["lane"]) == lane \
						and absf(float(normal["time"]) - time) <= 0.3:
					blocked = true
					break
				if normal.has("hold_seconds") and int(normal["lane"]) == lane \
						and time >= float(normal["time"]) \
						and time <= float(normal["time"]) + float(normal["hold_seconds"]):
					blocked = true
					break
			if blocked:
				candidates.remove_at(candidate_index)
		if candidates.is_empty():
			continue
		var lane := candidates[rng.randi_range(0, candidates.size() - 1)]
		_black_pattern.append({"time": time, "lane": lane})
		last_black = time


func _hold_count() -> int:
	var count := 0
	for note in _pattern:
		if note.has("hold_seconds"):
			count += 1
	return count


func _validate_hold_clearance() -> void:
	for hold in _pattern:
		if not hold.has("hold_seconds"):
			continue
		var lane: int = int(hold["lane"])
		var start: float = float(hold["time"])
		var end: float = start + float(hold["hold_seconds"])
		for note in _pattern:
			if note == hold:
				continue
			if int(note["lane"]) == lane and float(note["time"]) >= start \
					and float(note["time"]) <= end:
				push_error("Normal note overlaps hold lane %d (%.3f-%.3f)."
						% [lane, start, end])
		for black in _black_pattern:
			if int(black["lane"]) == lane and float(black["time"]) >= start \
					and float(black["time"]) <= end:
				push_error("Black note overlaps hold lane %d (%.3f-%.3f)."
						% [lane, start, end])


func _init_sfx() -> void:
	if not _sfx.is_empty():
		return
	for i in SFX_POOL:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		p.volume_db = HIT_SFX_VOLUME_DB
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		_sfx.append(p)


func _play_sfx(path: String, volume_db: float = HIT_SFX_VOLUME_DB) -> void:
	if _sfx.is_empty():
		return
	var stream := _sfx_cache.get(path) as AudioStreamWAV
	if stream == null:
		if not FileAccess.file_exists(path):
			return
		stream = AudioStreamWAV.load_from_file(path)
		if stream == null:
			return
		_sfx_cache[path] = stream
	for p in _sfx:
		if not p.playing:
			p.stream = stream
			p.volume_db = volume_db
			p.play()
			return
	# All players busy: steal the first rather than drop the sound.
	_sfx[0].stream = stream
	_sfx[0].volume_db = volume_db
	_sfx[0].play()


func _build_player_bar() -> void:
	_pbar_fill = _duel_bar(false, true)


func _refresh_player_bar(_cur: int = 0, _mx: int = 0) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	_p_target = clampf(float(int(_player.get("health")))
			/ float(maxi(int(_player.get("max_health")), 1)), 0.0, 1.0)
	_apply_battered(_player_portrait, _p_target)


func _apply_fills(fill: TextureRect, frac: float) -> void:
	if fill == null:
		return
	var w := BAR_W * clampf(frac, 0.0, 1.0)
	fill.size.x = w
	fill.visible = w >= 2.0


# ---------------------------------------------------------------- CSV charts


func _build_notes() -> void:
	_clear_notes()
	for i in _pattern.size():
		var t: int = int(_pattern[i]["lane"])
		var n := Control.new()
		n.size = Vector2(NOTE_SIZE, NOTE_SIZE)
		n.pivot_offset = n.size * 0.5
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		n.visible = false

		if _pattern[i].has("hold_seconds"):
			var hc: Color = ROW_COLORS[t]
			var body := ColorRect.new()
			body.name = "HoldBody"
			body.color = Color(hc.r, hc.g, hc.b, 0.65)
			body.mouse_filter = Control.MOUSE_FILTER_IGNORE
			n.add_child(body)
			var cap := ColorRect.new()
			cap.name = "HoldCap"
			cap.color = Color(hc.r, hc.g, hc.b, 0.95)
			cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			n.add_child(cap)

		var art := TextureRect.new()
		art.name = "Glyph"
		art.texture = _note_tex(t)
		if t == HEAVY:
			art.modulate = Color(1.0, 0.82, 0.35)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.position = Vector2.ZERO
		art.size = n.size
		n.add_child(art)

		_board.add_child(n)
		_notes.append(n)


func _build_black_notes() -> void:
	# A hazard note reads as a skull once the art is dropped in; until then the
	# old bordered square keeps the lane legible.
	var skull: Texture2D = null
	if ResourceLoader.exists(ART_DIR + "hazard_note.png"):
		skull = _art("hazard_note.png")
	for info in _black_pattern:
		var note := Control.new()
		note.name = "BlackNote"
		note.size = Vector2(40.0, 40.0)
		note.mouse_filter = Control.MOUSE_FILTER_IGNORE
		note.visible = false
		if skull != null:
			var art := TextureRect.new()
			art.texture = skull
			art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			art.mouse_filter = Control.MOUSE_FILTER_IGNORE
			art.size = note.size
			note.add_child(art)
		else:
			var plate := Panel.new()
			plate.size = note.size
			plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var style := StyleBoxFlat.new()
			style.bg_color = Color.BLACK
			style.border_color = Color("#d9e3ed")
			style.set_border_width_all(3)
			style.set_corner_radius_all(2)
			plate.add_theme_stylebox_override("panel", style)
			note.add_child(plate)
		_board.add_child(note)
		_black_notes.append(note)


func _clear_notes() -> void:
	for n in _notes:
		if is_instance_valid(n):
			n.queue_free()
	_notes.clear()
	for n in _black_notes:
		if is_instance_valid(n):
			n.queue_free()
	_black_notes.clear()


func _note_time(i: int) -> float:
	return float(_pattern[i]["time"])


func _process(delta: float) -> void:
	if not _active or _ending or _transition_running():
		return
	if _song_started:
		_chart_time = _music.get_playback_position() \
				+ AudioServer.get_time_since_last_mix() \
				- AudioServer.get_output_latency()
	else:
		var lead_elapsed := float(Time.get_ticks_usec() - _lead_started_usec) / 1000000.0
		_chart_time = -PRE_ROLL + lead_elapsed
		if _chart_time >= 0.0:
			_chart_time = 0.0
			_song_started = true
			if _countdown_label != null:
				_countdown_label.visible = false
			_music.play()
			print("duel song started at chart time 0.000s")
		else:
			_update_countdown()
	if _song_started and _player != null and is_instance_valid(_player) \
			and int(_player.get("health")) <= 0:
		_stop_music()
		_end(&"defeat")
		return

	var positive_time := maxf(_chart_time, 0.0)
	var bp := fmod(positive_time, _beat_sec) / _beat_sec
	var ease_bp := pow(1.0 - bp, 2.0)
	_hit_line.modulate.a = 0.35 + 0.65 * ease_bp
	_hit_glow.modulate.a = 0.28 + 1.15 * ease_bp

	_bob += delta
	if _player_portrait != null and is_instance_valid(_player_portrait):
		_player_portrait.position.y = PORTRAIT_Y + sin(_bob * 2.4) * 3.0
	if _enemy_portrait != null and is_instance_valid(_enemy_portrait):
		# The enemy keeps moving on its own: a beat-synced forward jab, a slow
		# sway, and a recoil kick whenever the player lands a note. Every term
		# eases in and out so the motion never snaps.
		var beat_jab := sin(bp * PI) * 6.0
		_enemy_recoil *= exp(-delta * 5.0)
		var enemy_home := float(_enemy_portrait.get_meta("home_x", _enemy_home_x()))
		_enemy_portrait.position = Vector2(
				enemy_home + sin(_bob * 1.1) * 4.0
					- beat_jab + _enemy_recoil * 9.0,
				PORTRAIT_Y + sin(_bob * 1.4 + 1.3) * 2.5 - beat_jab * 0.15)
		_enemy_portrait.rotation = _slump(_enemy_portrait) \
				+ sin(_bob * 1.2) * 0.02 - beat_jab * 0.006
	# The player's health bar glides toward its new value instead of snapping.
	var k := 1.0 - exp(-delta * 9.0)
	_p_show = lerpf(_p_show, _p_target, k)
	_apply_fills(_pbar_fill, _p_show)

	var beat_marker := int(floor(positive_time / _beat_sec)) % BEAT_DOTS
	for i in _beat_dots.size():
		if i == beat_marker:
			var pulse := 0.65 + 0.35 * sin(positive_time * TAU / _beat_sec)
			_beat_dots[i].modulate = Color(ROW_COLORS[i], pulse)
		else:
			_beat_dots[i].modulate = Color(ROW_COLORS[i], 0.85)

	_tick_missed_notes()
	_tick_hold()
	_update_notes()
	_update_black_notes()


func _update_countdown() -> void:
	if _countdown_label == null:
		return
	var remaining := -_chart_time
	if remaining > START_DELAY or remaining <= 0.0:
		_countdown_label.visible = false
		return
	var count := int(ceil(remaining))
	if count >= 1 and count <= 3:
		_countdown_label.text = str(count)
		_countdown_label.visible = true
	else:
		_countdown_label.visible = false


func _update_notes() -> void:
	var visual_time := _chart_time - CHART_SYNC_OFFSET
	for i in _notes.size():
		var n: Control = _notes[i]
		if not is_instance_valid(n):
			continue
		var t: int = int(_pattern[i]["lane"])
		var broken := bool(_pattern[i].get("broken", false))
		if _judged[i] and not _is_held(i) \
				and (not broken or visual_time > _note_time(i)
				+ float(_pattern[i].get("hold_seconds", 0.0)) + 0.5):
			n.visible = false
			continue
		if _is_held(i):
			n.position = Vector2(_lane_centers[t] - NOTE_SIZE * 0.5, JUDGE_Y - NOTE_SIZE * 0.5)
			n.visible = true
		else:
			var y := JUDGE_Y - (_note_time(i) - visual_time) * _speed
			n.position = Vector2(_lane_centers[t] - NOTE_SIZE * 0.5, y - NOTE_SIZE * 0.5)
			n.visible = y > TRACK_TOP - 8.0 and y < JUDGE_Y + NOTE_SIZE \
					and (not _judged[i] or broken)
		_layout_hold(i, n)


func _layout_hold(i: int, n: Control) -> void:
	var body := n.get_node_or_null("HoldBody") as ColorRect
	if body == null:
		return
	var visual_time := _chart_time - CHART_SYNC_OFFSET
	var duration := float(_pattern[i]["hold_seconds"])
	var h := duration * _speed
	if _is_held(i):
		var tail_t: float = _note_time(i) + duration
		h = maxf(0.0, (tail_t - visual_time) * _speed)
	var x := NOTE_SIZE * 0.5 - 13.0
	var head_y: float = n.position.y + NOTE_SIZE * 0.5
	h = minf(h, maxf(0.0, head_y - TRACK_TOP))
	body.position = Vector2(x, NOTE_SIZE * 0.5 - h)
	body.size = Vector2(26.0, h)
	body.visible = n.visible
	if bool(_pattern[i].get("broken", false)):
		body.color = Color(0.32, 0.34, 0.38, 0.72)
	elif _is_held(i):
		var rail_color: Color = ROW_COLORS[int(_pattern[i]["lane"])]
		body.color = Color(minf(rail_color.r * 1.45, 1.0),
				minf(rail_color.g * 1.45, 1.0),
				minf(rail_color.b * 1.45, 1.0), 0.95)
	var cap := n.get_node_or_null("HoldCap") as ColorRect
	if cap != null:
		cap.position = Vector2(x, NOTE_SIZE * 0.5 - h)
		cap.size = Vector2(26.0, 3.0)
		cap.visible = n.visible
		if bool(_pattern[i].get("broken", false)):
			cap.color = Color("#d8a1a1")


func _update_black_notes() -> void:
	if not _song_started:
		for note in _black_notes:
			if is_instance_valid(note):
				note.visible = false
		return
	var visual_time := _chart_time - CHART_SYNC_OFFSET
	for i in _black_pattern.size():
		var note: Control = _black_notes[i]
		if _black_judged[i] or visual_time > float(_black_pattern[i]["time"]) + GOOD_WINDOW:
			note.visible = false
			continue
		var lane: int = int(_black_pattern[i]["lane"])
		var y := JUDGE_Y - (float(_black_pattern[i]["time"]) - visual_time) * _speed
		note.position = Vector2(_lane_centers[lane] - note.size.x * 0.5,
				y - note.size.y * 0.5)
		note.visible = y > TRACK_TOP - note.size.y and y < JUDGE_Y + note.size.y


func _input(event: InputEvent) -> void:
	if _transition_running():
		get_viewport().set_input_as_handled()
		return
	if not _active or not _song_started:
		return
	if event is InputEventScreenTouch:
		_touch_duel(event.index, event.position, event.pressed)
		return
	# F/G/J/K remain live throughout the song, including while another lane is
	# being held.
	if event is InputEventKey and not event.echo:
		var lane := -1
		match event.physical_keycode:
			KEY_F:
				lane = ATTACK
			KEY_G:
				lane = IDLE
			KEY_J:
				lane = FEINT
			KEY_K:
				lane = HEAVY
		if lane >= 0 and event.pressed:
			get_viewport().set_input_as_handled()
			_try_hit(lane, event.physical_keycode)
			return
		if not event.pressed:
			for held in LANES:
				if _hold_note[held] < 0 \
						or _hold_key[held] != event.physical_keycode:
					continue
				get_viewport().set_input_as_handled()
				var i := _hold_note[held]
				var tail := _note_time(i) \
						+ float(_pattern[i]["hold_seconds"])
				if _chart_time + INPUT_OFFSET >= tail - HOLD_END_WINDOW:
					_complete_hold(held)
				else:
					_break_hold(held)
				return
	if event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_try_hit(ATTACK, event.physical_keycode)


## Taps the highway itself: the four columns are the four keys, so a finger
## resting on a lane behaves exactly like the key being held down.
func _touch_duel(index: int, pos: Vector2, pressed: bool) -> void:
	if pressed:
		var lane := _lane_at(pos)
		if lane < 0:
			return
		get_viewport().set_input_as_handled()
		_lane_touch[lane] = index
		_try_hit(lane, 0)
		return
	for lane in LANES:
		if _lane_touch[lane] != index:
			continue
		_lane_touch[lane] = -1
		get_viewport().set_input_as_handled()
		var i := _hold_note[lane]
		if i < 0:
			return
		var tail := _note_time(i) + float(_pattern[i]["hold_seconds"])
		if _chart_time + INPUT_OFFSET >= tail - HOLD_END_WINDOW:
			_complete_hold(lane)
		else:
			_break_hold(lane)
		return


func _lane_at(pos: Vector2) -> int:
	if pos.y < TRACK_TOP - 60.0 or pos.y > JUDGE_Y + 130.0:
		return -1
	if pos.x < TRACK_X + _track_offset_x or pos.x >= TRACK_X + _track_offset_x + TRACK_W:
		return -1
	return clampi(int((pos.x - TRACK_X - _track_offset_x) / LANE_W), 0, LANES - 1)


## Either input source counts: a keyboard key still down, or a finger on the
## lane.
func _lane_held(lane: int) -> bool:
	if _lane_touch[lane] >= 0:
		return true
	return _hold_key[lane] != 0 \
			and Input.is_physical_key_pressed(_hold_key[lane])


func _try_hit(lane: int, key: int = 0) -> void:
	if not _song_started:
		return
	var hit_time := _chart_time + INPUT_OFFSET
	if not _pattern.is_empty() and hit_time < _note_time(0):
		return
	for i in _black_pattern.size():
		if _black_judged[i] or int(_black_pattern[i]["lane"]) != lane:
			continue
		if absf(hit_time - float(_black_pattern[i]["time"])) <= GOOD_WINDOW:
			_black_judged[i] = true
			_black_notes[i].visible = false
			_combo = 0
			_refresh_combo()
			_flash_black_lane(lane)
			_play_sfx(SFX_MISS, BLACK_NOTE_HIT_VOLUME_DB)
			_take_player_hit(BLACK_NOTE_DAMAGE)
			return

	var win := GOOD_WINDOW
	var game_state := _game_state()
	if bool(game_state.call("echo_on", "metronome")) and _score == 0:
		win *= 1.4 + 0.2 * float(game_state.call("echo_level", "metronome"))
	var best := -1
	var best_dt := 999.0
	for i in _pattern.size():
		if _judged[i] or int(_pattern[i]["lane"]) != lane:
			continue
		# A lane can only carry one running hold at a time; the head of a second
		# one would orphan the first, so it waits for its own lane to clear.
		if _hold_note[lane] >= 0 and _pattern[i].has("hold_seconds"):
			continue
		var dt := absf(hit_time - _note_time(i))
		if dt <= win and dt < best_dt:
			best = i
			best_dt = dt
	if best < 0:
		return

	_judged[best] = true
	if _pattern[best].has("hold_seconds"):
		_hold_note[lane] = best
		_hold_key[lane] = key
		_hold_start_time[lane] = _note_time(best)
		_hold_tick_index[lane] = 0
		_hold_last_tick_sfx_time[lane] = -1.0e20
		_hold_delta_time[lane] = best_dt
		_play_sfx(SFX_HIT[lane], HIT_SFX_VOLUME_DB)
	else:
		_register_note_hit(lane, best_dt)
		_burst(best, Color(0.5, 1.6, 0.7))
	_lunge(_player_portrait, 1.0)
	_enemy_recoil = 1.0


func _register_note_hit(lane: int, delta_time: float) -> void:
	_combo += 1
	_score += 100
	if delta_time <= PERFECT_WINDOW:
		_pop_feedback("PERFECT", CYAN)
		_perfect_kick()
		_play_sfx(SFX_PERFECT, HIT_SFX_VOLUME_DB)
		var game_state := _game_state()
		game_state.call("add_coins", game_state.call("perfect_bonus"))
	else:
		_pop_feedback("GOOD", Color("#9fffc9"))
	_play_sfx(SFX_HIT[lane], HIT_SFX_VOLUME_DB)
	_refresh_combo()


func _refresh_combo() -> void:
	if _combo_label == null:
		return
	_combo_label.visible = _combo >= 2 or _score > 0
	_combo_label.text = "COMBO x%d    SCORE %d" % [_combo, _score]


func _is_held(index: int) -> bool:
	for lane in LANES:
		if _hold_note[lane] == index:
			return true
	return false


func _clear_hold() -> void:
	for lane in LANES:
		_clear_hold_lane(lane)


func _clear_hold_lane(lane: int) -> void:
	_hold_note[lane] = -1
	_hold_key[lane] = 0
	_hold_delta_time[lane] = 0.0
	_lane_touch[lane] = -1


func _tick_hold() -> void:
	for lane in LANES:
		var i := _hold_note[lane]
		if i < 0:
			continue
		var tail := _note_time(i) + float(_pattern[i]["hold_seconds"])
		if _lane_held(lane):
			var ticks := int(floor(maxf(_chart_time - _hold_start_time[lane], 0.0)
					/ HOLD_TICK_INTERVAL))
			if ticks > _hold_tick_index[lane]:
				_score += (ticks - _hold_tick_index[lane]) * HOLD_TICK_SCORE
				_hold_tick_index[lane] = ticks
				if _chart_time - _hold_last_tick_sfx_time[lane] \
						>= HOLD_TICK_SFX_MIN_INTERVAL:
					_play_sfx(SFX_PERFECT, HOLD_TICK_VOLUME_DB)
					_hold_last_tick_sfx_time[lane] = _chart_time
				_refresh_combo()
			if _chart_time + INPUT_OFFSET >= tail:
				_complete_hold(lane)
		elif _chart_time + INPUT_OFFSET > tail + HOLD_END_WINDOW:
			_break_hold(lane)


func _complete_hold(lane: int) -> void:
	var i := _hold_note[lane]
	if i < 0:
		return
	var timing := _hold_delta_time[lane]
	_register_note_hit(lane, timing)
	_pop_feedback("HOLD", CYAN)
	_burst(i, Color(0.5, 1.6, 0.7))
	_clear_hold_lane(lane)


func _break_hold(lane: int) -> void:
	var i := _hold_note[lane]
	if i < 0:
		return
	_pattern[i]["broken"] = true
	var body := _notes[i].get_node_or_null("HoldBody") as ColorRect
	var cap := _notes[i].get_node_or_null("HoldCap") as ColorRect
	if body != null:
		body.color = Color(0.32, 0.34, 0.38, 0.72)
	if cap != null:
		cap.color = Color("#d8a1a1")
	_combo = 0
	_take_player_hit()
	_play_sfx(SFX_MISS, HOLD_BREAK_SFX_VOLUME_DB)
	_pop_feedback("MISS", Color("#ff7b7b"))
	_refresh_combo()
	_clear_hold_lane(lane)


func _tick_missed_notes() -> void:
	var hit_time := _chart_time + INPUT_OFFSET
	var missed := false
	for i in _pattern.size():
		if _judged[i] or _is_held(i) \
				or hit_time <= _note_time(i) + GOOD_WINDOW:
			continue
		_judged[i] = true
		_combo = 0
		if _pattern[i].has("hold_seconds"):
			_pattern[i]["broken"] = true
			var body := _notes[i].get_node_or_null("HoldBody") as ColorRect
			var cap := _notes[i].get_node_or_null("HoldCap") as ColorRect
			if body != null:
				body.color = Color(0.32, 0.34, 0.38, 0.72)
			if cap != null:
				cap.color = Color("#d8a1a1")
		else:
			_burst(i, Color(1.0, 0.35, 0.35))
		_play_sfx(SFX_MISS, MISS_SFX_VOLUME_DB)
		missed = true
	# One penalty per frame however many notes expire together, so a frame hitch
	# (or a dense expert run) cannot wipe five half-hearts at once.
	if missed:
		_take_player_hit()
		_refresh_combo()


func _pop_feedback(text: String, color: Color) -> void:
	_feedback.text = text
	_feedback.add_theme_color_override("font_color", color)
	_feedback.pivot_offset = Vector2(576, 26)
	_feedback.scale = Vector2(1.25, 1.25)
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_feedback, "scale", Vector2.ONE, 0.18)


## A perfect hit shoves the whole overlay a hair and springs it back, which is
## the cheapest way to make the beat feel like it landed.
func _perfect_kick() -> void:
	if _root == null or _root is not Control:
		return
	var view := _root as Control
	view.pivot_offset = view.size * 0.5
	view.scale = Vector2(1.014, 1.014)
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(view, "scale", Vector2.ONE, 0.11)


func _flash_lane(t: int) -> void:
	var g: ColorRect = _lane_glow[t]
	g.color.a = 0.22
	var tw := create_tween()
	tw.tween_property(g, "color:a", 0.0, 0.22)


func _flash_black_lane(lane: int) -> void:
	var glow: ColorRect = _lane_glow[lane]
	glow.color = Color("#ff3434", 0.65)
	var tween := create_tween()
	tween.tween_property(glow, "color:a", 0.0, 0.32)


func _burst(i: int, color: Color) -> void:
	if i < 0 or i >= _notes.size() or not is_instance_valid(_notes[i]):
		return
	var n: Control = _notes[i]
	var t: int = int(_pattern[i]["lane"])
	_flash_lane(t)
	n.modulate = color
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(n, "scale", Vector2(1.75, 1.75), 0.12)
	tw.parallel().tween_property(n, "position:y", n.position.y - 14.0, 0.16)
	tw.parallel().tween_property(n, "modulate:a", 0.0, 0.16)
	tw.tween_callback(n.hide)


func _take_player_hit(amount: int = -1) -> void:
	if not _song_started or _player == null or not is_instance_valid(_player):
		return
	if _player.has_method("take_damage"):
		if _player.has_method("_end_invincibility"):
			_player._end_invincibility()
		var damage := _penalty if amount < 0 else amount
		var damage_origin := Vector2.ZERO
		if _enemy != null and is_instance_valid(_enemy):
			damage_origin = _enemy.global_position
		_player.take_damage(damage, damage_origin)
		if int(_player.get("health")) <= 0:
			_stop_music()
			_end(&"defeat")


func _transition_running() -> bool:
	var transition := get_node_or_null("/root/SceneTransition")
	return transition != null and bool(transition.call("is_transitioning"))


# ---------------------------------------------------------------- teardown

func _on_player_died() -> void:
	if not _song_started:
		return
	_stop_music()
	_end(&"defeat")


func _on_song_finished() -> void:
	if not _active or not _song_started:
		return
	if _player == null or not is_instance_valid(_player) \
			or int(_player.get("health")) <= 0:
		_stop_music()
		_end(&"defeat")
		return
	_end(&"victory")


func _end(result: StringName = &"") -> void:
	if not _active or _ending:
		return
	if result == &"":
		if is_instance_valid(_player) and int(_player.get("health")) <= 0:
			result = &"defeat"
		else:
			result = &"aborted"
	last_result = result
	_active = false
	_ending = true

	var transition := get_node_or_null("/root/SceneTransition")
	if transition == null:
		push_error("Battle requires the SceneTransition autoload.")
		_finish_battle_at_black()
		get_tree().paused = false
		last_result = &"aborted"
		_ending = false
		return

	var transitioned: bool = await transition.run_action(
			Callable(self, "_finish_battle_at_black"), false)
	if not transitioned:
		push_error("Battle could not start its result transition.")
		_finish_battle_at_black()
		get_tree().paused = false
		last_result = &"aborted"
	# Capture this before _finish_duel_victory clears _enemy: only the final
	# (phase 2) Lich King victory rolls the ending.
	var final_boss := _phase >= 2 \
			and _enemy != null and is_instance_valid(_enemy) \
			and bool(_enemy.get("boss"))
	_ending = false
	if transitioned and last_result == &"victory":
		await _finish_duel_victory()
		if final_boss and last_result == &"victory":
			var ending := get_node_or_null("/root/Ending")
			if ending != null and ending.has_method("play"):
				ending.call("play")


func _finish_duel_victory() -> void:
	if _player == null or not is_instance_valid(_player) \
			or int(_player.get("health")) <= 0:
		last_result = &"defeat"
		return
	if _enemy == null or not is_instance_valid(_enemy):
		push_error("Victory duel has no living enemy to animate.")
		last_result = &"aborted"
		return

	# Phase 1 victory transforms the Lich King instead of killing it: the
	# boss plays its transformation attack in the dungeon, then the second
	# phase duel begins. Phase 2 (and every non-boss species) proceeds to the
	# normal defeat animation below.
	if _is_boss_phase_1():
		if not _enemy.has_method("begin_phase_transition"):
			push_error("Phase 1 boss does not implement begin_phase_transition.")
			last_result = &"aborted"
			return
		var player := _player
		var enemy := _enemy
		_player_process_mode_before_victory = player.process_mode
		player.process_mode = Node.PROCESS_MODE_DISABLED
		var transition_finished: Signal = enemy.call("begin_phase_transition")
		await transition_finished
		if not is_instance_valid(enemy):
			push_error("Victory enemy was removed during its transformation.")
			_restore_player_after_victory(player)
			last_result = &"aborted"
			return
		_restore_player_after_victory(player)
		var transition := get_node_or_null("/root/SceneTransition")
		if transition != null:
			var transitioned: bool = await transition.run_action(
					Callable(self, "_setup_phase_2_chart"), true)
			if not transitioned:
				push_error("Battle could not start the Phase 2 transition.")
				_setup_phase_2_chart()
		else:
			push_error("Battle requires the SceneTransition autoload.")
			_setup_phase_2_chart()
		return

	if not _enemy.has_method("die_from_duel") \
			or not _enemy.has_method("finish_duel_death"):
		push_error("Victory enemy does not implement the duel death flow.")
		last_result = &"aborted"
		return

	var player := _player
	var enemy := _enemy
	_player_process_mode_before_victory = player.process_mode
	player.process_mode = Node.PROCESS_MODE_DISABLED
	var death_finished: Signal = enemy.call("die_from_duel")
	await death_finished
	if not is_instance_valid(enemy):
		push_error("Victory enemy was removed before its rewards were placed.")
		_restore_player_after_victory(player)
		last_result = &"aborted"
		return

	var species := _species_key()
	_coin_reward = randi_range(MIN_COINS, MAX_COINS)
	var game_state := _game_state()
	game_state.call("add_coins", _coin_reward)
	game_state.call("request_reward_toast", "+%d coins" % _coin_reward)

	var gem_given := "already collected"
	if DuelData.GEM_BY_SPECIES.has(species):
		if not bool(game_state.call("has_gem", species)):
			var pickup := GemPickup.new()
			pickup.set("species", species)
			var parent := enemy.get_parent()
			parent.add_child(pickup)
			pickup.global_position = enemy.global_position
			gem_given = str(DuelData.GEM_BY_SPECIES[species]["name"])
	else:
		push_error("No gem is mapped for victory species: " + species)
		gem_given = "missing mapping"
	print("victory reward species=%s coins=+%d gem=%s"
			% [species, _coin_reward, gem_given])

	var enemy_removed: Signal = enemy.call("finish_duel_death")
	await enemy_removed
	_restore_player_after_victory(player)
	_enemy = null


func _restore_player_after_victory(player: Node) -> void:
	if player != null and is_instance_valid(player):
		player.process_mode = _player_process_mode_before_victory


func _game_state() -> Node:
	return get_node("/root/GameState")


func _finish_battle_at_black() -> void:
	_root.visible = false
	if _player != null and is_instance_valid(_player):
		_player.visible = _player_was_visible
	if _enemy != null and is_instance_valid(_enemy):
		_enemy.visible = _enemy_was_visible
	if _player != null and is_instance_valid(_player) and _player.has_signal("died") \
			and _player.died.is_connected(_on_player_died):
		_player.died.disconnect(_on_player_died)
	if _player != null and is_instance_valid(_player) and _player.has_signal("health_changed") \
			and _player.health_changed.is_connected(_refresh_player_bar):
		_player.health_changed.disconnect(_refresh_player_bar)
	if _hud != null and is_instance_valid(_hud):
		_hud.visible = true
		_hud = null
	_stop_music()
	_restore_duel_audio_buses()
	_clear_notes()
	get_node("/root/Audio").call("play_dungeon_music")
	finished.emit()
