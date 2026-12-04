extends Area2D
class_name GemPickup

const DuelData := preload("res://scripts/battle/duel_content.gd")
const Layers := preload("res://scripts/core/layers.gd")

const PICKUP_RADIUS := 28.0
const GEM_SCALE := 0.75

var species := ""
var _collected := false
var _gem: AnimatedSprite2D
var _spark: AnimatedSprite2D


func _ready() -> void:
	collision_layer = 0
	collision_mask = Layers.PLAYER
	monitoring = true
	monitorable = false
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = PICKUP_RADIUS
	shape.shape = circle
	add_child(shape)

	_gem = AnimatedSprite2D.new()
	_gem.name = "Gem"
	_gem.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_gem.scale = Vector2.ONE * GEM_SCALE
	_gem.sprite_frames = _make_gem_frames()
	_gem.play("idle")
	add_child(_gem)

	_spark = AnimatedSprite2D.new()
	_spark.name = "Spark"
	_spark.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_spark.z_index = 1
	_spark.scale = Vector2.ONE * 1.25
	_spark.sprite_frames = _make_spark_frames()
	_spark.animation_finished.connect(_on_spark_finished)
	add_child(_spark)
	_play_spark()

	body_entered.connect(_on_body_entered)
	_float_gem()


func _make_gem_frames() -> SpriteFrames:
	var info: Dictionary = DuelData.GEM_BY_SPECIES.get(species, {})
	var path := str(info.get("path", ""))
	var texture := load(path) as Texture2D
	if texture == null:
		push_error("Gem sprite could not be loaded: " + path)
		return SpriteFrames.new()
	var frame_size: Vector2i = info.get("frame_size", Vector2i.ZERO)
	if frame_size.x <= 0 or frame_size.y <= 0:
		push_error("Gem sprite has invalid frame dimensions: " + path)
		return SpriteFrames.new()

	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	frames.add_animation("idle")
	frames.set_animation_loop("idle", true)
	frames.set_animation_speed("idle", 10.0)
	var count := texture.get_width() / frame_size.x
	for i in count:
		var atlas := AtlasTexture.new()
		atlas.atlas = texture
		atlas.region = Rect2(i * frame_size.x, 0, frame_size.x, frame_size.y)
		frames.add_frame("idle", atlas)
	if frames.get_frame_count("idle") == 0:
		push_error("Gem sprite sheet contains no complete frames: " + path)
	return frames


func _make_spark_frames() -> SpriteFrames:
	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	frames.add_animation("spark")
	frames.set_animation_loop("spark", false)
	frames.set_animation_speed("spark", 20.0)
	for i in 10:
		var path := "%sSpark - %04d.png" % [DuelData.SPARK_FRAMES_DIR, i]
		var texture := load(path) as Texture2D
		if texture == null:
			push_error("Gem spark frame could not be loaded: " + path)
			return frames
		frames.add_frame("spark", texture)
	return frames


func _float_gem() -> void:
	var base_y := _gem.position.y
	var tween := create_tween().set_loops()
	tween.tween_property(_gem, "position:y", base_y - 4.0, 0.7)
	tween.tween_property(_gem, "position:y", base_y, 0.7)


func _play_spark() -> void:
	if _spark == null or _spark.sprite_frames == null \
			or not _spark.sprite_frames.has_animation("spark"):
		return
	_spark.show()
	_spark.play("spark")


func _on_spark_finished() -> void:
	_spark.hide()


func _on_body_entered(body: Node2D) -> void:
	if _collected or body == null or not body.has_method("take_damage"):
		return
	var state := get_node_or_null("/root/GameState")
	if state == null or not bool(state.call("add_gem", species)):
		return
	_collected = true
	_gem.hide()
	_play_pickup_sound()
	_play_spark()
	await _spark.animation_finished
	queue_free()


func _play_pickup_sound() -> void:
	var path := DuelData.PICKUP_SFX
	var stream := load(path) as AudioStream
	if stream == null:
		push_error("Gem pickup sound could not be loaded: " + path)
		return
	if AudioServer.get_bus_index("SFX") < 0:
		var bus_index := AudioServer.bus_count
		AudioServer.add_bus(bus_index)
		AudioServer.set_bus_name(bus_index, "SFX")
		AudioServer.set_bus_send(bus_index, "Master")
	var player := AudioStreamPlayer2D.new()
	player.stream = stream
	player.bus = "SFX"
	player.volume_db = DuelData.PICKUP_SFX_VOLUME_DB
	player.finished.connect(player.queue_free)
	get_tree().current_scene.add_child(player)
	player.global_position = global_position
	player.play()
