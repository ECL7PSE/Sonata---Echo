extends SceneTree
## Headless checks for mapped continuous charts, holds, and hazard clearance.

const DuelData := preload("res://scripts/battle/duel_content.gd")
const BattleScript := preload("res://scripts/battle/battle.gd")

var _fails: Array[String] = []
var _checks := 0


class MockEnemy extends Node:
	var species := ""
	var boss := false


func _initialize() -> void:
	var battle: Node = BattleScript.new()
	root.add_child(battle)
	var enemy := MockEnemy.new()
	root.add_child(enemy)
	battle._enemy = enemy

	for species in DuelData.GEM_SLOT_ORDER:
		enemy.species = "lich_king" if species == "BOSS" else species.to_lower()
		enemy.boss = species == "BOSS"
		var song_path: String = DuelData.SONG_BY_SPECIES[species]
		var stream := load(song_path) as AudioStream
		_check(stream != null, "%s song could not be loaded" % species)
		if stream == null:
			continue
		battle._song_length = stream.get_length()
		var beatmap_path: String = DuelData.BEATMAP_BY_SPECIES[species]
		var rows: Array[Dictionary] = battle.call(
				"_load_beatmap", beatmap_path, species)
		_check(rows.size() > 0, "%s beatmap has no valid rows" % species)
		battle._pattern.clear()
		battle.call("_build_chart_pattern", rows)
		var chart: Array = battle._pattern.duplicate(true)
		_check(chart.size() == rows.size(),
				"%s does not produce one note per CSV row" % species)
		_check(_is_sorted(chart), "%s chart is not time-sorted" % species)
		_check(_lane_counts_are_balanced(chart),
				"%s lanes are not distributed fairly" % species)
		_check(_has_no_triple_lane_repeats(chart),
				"%s repeats a lane more than twice" % species)
		_check(_holds_are_valid(chart, rows, battle._song_length),
				"%s has an invalid hold" % species)
		_check(_holds_are_clear(chart),
				"%s places a normal note on an active hold lane" % species)

		battle._pattern.clear()
		battle.call("_build_chart_pattern", rows)
		_check(str(chart) == str(battle._pattern),
				"%s lane/hold assignment is not deterministic" % species)

		battle.call("_build_black_pattern", rows)
		var black: Array = battle._black_pattern
		_check(_is_sorted(black), "%s black notes are not sorted" % species)
		_check(_black_notes_are_safe(black, chart, rows,
				battle._song_length, battle.BLACK_NOTE_MIN_GAP),
				"%s has a black-note clearance violation" % species)
		print("%s rows=%d holds=%d black=%d length=%.3fs"
				% [species, rows.size(), _count_holds(chart),
				black.size(), battle._song_length])

	print("species checked: %d" % DuelData.GEM_SLOT_ORDER.size())
	print("assertions: %d" % _checks)
	if _fails.is_empty():
		print("RESULT: OK")
	else:
		for failure in _fails.slice(0, 20):
			print("FAIL: " + failure)
		print("RESULT: %d FAILURE(S)" % _fails.size())
	quit(0 if _fails.is_empty() else 1)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_fails.append(message)


func _is_sorted(chart: Array) -> bool:
	for i in range(1, chart.size()):
		if float(chart[i]["time"]) < float(chart[i - 1]["time"]):
			return false
	return true


func _lane_counts_are_balanced(chart: Array) -> bool:
	var counts := [0, 0, 0, 0]
	for note in chart:
		counts[int(note["lane"])] += 1
	return counts.max() - counts.min() <= 8


func _has_no_triple_lane_repeats(chart: Array) -> bool:
	for i in range(2, chart.size()):
		if int(chart[i]["lane"]) == int(chart[i - 1]["lane"]) \
				and int(chart[i]["lane"]) == int(chart[i - 2]["lane"]):
			return false
	return true


func _holds_are_valid(chart: Array, rows: Array, song_length: float) -> bool:
	for i in chart.size():
		var note: Dictionary = chart[i]
		if not note.has("hold_seconds"):
			continue
		if i < 4:
			return false
		var end_time := float(note["time"]) + float(note["hold_seconds"])
		if end_time > song_length - 2.0:
			return false
		var found_end_marker := false
		for beat_offset in range(1, 4):
			var end_index := i + beat_offset
			if end_index < rows.size() \
					and is_equal_approx(end_time, float(rows[end_index]["time"])):
				found_end_marker = true
				break
		if not found_end_marker:
			return false
	return _count_holds(chart) > 0


func _holds_are_clear(chart: Array) -> bool:
	for hold in chart:
		if not hold.has("hold_seconds"):
			continue
		var start := float(hold["time"])
		var end := start + float(hold["hold_seconds"])
		for note in chart:
			if note == hold:
				continue
			if int(note["lane"]) == int(hold["lane"]) \
					and float(note["time"]) >= start \
					and float(note["time"]) <= end:
				return false
	return true


func _black_notes_are_safe(black: Array, chart: Array, rows: Array,
		song_length: float, minimum_gap: float) -> bool:
	for i in black.size():
		var hazard: Dictionary = black[i]
		var time := float(hazard["time"])
		if time <= 0.0 or time >= song_length - 2.0:
			return false
		if i > 0 and time - float(black[i - 1]["time"]) < minimum_gap:
			return false
		var is_offbeat := false
		for marker in range(rows.size() - 1):
			var midpoint := (float(rows[marker]["time"])
					+ float(rows[marker + 1]["time"])) * 0.5
			if is_equal_approx(time, midpoint):
				is_offbeat = true
				break
		if not is_offbeat:
			return false
		for note in chart:
			if int(note["lane"]) != int(hazard["lane"]):
				continue
			if absf(time - float(note["time"])) <= 0.3:
				return false
			if note.has("hold_seconds") \
					and time >= float(note["time"]) \
					and time <= float(note["time"]) + float(note["hold_seconds"]):
				return false
	return true


func _count_holds(chart: Array) -> int:
	var count := 0
	for note in chart:
		if note.has("hold_seconds"):
			count += 1
	return count
