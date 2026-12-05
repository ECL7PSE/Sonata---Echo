extends Node

## Run persistence: a bench rest is the checkpoint. Coins/upgrades live in
## GameState; this only stores where the run is.

signal saved

const PATH := "user://run.save"

var has_run := false
var seed_value := 0
var depth := 1
var health := 10
var max_health := 10
var scene := "res://scenes/Main.tscn"
var pos := Vector2.ZERO

## The bench checkpoint. Kept apart from the resume position above so that
## CONTINUE still returns to the exact spot the player quit from, while a death
## always returns to the last bench they actually rested at.
var has_checkpoint := false
var checkpoint_pos := Vector2.ZERO
var checkpoint_scene := "res://scenes/Main.tscn"
var checkpoint_health := 10
var checkpoint_max_health := 10
var checkpoint_seed := 0
var checkpoint_depth := 1

## Where the last death left the coins. Zero coins means no shade is owed.
var shade_coins := 0
var shade_scene := ""
var shade_pos := Vector2.ZERO


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_save()


var _map: Node = null
var _applied_scene := ""
var _hooked_player: Node = null
## The player that just died. It is ignored until it leaves the tree, so a
## deferred scene reload cannot apply the checkpoint to the corpse (and consume
## the one application meant for the fresh player).
var _ignored_player: Node = null


## Polled instead of tree_changed: the signal also fires during teardown, when
## get_tree() is already gone.
func _process(_delta: float) -> void:
	if not is_inside_tree():
		return
	var cs := get_tree().current_scene
	if cs != null:
		_apply_if_needed(cs)
	_ensure_map()
	_ensure_shade()
	_ensure_pending_save()
	# Checkpoint benches are owned by DungeonProgression now. SaveManager
	# intentionally does not create one in the starting room.


## The REST door lands you on a floor that has already saved the run.
func _ensure_pending_save() -> void:
	if not GameState.pending_save or not is_inside_tree():
		return
	var cs := get_tree().current_scene
	if cs == null:
		return
	var p := _find_player(cs)
	if p == null:
		return
	GameState.pending_save = false
	save_run(p)


var _shade: Node = null


## The shade waits in the room you died in, so it is rebuilt with that floor.
func _ensure_shade() -> void:
	if _shade != null and is_instance_valid(_shade):
		return
	if shade_coins <= 0 or not is_inside_tree():
		return
	var cs := get_tree().current_scene
	if cs == null or not (cs is Node2D) or cs.scene_file_path != shade_scene:
		return
	var s = load("res://scripts/world/shade.gd").new()
	s.set("coins", shade_coins)
	s.position = shade_pos
	cs.add_child(s)
	_shade = s


## Called by the shade when it dies: the coins are the player's again.
func take_shade() -> int:
	var amount := shade_coins
	shade_coins = 0
	_shade = null
	return amount


## The map overlay lives here so Tab works in every room without a HUD to own
## it. Created only once a floor with a player is up, never over the menu.
func _ensure_map() -> void:
	if _map != null and is_instance_valid(_map):
		return
	if not is_inside_tree() or get_tree().current_scene == null:
		return
	if _find_player(get_tree().current_scene) == null:
		return
	_map = load("res://scripts/ui/map_ui.gd").new()
	add_child(_map)


func toggle_map() -> Node:
	_ensure_map()
	if _map != null and is_instance_valid(_map):
		_map.toggle()
		return _map
	return null


func _apply_if_needed(cs: Node) -> void:
	var p := _find_player(cs)
	if p == null:
		return
	if is_instance_valid(_ignored_player):
		if p == _ignored_player:
			return
	else:
		_ignored_player = null
	# The death hook is not a save feature: a run that never rested still has to
	# end. Hook whichever player is alive, once per instance.
	if p.has_signal("died") \
			and (not is_instance_valid(_hooked_player) or p != _hooked_player):
		p.died.connect(on_death)
		_hooked_player = p
	if not has_run or _applied_scene == cs.scene_file_path:
		return
	_applied_scene = cs.scene_file_path
	apply_to_player(p)


func _find_player(n: Node) -> Node:
	if n is CharacterBody2D and n.has_method("do_attack") and n.has_signal("health_changed"):
		return n
	for c in n.get_children():
		var found := _find_player(c)
		if found != null:
			return found
	return null


## Persists the run.
##
## `checkpoint` marks this save as a bench rest: it also remembers the spot as
## the death checkpoint. Quit-to-menu and window-close calls pass false, so they
## only move the resume point and never overwrite the bench.
func save_run(player: Node, checkpoint := false) -> void:
	if player == null:
		return
	seed_value = GameState.run_seed
	depth = GameState.depth
	health = int(player.get("health"))
	max_health = int(player.get("max_health"))
	pos = player.global_position
	scene = _current_scene_path()
	if checkpoint:
		has_checkpoint = true
		checkpoint_pos = pos
		checkpoint_scene = scene
		checkpoint_health = health
		checkpoint_max_health = max_health
		checkpoint_seed = seed_value
		checkpoint_depth = depth
	_write()


func _current_scene_path() -> String:
	if is_inside_tree() and get_tree().current_scene != null:
		var path := get_tree().current_scene.scene_file_path
		if not path.is_empty():
			return path
	return "res://scenes/Main.tscn"


## Writes the in-memory fields to disk. Used by save_run and by the death path,
## which has to persist the checkpoint plus the updated purse without reading the
## dying player's position or health.
func _write() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("run", "seed", seed_value)
	cfg.set_value("run", "depth", depth)
	cfg.set_value("run", "health", health)
	cfg.set_value("run", "max_health", max_health)
	cfg.set_value("run", "pos", pos)
	cfg.set_value("run", "scene", scene)
	cfg.set_value("run", "coins", GameState.coins)
	cfg.set_value("run", "gems_collected", GameState.gems_collected)
	cfg.set_value("run", "upgrades", GameState.upgrades)
	cfg.set_value("run", "echoes_owned", GameState.echoes_owned)
	cfg.set_value("run", "echoes_equipped", GameState.echoes_equipped)
	cfg.set_value("run", "echo_levels", GameState.echo_levels)
	cfg.set_value("run", "explored", GameState.explored)
	cfg.set_value("run", "boss_rooms", GameState.boss_rooms)
	cfg.set_value("run", "defeated_rooms", GameState.defeated_rooms)
	cfg.set_value("run", "shade_coins", shade_coins)
	cfg.set_value("run", "shade_scene", shade_scene)
	cfg.set_value("run", "shade_pos", shade_pos)
	cfg.set_value("run", "checkpoint", has_checkpoint)
	cfg.set_value("run", "checkpoint_pos", checkpoint_pos)
	cfg.set_value("run", "checkpoint_scene", checkpoint_scene)
	cfg.set_value("run", "checkpoint_health", checkpoint_health)
	cfg.set_value("run", "checkpoint_max_health", checkpoint_max_health)
	cfg.set_value("run", "checkpoint_seed", checkpoint_seed)
	cfg.set_value("run", "checkpoint_depth", checkpoint_depth)
	cfg.save(PATH)
	has_run = true
	saved.emit()


func load_save() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		has_run = false
		return
	has_run = true
	seed_value = int(cfg.get_value("run", "seed", 0))
	depth = int(cfg.get_value("run", "depth", 1))
	GameState.run_seed = seed_value
	GameState.depth = depth
	health = int(cfg.get_value("run", "health", 10))
	max_health = int(cfg.get_value("run", "max_health", 10))
	pos = cfg.get_value("run", "pos", Vector2.ZERO)
	scene = str(cfg.get_value("run", "scene", "res://scenes/Main.tscn"))
	GameState.coins = int(cfg.get_value("run", "coins", 0))
	GameState.gems_collected = _strings(
			cfg.get_value("run", "gems_collected", []))
	var up = cfg.get_value("run", "upgrades", {})
	if up is Dictionary:
		for k in ["hp", "atk", "spd"]:
			GameState.set_upgrade(k, int(up.get(k, 0)))
	GameState.echoes_owned = _strings(cfg.get_value("run", "echoes_owned", []))
	GameState.echoes_equipped = _strings(cfg.get_value("run", "echoes_equipped", []))
	var lv = cfg.get_value("run", "echo_levels", {})
	if lv is Dictionary:
		GameState.echo_levels = lv.duplicate()
	GameState.explored = _strings(cfg.get_value("run", "explored", []))
	GameState.boss_rooms = _strings(cfg.get_value("run", "boss_rooms", []))
	GameState.defeated_rooms = _strings(cfg.get_value("run", "defeated_rooms", []))
	shade_coins = int(cfg.get_value("run", "shade_coins", 0))
	shade_scene = str(cfg.get_value("run", "shade_scene", ""))
	shade_pos = cfg.get_value("run", "shade_pos", Vector2.ZERO)
	has_checkpoint = bool(cfg.get_value("run", "checkpoint", false))
	checkpoint_pos = cfg.get_value("run", "checkpoint_pos", pos)
	checkpoint_scene = str(cfg.get_value("run", "checkpoint_scene", scene))
	checkpoint_health = int(cfg.get_value("run", "checkpoint_health", health))
	checkpoint_max_health = int(cfg.get_value("run", "checkpoint_max_health", max_health))
	checkpoint_seed = int(cfg.get_value("run", "checkpoint_seed", seed_value))
	checkpoint_depth = int(cfg.get_value("run", "checkpoint_depth", depth))
	# A loaded run is about to spawn a fresh player in the same scene path as the
	# previous one. Forget the old application so _apply_if_needed actually puts
	# that player back at the stored position instead of skipping it.
	_applied_scene = ""
	_hooked_player = null
	_ignored_player = null
	GameState.echoes_changed.emit()
	GameState.gems_changed.emit()


## Typed copy of an untyped value read back from a ConfigFile.
func _strings(value) -> Array[String]:
	var out: Array[String] = []
	if value is Array:
		for v in value:
			out.append(str(v))
	return out

## Saves the run from wherever the player is standing, for quit-to-menu and
## closing the window. Does nothing on the start screen, where there is no player.
func save_current() -> void:
	if not is_inside_tree():
		return
	var cs := get_tree().current_scene
	if cs == null:
		return
	var p := _find_player(cs)
	if p != null:
		save_run(p)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_current()

func clear_save() -> void:
	has_run = false
	has_checkpoint = false
	checkpoint_pos = Vector2.ZERO
	checkpoint_scene = "res://scenes/Main.tscn"
	checkpoint_health = 10
	checkpoint_max_health = 10
	checkpoint_seed = 0
	checkpoint_depth = 1
	shade_coins = 0
	shade_scene = ""
	shade_pos = Vector2.ZERO
	_shade = null
	_applied_scene = ""
	_hooked_player = null
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


## Applies the loaded run to a freshly spawned player.
func apply_to_player(player: Node) -> void:
	if player == null:
		return
	if max_health > 0:
		player.set("max_health", max_health)
		player.set("health", clampi(health, 1, max_health))
	player.global_position = pos
	if player.has_signal("health_changed"):
		player.emit_signal("health_changed", int(player.get("health")), int(player.get("max_health")))


## Death. With a bench behind you, the run is kept and the player wakes there.
## Without one, this is the roguelike fallback: a fresh run from the hallway.
## Either way the purse is left as a shade where you fell, and Dead Man's Toll
## keeps a cut of it.
func on_death() -> void:
	var carried := GameState.coins
	var keep := 0
	if GameState.echo_on("dead_mans_toll"):
		# A reinforced Toll keeps more: 25%, then 40%, then 55%.
		keep = int(float(carried) * (0.25 + 0.15 * float(GameState.echo_level("dead_mans_toll"))))
	var owed := maxi(0, carried - keep)
	var drop := pos
	if _hooked_player != null and is_instance_valid(_hooked_player):
		drop = _hooked_player.global_position
	var where := _current_scene_path()
	_ignored_player = _hooked_player if is_instance_valid(_hooked_player) else null
	shade_coins = owed
	shade_pos = drop
	shade_scene = where
	_applied_scene = ""
	_hooked_player = null

	if has_checkpoint:
		# Back to the last bench: same floor, the health saved there, and the
		# spot that was recorded. Coins earned since the rest still drop as the
		# shade, so this is a respawn and not a free undo.
		GameState.coins = keep
		GameState.coins_changed.emit(GameState.coins)
		seed_value = checkpoint_seed
		GameState.run_seed = seed_value
		depth = checkpoint_depth
		GameState.depth = depth
		pos = checkpoint_pos
		scene = checkpoint_scene
		health = checkpoint_health
		max_health = checkpoint_max_health
		_write()
		if is_inside_tree():
			get_tree().call_deferred("reload_current_scene")
		return

	# No bench yet: a fresh run from the starting hall.
	var cleared_rooms := GameState.defeated_rooms.duplicate()
	var kept_gems := GameState.gems_collected.duplicate()
	GameState.reset()
	GameState.defeated_rooms.assign(cleared_rooms)
	GameState.gems_collected.assign(kept_gems)
	GameState.gems_changed.emit()
	if keep > 0:
		GameState.add_coins(keep)
	clear_save()
	# clear_save wipes the purse accounting, so put the dropped shade back.
	shade_coins = owed
	shade_pos = drop
	shade_scene = where
	if is_inside_tree():
		get_tree().call_deferred("reload_current_scene")
