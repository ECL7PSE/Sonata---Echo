extends Node2D
## AW - Lich King: example scene. Press F6 to run it.
## The node "Lich" sits at the ground PIVOT (sprites use centered = off, offset = (-96, -164)).
## Swap the palette by dropping Lich_Frost.tres / Lich_Ember.tres / Lich_Blood.tres on Body > Sprite Frames
## (and the matching *_FX.tres on this node's fx_frames).
## It plays every animation in order: the Soul Bolt leaves the staff on the Cast projectile frame and flies to the
## right, the impact plays where it stops, and the Summon Circle opens on the Summon circle frame.

@export var fx_frames: SpriteFrames
const SEQUENCE := ["Idle", "Float", "Cast", "StaffSweep", "Summon", "Taunt", "TeleportOut", "TeleportIn", "Hurt", "Death"]
const LOOP_TIME := 2.0
const BOLT_FRAME := 7          # Cast frame (1-based) that releases the projectile
const BOLT_SPAWN := Vector2(92.0, -89.0)
const CIRCLE_FRAME := 7        # Summon frame (1-based) that opens the circle
const CIRCLE_SPAWN := Vector2(29.0, 0.0)
const BOLT_SPEED := 300.0

@onready var body: AnimatedSprite2D = $Lich/Body
@onready var shadow: AnimatedSprite2D = $Lich/Shadow
@onready var label: Label = $Label
var step := 0


func _ready() -> void:
	body.frame_changed.connect(_on_frame)
	_play_step()


func _on_frame() -> void:
	shadow.frame = body.frame
	if body.animation == "Cast" and body.frame == BOLT_FRAME - 1:
		_bolt()
	if body.animation == "Summon" and body.frame == CIRCLE_FRAME - 1:
		_fx("SummonCircle", $Lich.position + CIRCLE_SPAWN, Vector2(-64, -68))


func _fx(anim: String, pos: Vector2, off: Vector2) -> AnimatedSprite2D:
	var s := AnimatedSprite2D.new()
	s.sprite_frames = fx_frames
	s.centered = false
	s.offset = off
	s.position = pos
	add_child(s)
	s.play(anim)
	if not fx_frames.get_animation_loop(anim):
		s.animation_finished.connect(s.queue_free)
	return s


func _bolt() -> void:
	var b := _fx("SoulBolt", $Lich.position + BOLT_SPAWN, Vector2(-46, -16))
	var t := create_tween()
	t.tween_property(b, "position:x", b.position.x + 160.0, 160.0 / BOLT_SPEED)
	t.tween_callback(func() -> void:
		_fx("SoulBolt_Impact", b.position + Vector2(-6, 0), Vector2(-29, -29))
		b.queue_free())


func _play(anim: String) -> void:
	body.play(anim)
	shadow.play(anim)
	shadow.frame = body.frame
	label.text = anim


func _play_step() -> void:
	var anim: String = SEQUENCE[step]
	_play(anim)
	if body.sprite_frames.get_animation_loop(anim):
		await get_tree().create_timer(LOOP_TIME).timeout
	else:
		await body.animation_finished
		if anim == "Death":
			await get_tree().create_timer(1.0).timeout
	step = (step + 1) % SEQUENCE.size()
	_play_step()
