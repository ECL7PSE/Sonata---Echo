extends CharacterBody2D
class_name Enemy
## One entity owns its collision, interaction area, duel, and visual sprite cluster.

signal activated()
signal died()
signal duel_death_animation_finished()
## Emitted once the Lich King's Phase 1 transformation attack has finished
## playing, so the battle can start Phase 2.
signal transformation_finished()

enum State { IDLE, HURT, DEAD }

const InteractPrompt := preload("res://scripts/ui/interact_prompt.gd")

@export var data: Dictionary = {}
@export var boss := false
@export var species := ""
var player: Node2D = null
@export var home_position := Vector2.ZERO
var active := false
var state: int = State.IDLE

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var body_shape: CollisionShape2D = $Body
@onready var interaction_area: Area2D = $InteractionArea
@onready var interaction_shape: CollisionShape2D = \
		$InteractionArea/CollisionShape2D

var _sheets: Dictionary = {}
var _scale := 1.0
var _body_w := 16.0
var _body_h := 16.0
var _cluster_width := 16.0
var _sprite_gap := 0.0
var _sprite_count := 1
var _visual_sprites: Array[AnimatedSprite2D] = []
var _prompt: Label
var _player_in_range := false
var _bob_time := 0.0
var _battle_cooldown := 0.0
var _last_swing_hit := -1
var _dead_handled := false
var _duel_death_started := false
## Current boss duel phase: 1 for the opening rhythm battle, 2 once the
## transformation attack has completed. Non-boss species stay at 1.
var phase := 1
## True while the transformation attack is playing; guards against a second
## transformation and against re-entering Phase 2.
var _phase_transition_active := false
## Screen shake during the transformation attack, driven by decaying jitter on
## the Camera2D offset so it always returns to zero.
var _shake_time_left := 0.0
var _shake_duration := 0.0
const SHAKE_STRENGTH := 14.0

const SPRITES_PER_SPECIES := {
	"RAT": 1,
	"SLIME": 1,
	"BAT": 1,
	"FLYING_EYE": 1,
	"MUSHROOM": 1,
	"GOBLIN": 1,
	"SKELETON": 1,
	"GHOST": 1,
	"MIMIC": 1,
	"LICH_KING": 1,
}
const SCALE_BY_SPRITE_COUNT := {
	1: 1.25,
	2: 1.0,
	3: 0.8,
}
const SPRITE_SPACING := 24.0
const BOSS_ENEMY_SCALE := 1.6
## The player's body sits at z 4 (Z_ACTORS in the dungeon builder). The boss is
## far taller than the player, so it is y-sorted by hand: the player draws in
## front of the robe from the south, and the robe covers them from the north.
## Without this the player always sat on top of the Lich and looked like they
## were walking over it.
const Z_BOSS_BEHIND := 3
const Z_BOSS_FRONT := 5
const INTERACTION_PADDING := 4.0
const FLYING_SPECIES := ["BAT", "FLYING_EYE"]
const FLY_BOB_AMPLITUDE := 2.0
const FLY_BOB_SPEED := 2.0
const BOSS_DAMAGE := 1.2
const GHOST_TINT := Color(0.65, 0.86, 1.0, 0.82)


static func frame_offset(sheet: Dictionary, frame: int, flip: bool) -> Vector2:
	var off: Vector2 = sheet.get("offset", Vector2.ZERO)
	var per: Array = sheet.get("offsets", [])
	if per.size() > frame:
		off = per[frame]
	return Vector2(-off.x if flip else off.x, off.y)


func _ready() -> void:
	if data.is_empty():
		push_error("Enemy has no data; nothing to build")
		return
	_sheets = data["sheets"]
	if player == null:
		_resolve_player()
	home_position = global_position
	# Each encounter owns exactly one intended monster sprite. The old clustered
	# display logic was a swarm presentation and must not duplicate enemies.
	_sprite_count = 1
	var count_scale := 1.25
	_scale = float(data["scale"]) * count_scale
	if boss:
		_scale *= BOSS_ENEMY_SCALE
		# Absolute layer, so the boss never inherits the spawn container's z.
		z_as_relative = false
		z_index = Z_BOSS_FRONT

	var body: Vector2i = data.get("body", Vector2i(16, 16))
	_body_w = float(body.x) * _scale
	_body_h = float(body.y) * _scale
	_sprite_gap = maxf(SPRITE_SPACING, float(body.x) + 4.0) * _scale
	_cluster_width = _body_w + float(_sprite_count - 1) * _sprite_gap

	collision_layer = Layers.ENEMY
	collision_mask = Layers.enemy_mask()
	interaction_area.collision_layer = Layers.ENEMY_INTERACTABLE
	interaction_area.collision_mask = Layers.PLAYER | Layers.PLAYER_HITBOX
	interaction_area.monitoring = true
	_size_shapes()
	_build_animations()
	if species.to_upper() == "GHOST":
		for visual in _visual_sprites:
			visual.modulate = GHOST_TINT

	interaction_area.body_entered.connect(_on_interaction_body_entered)
	interaction_area.body_exited.connect(_on_interaction_body_exited)
	interaction_area.area_entered.connect(_on_interaction_area_entered)
	sprite.frame_changed.connect(_on_sprite_frame_changed)
	_prompt = InteractPrompt.make("E to Fight",
			Vector2(-80.0, -maxf(66.0, _body_h * 1.5 + 36.0)))
	add_child(_prompt)
	add_to_group("enemies")


func activate() -> void:
	if active:
		return
	active = true
	_last_swing_hit = -1
	velocity = Vector2.ZERO
	activated.emit()


func deactivate() -> void:
	active = false
	_last_swing_hit = -1
	_player_in_range = false
	velocity = Vector2.ZERO
	global_position = home_position
	state = State.IDLE
	_play("idle")
	if _prompt != null:
		_prompt.visible = false


func _size_shapes() -> void:
	body_shape.shape = _rect(0.7 * _body_w, 0.55 * _body_h)
	body_shape.position = Vector2(0, -0.275 * _body_h)
	_size_interaction_area()


func _size_interaction_area() -> void:
	interaction_shape.shape = _rect(
			_cluster_width + INTERACTION_PADDING * 2.0,
			_body_h + INTERACTION_PADDING * 2.0)
	interaction_shape.position = Vector2(0, -_body_h * 0.5)


func _rect(w: float, h: float) -> RectangleShape2D:
	var shape := RectangleShape2D.new()
	shape.size = Vector2(maxf(w, 1.0), maxf(h, 1.0))
	return shape


func _build_animations() -> void:
	if boss:
		var lich_frames: SpriteFrames = load(
				"res://Assets/Monsters_Creatures_Fantasy/AW_Lich_King_v1.0/Godot/Lich_Soul.tres")
		sprite.sprite_frames = lich_frames
		sprite.centered = false
		sprite.offset = Vector2(-96, -164)
		sprite.position = Vector2.ZERO
		sprite.scale = Vector2(_scale, _scale)
		sprite.visible = true
		_visual_sprites = [sprite]

		var lich_shadow: AnimatedSprite2D = get_node_or_null("LichShadow") as AnimatedSprite2D
		if lich_shadow == null:
			lich_shadow = AnimatedSprite2D.new()
			lich_shadow.name = "LichShadow"
			add_child(lich_shadow)
		lich_shadow.sprite_frames = load(
				"res://Assets/Monsters_Creatures_Fantasy/AW_Lich_King_v1.0/Godot/Lich_Shadow.tres")
		lich_shadow.centered = false
		lich_shadow.offset = Vector2(-96, -164)
		lich_shadow.modulate = Color(1, 1, 1, 0.35)
		lich_shadow.scale = Vector2(_scale, _scale)
		lich_shadow.z_index = -1
		_play("idle")
		return

	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	for anim in _sheets.keys():
		var sheet: Dictionary = _sheets[anim]
		var atlas := load(sheet["path"]) as Texture2D
		if atlas == null:
			push_warning("Enemy animation sheet is missing: " + str(sheet["path"]))
			continue
		var fw: int = sheet["frame_size"].x
		var fh: int = sheet["frame_size"].y
		frames.add_animation(anim)
		frames.set_animation_loop(anim, anim == "idle" or anim == "walk")
		for i in int(sheet["frames"]):
			var at := AtlasTexture.new()
			at.atlas = atlas
			at.region = Rect2(i * fw, 0, fw, fh)
			frames.add_frame(anim, at)

	sprite.sprite_frames = frames
	_visual_sprites = [sprite]
	var first_x := -float(_sprite_count - 1) * _sprite_gap * 0.5
	for i in _sprite_count:
		var visual := sprite
		if i > 0:
			visual = AnimatedSprite2D.new()
			visual.name = "Sprite_%d" % (i + 1)
			visual.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			visual.sprite_frames = frames
			add_child(visual)
			_visual_sprites.append(visual)
		visual.material = null
		visual.position = Vector2(first_x + float(i) * _sprite_gap, 0)
		visual.scale = Vector2(_scale, _scale)
	_play("idle")
	_apply_frame_offset()


func _apply_frame_offset() -> void:
	if boss:
		return
	if _sheets.is_empty() or sprite.sprite_frames == null \
			or not sprite.sprite_frames.has_animation(sprite.animation):
		return
	var sheet: Dictionary = _sheets.get(sprite.animation, {})
	if sheet.is_empty():
		return
	for visual in _visual_sprites:
		visual.offset = frame_offset(sheet, sprite.frame, sprite.flip_h)


func _play(anim: String) -> void:
	if boss:
		var mapped := "Idle"
		match anim:
			"walk": mapped = "Float"
			"attack": mapped = "StaffSweep"
			"hurt": mapped = "Hurt"
			"death": mapped = "Death"
			"idle": mapped = "Idle"
		if sprite.sprite_frames != null and sprite.sprite_frames.has_animation(mapped):
			sprite.play(mapped)
			var shadow := get_node_or_null("LichShadow") as AnimatedSprite2D
			if shadow != null and shadow.sprite_frames != null \
					and shadow.sprite_frames.has_animation(mapped):
				shadow.play(mapped)
		return
	if not _sheets.has(anim):
		return
	for visual in _visual_sprites:
		visual.play(anim)
		visual.frame = 0
	_apply_frame_offset()


func _on_sprite_frame_changed() -> void:
	if boss:
		var shadow := get_node_or_null("LichShadow") as AnimatedSprite2D
		if shadow != null:
			shadow.animation = sprite.animation
			shadow.frame = sprite.frame
			shadow.frame_progress = sprite.frame_progress
		return
	_apply_frame_offset()
	for visual in _visual_sprites:
		if visual == sprite:
			continue
		if visual.animation != sprite.animation:
			visual.play(sprite.animation)
		visual.flip_h = sprite.flip_h
		visual.frame = sprite.frame
		visual.frame_progress = sprite.frame_progress


func _on_interaction_body_entered(body: Node2D) -> void:
	if body != null and body.has_method("do_attack"):
		player = body
		_player_in_range = true


func _on_interaction_body_exited(body: Node2D) -> void:
	if body == player:
		_player_in_range = false


func _on_interaction_area_entered(area: Area2D) -> void:
	if area == null or state == State.DEAD:
		return
	var attacker := area.get_parent()
	if attacker == null or not attacker.has_method("do_attack"):
		return
	var swing_id: int = attacker.get("swing_id")
	if swing_id == _last_swing_hit:
		return
	_last_swing_hit = swing_id
	_try_start_battle(attacker as Node2D)


func _try_start_battle(attacker: Node2D) -> bool:
	if state == State.DEAD or _battle_cooldown > 0.0:
		return false
	var battle := get_node_or_null("/root/Battle")
	if battle == null or not battle.has_method("start") or battle.is_active():
		return false
	var fighter := player
	if fighter == null or not is_instance_valid(fighter):
		fighter = attacker
	if fighter == null:
		return false
	battle.start(self, fighter)
	if not battle.is_active():
		return false
	_battle_cooldown = 4.0
	_hide_enemy_prompts()
	return true


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") and not event.is_echo() \
			and _player_in_range and active and state != State.DEAD \
			and _battle_cooldown <= 0.0 and _is_nearest_interactable():
		_try_start_battle(player)
		get_viewport().set_input_as_handled()


func _is_nearest_interactable() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var nearest: Enemy = self
	var nearest_distance := global_position.distance_squared_to(player.global_position)
	for node in get_tree().get_nodes_in_group("enemies"):
		if not (node is Enemy):
			continue
		var candidate := node as Enemy
		if candidate == self or not candidate._player_in_range \
				or not candidate.active or candidate.state == State.DEAD \
				or candidate.player != player:
			continue
		var distance := candidate.global_position.distance_squared_to(
				player.global_position)
		if distance < nearest_distance:
			nearest = candidate
			nearest_distance = distance
	return nearest == self


func _hide_enemy_prompts() -> void:
	for node in get_tree().get_nodes_in_group("enemies"):
		if node is Enemy:
			var other := node as Enemy
			if other._prompt != null:
				other._prompt.visible = false


func _process(delta: float) -> void:
	if _shake_time_left > 0.0:
		_shake_time_left = maxf(_shake_time_left - delta, 0.0)
		var cam := _get_camera()
		if cam != null:
			var t := 0.0
			if _shake_duration > 0.0:
				t = _shake_time_left / _shake_duration
			cam.offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) \
				* SHAKE_STRENGTH * t
			if _shake_time_left <= 0.0:
				cam.offset = Vector2.ZERO
	if FLYING_SPECIES.has(species.to_upper()) and state != State.DEAD:
		_bob_time += delta
		var bob := sin(_bob_time * FLY_BOB_SPEED) * FLY_BOB_AMPLITUDE
		for visual in _visual_sprites:
			visual.position.y = bob
	if _prompt == null:
		return
	var battle := get_node_or_null("/root/Battle")
	var duel_active: bool = battle != null and battle.has_method("is_active") \
			and battle.is_active()
	_prompt.visible = active and _player_in_range and state != State.DEAD \
			and _battle_cooldown <= 0.0 and not duel_active \
			and is_instance_valid(player) and _is_nearest_interactable()


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	_update_boss_depth()
	_battle_cooldown = maxf(_battle_cooldown - delta, 0.0)


## Manual y-sort for the boss only: its feet are the node origin, so a player
## whose feet are lower on screen is in front of the robe, and one whose feet
## are higher is behind it. Small monsters keep the default layering.
func _update_boss_depth() -> void:
	if not boss or player == null or not is_instance_valid(player):
		return
	z_index = Z_BOSS_BEHIND \
			if player.global_position.y > global_position.y else Z_BOSS_FRONT


func damage_amount() -> int:
	var raw := float(data.get("damage", 1))
	if boss:
		raw *= BOSS_DAMAGE
	return int(round(raw)) * 2


func _die() -> void:
	if state == State.DEAD:
		return
	state = State.DEAD
	_sfx_enemy("death")
	velocity = Vector2.ZERO
	interaction_area.collision_layer = 0
	interaction_area.collision_mask = 0
	interaction_area.monitoring = false
	collision_layer = 0
	body_shape.disabled = true
	set_physics_process(false)
	set_process(false)
	if _prompt != null:
		_prompt.visible = false
	died.emit()
	var death_animation := "Death" if boss else "death"
	if sprite.sprite_frames == null \
			or not sprite.sprite_frames.has_animation(death_animation):
		var fallback := create_tween().set_parallel(true)
		for visual in _visual_sprites:
			fallback.tween_property(visual, "scale", visual.scale * 0.2, 0.35)
			fallback.tween_property(visual, "modulate:a", 0.0, 0.35)
		fallback.finished.connect(_on_death_finished, CONNECT_ONE_SHOT)
		return
	_play("death")
	sprite.animation_finished.connect(_on_death_finished, CONNECT_ONE_SHOT)
	if not sprite.is_playing():
		call_deferred("_on_death_finished")
		return
	var frame_count := int(sprite.sprite_frames.get_frame_count(death_animation))
	var fps: float = sprite.sprite_frames.get_animation_speed(death_animation)
	if fps <= 0.0:
		fps = 12.0
	var timer := Timer.new()
	timer.name = "DeathSafety"
	timer.one_shot = true
	timer.wait_time = float(frame_count) / fps + 0.5
	timer.timeout.connect(_on_death_finished)
	add_child(timer)
	timer.start()


func die_from_duel() -> Signal:
	_duel_death_started = true
	_die()
	return duel_death_animation_finished


func _on_death_finished() -> void:
	if _dead_handled or state != State.DEAD:
		return
	_dead_handled = true
	var timer := get_node_or_null("DeathSafety")
	if timer != null:
		timer.queue_free()
	if _duel_death_started:
		duel_death_animation_finished.emit()
		return
	_remove_after_death()


func finish_duel_death() -> Signal:
	if not is_inside_tree():
		return tree_exited
	_remove_after_death()
	return tree_exited


## Begins the Lich King's Phase 1 transformation: swaps to the blue Frost
## palette, plays the StaffSweep attack animation, and shakes the screen.
## Returns transformation_finished, which fires once the attack animation ends.
func begin_phase_transition() -> Signal:
	if _phase_transition_active:
		return transformation_finished
	_phase_transition_active = true
	phase = 2
	_set_frost_palette()
	_play("attack")
	_start_camera_shake(1.5)
	sprite.animation_finished.connect(_on_transition_animation_finished, CONNECT_ONE_SHOT)
	if not sprite.is_playing():
		_on_transition_animation_finished()
	return transformation_finished


func _on_transition_animation_finished() -> void:
	_stop_camera_shake()
	transformation_finished.emit()


## Swaps the boss sprite (and its shadow's animation source) to the existing
## Frost palette sheets so the transformation reads as a clear color change.
## Frost strips share the Soul strips' frame sizes, so offset, scale and
## framing carry over without positioning or scaling glitches.
func _set_frost_palette() -> void:
	var frost := load(
			"res://Assets/Monsters_Creatures_Fantasy/AW_Lich_King_v1.0/Godot/Lich_Frost.tres")
	if frost is SpriteFrames:
		sprite.sprite_frames = frost
	var shadow := get_node_or_null("LichShadow") as AnimatedSprite2D
	if shadow != null and shadow.sprite_frames != null:
		shadow.play(sprite.animation)
		shadow.frame = sprite.frame


## Starts a decaying screen shake on the game Camera2D for the given duration.
func _start_camera_shake(duration: float) -> void:
	_shake_duration = duration
	_shake_time_left = duration


## Stops the screen shake and returns the Camera2D offset to zero.
func _stop_camera_shake() -> void:
	_shake_time_left = 0.0
	_shake_duration = 0.0
	var cam := _get_camera()
	if cam != null:
		cam.offset = Vector2.ZERO


## Finds the Camera2D (owned by the player) so the transform can shake the screen.
func _get_camera() -> Camera2D:
	var p: Node2D = player
	if p == null or not is_instance_valid(p):
		var root := get_tree().current_scene
		if root != null:
			for child in root.get_children():
				if child.has_method("take_damage") and child.has_method("do_attack"):
					p = child as Node2D
					break
	if p != null:
		var cam := p.get_node_or_null("Camera2D")
		if cam is Camera2D:
			return cam
	return null


func was_defeated_by_duel() -> bool:
	return _duel_death_started and _dead_handled


func _remove_after_death() -> void:
	if is_inside_tree():
		var fade := create_tween()
		fade.set_parallel(true)
		for visual in _visual_sprites:
			fade.tween_property(visual, "modulate:a", 0.0, 0.4)
		fade.finished.connect(queue_free, CONNECT_ONE_SHOT)
	else:
		queue_free()


func _resolve_player() -> void:
	call_deferred("_look_for_player")


func _look_for_player() -> void:
	var root := get_tree().current_scene
	if root == null:
		root = get_tree().root
	if root == null:
		return
	for child in root.get_children():
		if child.has_method("take_damage") and child.has_method("do_attack"):
			player = child as Node2D
			return


func _sfx_enemy(action: String) -> void:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return
	var audio := tree.root.get_node_or_null("Audio")
	if audio != null:
		audio.call("play_enemy", species, action, global_position, boss)
