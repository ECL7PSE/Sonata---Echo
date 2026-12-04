extends SceneTree
## Integration check that the room gate waits for the duel death/removal flow.

var _fails: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	var slime: Node
	for enemy in get_nodes_in_group("enemies"):
		if str(enemy.get("species")).to_lower() == "slime":
			slime = enemy
			break
	var dungeon: Node = main.get_node_or_null("Dungeon")
	if slime == null or dungeon == null:
		_fail("Main scene did not create its Slime and dungeon")
		_finish(main)
		return

	var gates: Dictionary = dungeon.get("_gates")
	var gate: Node = gates.get("cistern")
	if gate == null:
		_fail("Slime room has no exit gate")
		_finish(main)
		return

	var death_finished: Signal = slime.call("die_from_duel")
	if bool(gate.get("is_open")):
		_fail("Slime room exit gate opened before its death animation")
	await death_finished

	if int(slime.get("state")) != 2:
		_fail("Slime did not enter its death state")
	if str(slime.sprite.animation) != "death":
		_fail("Slime death animation did not finish")
	if bool(gate.get("is_open")):
		_fail("Slime room exit gate opened before enemy removal")

	var enemy_removed: Signal = slime.call("finish_duel_death")
	await enemy_removed
	if not bool(gate.get("is_open")):
		_fail("Slime room exit gate did not open after enemy removal")
	if int(dungeon.get("_defeated_enemies")) != 1:
		_fail("Dungeon did not receive the Slime's removal")

	var boss: Node
	for enemy in get_nodes_in_group("enemies"):
		if bool(enemy.get("boss")):
			boss = enemy
			break
	var boss_gate: Node = gates.get("mimic_den")
	if boss == null or boss_gate == null:
		_fail("Boss room or its return gate is missing")
	else:
		boss_gate.call("open_gate")
		dungeon.call("_on_room_entered", "bone_hall")
		if bool(boss_gate.get("is_open")):
			_fail("Boss room return gate stayed open while the boss was alive")
		var boss_death_finished: Signal = boss.call("die_from_duel")
		await boss_death_finished
		if str(boss.get_node("Sprite").animation) != "Death":
			_fail("Boss did not play its existing Death animation")
		var boss_removed: Signal = boss.call("finish_duel_death")
		await boss_removed
		if not bool(boss_gate.get("is_open")):
			_fail("Boss room return gate did not open after boss removal")
		dungeon.call("_on_room_entered", "bone_hall")
		if not bool(boss_gate.get("is_open")):
			_fail("Boss room return gate closed again after the boss was defeated")

	_finish(main)


func _fail(message: String) -> void:
	_fails.append(message)


func _finish(main: Node) -> void:
	var battle: Node = get_root().get_node_or_null("Battle")
	if battle != null:
		var battle_root: Node = battle.get("_root")
		if is_instance_valid(battle_root):
			battle_root.queue_free()
		var sfx_players: Array = battle.get("_sfx")
		for player in sfx_players:
			if is_instance_valid(player):
				player.queue_free()
		sfx_players.clear()
	if is_instance_valid(main):
		main.queue_free()
	var audio: Node = get_root().get_node_or_null("Audio")
	if audio != null:
		var music_tween: Tween = audio.get("_music_tween")
		if music_tween != null and music_tween.is_running():
			music_tween.kill()
		var music: AudioStreamPlayer = audio.get("_music")
		if music != null:
			music.stop()
			music.stream = null
		for player in audio.get("_players"):
			player.stop()
			player.stream = null
		for player in audio.get("_positional"):
			player.stop()
			player.stream = null
	await process_frame
	await process_frame
	await process_frame
	if _fails.is_empty():
		print("RESULT: OK - room and boss exit gates open after death/removal")
	else:
		for failure in _fails:
			print("FAIL: " + failure)
		print("RESULT: %d FAILURE(S)" % _fails.size())
	quit(0 if _fails.is_empty() else 1)
