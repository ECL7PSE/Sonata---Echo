extends Node2D

const InteractPrompt := preload("res://scripts/ui/interact_prompt.gd")
const REACH := 72.0
const SPRITE_PATH := "res://Assets/Monsters_Creatures_Fantasy/Character1_spritesheet.png"
const FRAME_SIZE := Vector2i(37, 32)
const IDLE_FRAME_COUNT := 5
const MERCHANT_SCALE := 0.62
const MERCHANT_AUDIO_BUS := "SFX"

var _prompt: Label
var _player: Node2D
var _shop: Node
var _near := false
var _interaction_lock := false
var _voice: AudioStreamPlayer
var _last_sound := -1

@export var merchant_sounds: Array[AudioStream] = [
	load("res://audio/A_mysterious_little__#1-1795706209563.mp3"),
	load("res://audio/A_mysterious_little__#2-1795706528445.mp3"),
	load("res://audio/A_mysterious_little__#3-1795706209565.mp3"),
	load("res://audio/A_mysterious_little__#4-1795706250305.mp3"),
]


func _ready() -> void:
	z_index = 4
	if not InputMap.has_action("interact"):
		InputMap.add_action("interact")
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_E
		InputMap.action_add_event("interact", ev)
	var sprite := AnimatedSprite2D.new()
	sprite.name = "Sprite"
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	frames.add_animation("idle")
	frames.set_animation_loop("idle", true)
	frames.set_animation_speed("idle", 7.0)
	var sheet: Texture2D = load(SPRITE_PATH)
	for frame_index in IDLE_FRAME_COUNT:
		var atlas := AtlasTexture.new()
		atlas.atlas = sheet
		atlas.region = Rect2(frame_index * FRAME_SIZE.x, 0,
				FRAME_SIZE.x, FRAME_SIZE.y)
		frames.add_frame("idle", atlas)
	sprite.sprite_frames = frames
	sprite.scale = Vector2(MERCHANT_SCALE, MERCHANT_SCALE)
	sprite.centered = false
	sprite.offset = Vector2(-18.5, -32)
	sprite.position = Vector2.ZERO
	add_child(sprite)
	sprite.play("idle")

	_voice = AudioStreamPlayer.new()
	_voice.name = "MerchantVoice"
	_voice.process_mode = Node.PROCESS_MODE_ALWAYS
	_voice.bus = MERCHANT_AUDIO_BUS if AudioServer.get_bus_index(MERCHANT_AUDIO_BUS) >= 0 \
			else "Master"
	add_child(_voice)

	var body := StaticBody2D.new()
	body.name = "MerchantBody"
	body.collision_layer = 1
	body.collision_mask = 0
	var body_shape := CollisionShape2D.new()
	body_shape.name = "CollisionShape2D"
	var body_box := RectangleShape2D.new()
	body_box.size = Vector2(24, 24)
	body_shape.shape = body_box
	body_shape.position = Vector2(0, -12)
	body.add_child(body_shape)
	add_child(body)

	_prompt = InteractPrompt.make("E to Buy", Vector2(-80, -42))
	_prompt.z_index = 50
	_prompt.z_as_relative = false
	add_child(_prompt)


func _process(_delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = _find_player()
	if _player == null:
		return
	_near = global_position.distance_to(_player.global_position) <= REACH
	_prompt.visible = _near and not (_shop != null and _shop.visible)


func _unhandled_input(event: InputEvent) -> void:
	if not _near or _interaction_lock or not event.is_action_pressed("interact"):
		return
	if _shop != null and _shop.visible:
		return
	_open_shop()
	get_viewport().set_input_as_handled()


func _open_shop() -> void:
	if _shop == null:
		var shop_script: Script = load("res://scripts/ui/shop_ui.gd")
		if shop_script == null:
			push_error("Merchant could not load the shop UI script")
			return
		_shop = shop_script.new()
		_shop.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_shop)
		_shop.closed.connect(_on_shop_closed)
	_interaction_lock = true
	_prompt.visible = false
	_play_random_voice()
	get_tree().paused = true
	_shop.open()


func _on_shop_closed() -> void:
	get_tree().paused = false
	_interaction_lock = false
	_prompt.visible = _near
	_play_random_voice()


func _play_random_voice() -> void:
	if merchant_sounds.is_empty():
		return
	if _voice.playing:
		_voice.stop()
	var count := merchant_sounds.size()
	var choices: Array[int] = []
	for i in count:
		if i != _last_sound:
			choices.append(i)
	if choices.is_empty():
		return
	var index := choices[randi() % choices.size()]
	_last_sound = index
	var stream: AudioStream = merchant_sounds[index]
	if stream != null:
		_voice.stream = stream
		_voice.play()


func _find_player() -> Node2D:
	for node in get_tree().get_nodes_in_group("player"):
		return node
	var stack: Array[Node] = [get_tree().root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is CharacterBody2D and node.has_method("do_attack"):
			return node
		stack.append_array(node.get_children())
	return null
