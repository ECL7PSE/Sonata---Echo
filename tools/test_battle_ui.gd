extends SceneTree

# Headless smoke test for the rhythm-duel UI. _ready() bails out in headless,
# so we call _build() by hand and assert the layout is sane.

class MockEnemy extends Node:
	var species := "slime"
	var boss := false

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var problems: Array[String] = []
	var BattleScript = load("res://scripts/battle/battle.gd")
	var DuelData = load("res://scripts/battle/duel_content.gd")
	var b = BattleScript.new()
	root.add_child(b)
	b._build()
	if not is_equal_approx(float(BattleScript.START_DELAY), 3.0):
		problems.append("duel countdown should remain 3 seconds")

	var music_bus := AudioServer.get_bus_index("Music")
	var sfx_bus := AudioServer.get_bus_index("SFX")
	var old_music_db := AudioServer.get_bus_volume_db(music_bus) if music_bus >= 0 else 0.0
	var old_sfx_db := AudioServer.get_bus_volume_db(sfx_bus) if sfx_bus >= 0 else 0.0
	b._configure_duel_audio_buses()
	music_bus = AudioServer.get_bus_index("Music")
	sfx_bus = AudioServer.get_bus_index("SFX")
	if music_bus < 0 or sfx_bus < 0:
		problems.append("duel Music and SFX buses were not created")
	else:
		var want_music: float = old_music_db + float(BattleScript.MUSIC_VOLUME_DB)
		var want_sfx: float = old_sfx_db + float(BattleScript.SFX_BUS_VOLUME_DB)
		if not is_equal_approx(AudioServer.get_bus_volume_db(music_bus), want_music) \
				or not is_equal_approx(AudioServer.get_bus_volume_db(sfx_bus), want_sfx):
			problems.append("duel bus levels should trim the player's mix (want Music %.1fdB / SFX %.1fdB)"
					% [want_music, want_sfx])
		b._restore_duel_audio_buses()
		if not is_equal_approx(AudioServer.get_bus_volume_db(music_bus), old_music_db) \
				or not is_equal_approx(AudioServer.get_bus_volume_db(sfx_bus), old_sfx_db):
			problems.append("duel audio bus levels were not restored")

	var enemy := MockEnemy.new()
	root.add_child(enemy)
	b._enemy = enemy
	b._start_chart()
	b._update_countdown()
	if b._countdown_label == null or b._countdown_label.text != "3":
		problems.append("countdown should show 3 before Slime music starts")
	if b._song_started or b._music == null or b._music.playing:
		problems.append("Slime music should wait for the countdown")
	b._update_notes()
	b._update_black_notes()
	for note in b._notes:
		if note.visible:
			problems.append("normal note appeared too early in the countdown")
			break
	for note in b._black_notes:
		if note.visible:
			problems.append("black note appeared before Slime music started")
			break
	if not b._pattern.is_empty():
		# The travel time follows the player's note-speed setting, so derive it
		# from the battle's own speed instead of the default-speed constant.
		var travel: float = (float(BattleScript.JUDGE_Y) - float(BattleScript.TRACK_TOP)) / float(b._speed)
		b._chart_time = float(b._pattern[0]["time"]) - travel + 0.05 \
				+ BattleScript.CHART_SYNC_OFFSET
		b._update_notes()
		if not b._notes[0].visible or b._song_started:
			problems.append("first note should scroll in during countdown pre-roll")
		else:
			var first_note_y: float = b._notes[0].position.y + BattleScript.NOTE_SIZE * 0.5
			if first_note_y < BattleScript.TRACK_TOP - 0.5 \
					or first_note_y > BattleScript.TRACK_TOP + 0.05 * float(b._speed) + 1.0:
				problems.append("first note should enter near the top of the rail")
	if b._music != null and b._music.stream.resource_path != "res://audio/Music/Slime.ogg":
		problems.append("duel did not use the edited Slime music")
	b._active = true
	b._lead_started_usec = Time.get_ticks_usec() - int(BattleScript.PRE_ROLL * 1000000.0)
	b._process(0.016)
	if not b._song_started or b._music == null or not b._music.playing:
		problems.append("Slime music did not start when the countdown ended")
	if b._notes.is_empty() or not b._notes[0].visible:
		problems.append("first note should appear when Slime music starts")
	else:
		b._chart_time = float(b._pattern[0]["time"]) + BattleScript.CHART_SYNC_OFFSET
		b._update_notes()
		if not is_equal_approx(b._notes[0].position.y + BattleScript.NOTE_SIZE * 0.5,
				BattleScript.JUDGE_Y):
			problems.append("first note should reach the hit line with the sync correction")
	if b._countdown_label != null and b._countdown_label.visible:
		problems.append("countdown should hide when Slime music starts")

	if b.get_child_count() == 0:
		problems.append("battle built no UI root")

	var labels := {}
	var stack: Array = [b]
	while stack.size() > 0:
		var n = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is Label:
			labels[str(n.text)] = n

	# The lane words were cut on request: the rail and the keycaps carry the
	# meaning now, so none of them may come back.
	for name in ["fight", "rest", "feint", "ATTACK", "REST", "FEINT"]:
		if labels.has(name):
			problems.append("lane word %s should have been removed" % name)

	if b._beat_dots.size() != 4:
		problems.append("expected 4 beat dots, got %d" % b._beat_dots.size())
	if b._lane_glow.size() != 4:
		problems.append("expected 4 lane glows, got %d" % b._lane_glow.size())
	if b._pbar_fill == null or b._pbar_fill.texture == null:
		problems.append("player health bar has no fill texture")
	if b._root.find_child("EnemyHealthBar", true, false) != null:
		problems.append("enemy health bar should be removed")
	# Live beat markers sit above the rails; no turn-state banner is present.
	if b._beat_dots.size() > 0 and b._beat_dots[0].position.y > 60:
		problems.append("beat markers not at the top: y=%.0f" % b._beat_dots[0].position.y)

	for species in DuelData.SONG_BY_SPECIES:
		var path: String = DuelData.SONG_BY_SPECIES[species]
		if not FileAccess.file_exists(path):
			problems.append("missing battle music " + species)
			continue
		var stream := load(path) as AudioStream
		if stream == null or stream.get_length() <= 0.0:
			problems.append("battle music failed to load " + species)

	print("battle ui : labels=%d dots=%d glows=%d" % [labels.size(), b._beat_dots.size(), b._lane_glow.size()])
	if b._music != null:
		b._music.stop()
		b._music.stream = null
	b._stop_music()
	b._restore_duel_audio_buses()
	b.queue_free()
	enemy.queue_free()
	await process_frame
	await process_frame
	if problems.size() == 0:
		print("RESULT: OK")
	else:
		for p in problems:
			print("FAIL ", p)
		print("RESULT: %d problem(s)" % problems.size())
	quit()
