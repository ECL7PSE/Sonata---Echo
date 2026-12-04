extends Node2D
class_name DungeonGate

@export_enum("Up", "Down", "Left", "Right") var direction := "Down"

const DOOR_SHEET := "res://Assets/etc/pixor-library-dungeon-key-door-64px-8-sides.png"
const CELL_SIZE := 64
const FRAME_COUNT := 14
const DUNGEON_SCALE := 2.0
const OPEN_FPS := 12.0
const OVERLAP_PX := 8.0
const FADE_DURATION := 0.4

var is_open := false

var _sprite: AnimatedSprite2D
var _body: StaticBody2D
var _collision: CollisionShape2D
var _open_tween: Tween
var _open_generation := 0


func _ready() -> void:
	z_index = 4
	z_as_relative = false
	_build_sprite()
	_build_collision()
	close_gate()


func _build_sprite() -> void:
	_sprite = AnimatedSprite2D.new()
	_sprite.name = "DoorSprite"
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.centered = true

	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	frames.add_animation("closed")
	frames.add_animation("open")
	frames.set_animation_loop("closed", true)
	frames.set_animation_loop("open", false)
	frames.set_animation_speed("closed", 1.0)
	frames.set_animation_speed("open", OPEN_FPS)

	var row := _direction_row()
	var texture: Texture2D = load(DOOR_SHEET)
	for frame_index in FRAME_COUNT:
		var atlas := AtlasTexture.new()
		atlas.atlas = texture
		atlas.region = Rect2(frame_index * CELL_SIZE, row * CELL_SIZE,
				CELL_SIZE, CELL_SIZE)
		frames.add_frame("open", atlas)
		if frame_index == 0:
			frames.add_frame("closed", atlas)

	_sprite.sprite_frames = frames
	if direction == "Left" or direction == "Right":
		_sprite.scale = Vector2(
				(96.0 + OVERLAP_PX * 2.0) / (CELL_SIZE * DUNGEON_SCALE),
				(96.0 + OVERLAP_PX * 2.0) / (CELL_SIZE * DUNGEON_SCALE))
	else:
		_sprite.scale = Vector2(
				(96.0 + OVERLAP_PX * 2.0) / (CELL_SIZE * DUNGEON_SCALE),
				(96.0 + OVERLAP_PX * 2.0) / (CELL_SIZE * DUNGEON_SCALE))
	_sprite.position = Vector2.ZERO
	_sprite.play("closed")
	add_child(_sprite)


func _direction_row() -> int:
	match direction:
		"Up":
			return 4
		"Right":
			return 2
		"Down":
			return 0
		"Left":
			return 6
		_:
			return 0


func _build_collision() -> void:
	_body = StaticBody2D.new()
	_body.name = "GateCollision"
	_body.collision_layer = Layers.WORLD
	_body.collision_mask = 0
	_collision = CollisionShape2D.new()
	_collision.name = "Shape"
	var box := RectangleShape2D.new()
	if direction == "Left" or direction == "Right":
		box.size = Vector2(16.0 / DUNGEON_SCALE,
				112.0 / DUNGEON_SCALE)
	else:
		box.size = Vector2(112.0 / DUNGEON_SCALE,
				16.0 / DUNGEON_SCALE)
	_collision.shape = box
	_body.add_child(_collision)
	add_child(_body)


func close_gate() -> void:
	_open_generation += 1
	if _open_tween != null and _open_tween.is_running():
		_open_tween.kill()
	_open_tween = null
	is_open = false
	_sprite.modulate = Color.WHITE
	_sprite.play("closed")
	_sprite.frame = 0
	_collision.disabled = false
	visible = true
	print("GATE closed direction=", direction, " position=", global_position)


func open_gate() -> void:
	if is_open:
		return
	is_open = true
	_open_generation += 1
	var generation := _open_generation
	_collision.disabled = true
	_sprite.play("open")
	print("GATE open direction=", direction, " position=", global_position)
	await _sprite.animation_finished
	if generation != _open_generation or not is_instance_valid(self):
		return
	_sprite.frame = _sprite.sprite_frames.get_frame_count("open") - 1
	_open_tween = create_tween()
	_open_tween.tween_property(_sprite, "modulate:a", 0.0, FADE_DURATION)
