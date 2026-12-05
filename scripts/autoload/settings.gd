extends Node
## Persistent player settings: audio volumes, window mode, duel speed and
## difficulty.
##
## Applied on boot and saved to user://settings.cfg whenever they change, so the
## menu and the pause screen share one source of truth and the choice survives a
## restart.

const PATH := "user://settings.cfg"
## The duel code and the audio manager share these design levels, so the fader
## scales around the mix the game was built at instead of replacing it with 0 dB.
const AudioManager := preload("res://scripts/autoload/audio_manager.gd")

var music := 1.0
var sfx := 1.0
var fullscreen := false
## Note fall speed level for the rhythm duel, 1.0 (slowest) to 12.0 (fastest).
## The level sets how long a note stays visible before the judge line, the way
## rhythm games do; the chart timing itself never changes.
var note_speed := 5.0
## Duel chart difficulty: 0 = normal, 1 = expert. Expert fills the empty
## half-beats of each song's own grid, so the extra notes stay on the music.
var difficulty := 0
## Window size to come back to when leaving fullscreen, so the window does not
## return at some cramped default.
var _windowed_size := Vector2i.ZERO


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		music = clampf(float(cfg.get_value("audio", "music", 1.0)), 0.0, 1.0)
		sfx = clampf(float(cfg.get_value("audio", "sfx", 1.0)), 0.0, 1.0)
		fullscreen = bool(cfg.get_value("video", "fullscreen", false))
		note_speed = clampf(float(cfg.get_value("game", "note_speed", 5.0)), 1.0, 12.0)
		difficulty = clampi(int(cfg.get_value("game", "difficulty", 0)), 0, 1)
	apply()


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music", music)
	cfg.set_value("audio", "sfx", sfx)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("game", "note_speed", note_speed)
	cfg.set_value("game", "difficulty", difficulty)
	cfg.save(PATH)


## Pushes the current values into the engine. Safe to call any time.
func apply() -> void:
	_set_bus("Music", music)
	_set_bus("SFX", sfx)
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen \
		else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)
		if not fullscreen and _windowed_size != Vector2i.ZERO:
			DisplayServer.window_set_size(_windowed_size)


## F11 toggles from anywhere, including mid-run.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_F11:
		set_fullscreen(not fullscreen)
		get_viewport().set_input_as_handled()


func set_music(value: float) -> void:
	music = clampf(value, 0.0, 1.0)
	apply()
	save_settings()


func set_difficulty(value: int) -> void:
	difficulty = clampi(value, 0, 1)
	save_settings()


func set_note_speed(value: float) -> void:
	note_speed = clampf(value, 1.0, 12.0)
	save_settings()


func set_sfx(value: float) -> void:
	sfx = clampf(value, 0.0, 1.0)
	apply()
	save_settings()


## Returns the mode actually in effect. Embedded editor views ignore the
## request, so callers can tell the user why nothing happened.
func set_fullscreen(on: bool) -> bool:
	if on and not fullscreen:
		_windowed_size = DisplayServer.window_get_size()
	fullscreen = on
	DisplayServer.window_set_mode(
		DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED
	)
	if not on and _windowed_size != Vector2i.ZERO:
		DisplayServer.window_set_size(_windowed_size)
	save_settings()
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED
	return DisplayServer.window_get_mode() == want


func _set_bus(bus: String, value: float) -> void:
	var idx := AudioServer.get_bus_index(bus)
	if idx < 0:
		return
	var linear := clampf(value, 0.0, 1.0)
	# The bottom of the travel is true silence; the rest is shaped so the quiet
	# half is actually quiet. A plain linear fader sat at -26 dB near the bottom,
	# which still reads as loud on the game's full-scale music and SFX clips.
	if linear <= 0.001:
		AudioServer.set_bus_mute(idx, true)
		return
	AudioServer.set_bus_mute(idx, false)
	var base := AudioManager.MUSIC_DB if bus == "Music" else AudioManager.SFX_DB
	AudioServer.set_bus_volume_db(idx, base + linear_to_db(linear * linear))
