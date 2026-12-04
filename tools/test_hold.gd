extends SceneTree

## Headless probe for hold completion, cross-lane taps, and early release.

const BATTLE_PATH := "res://scripts/battle/battle.gd"

var _fails: Array[String] = []
var b: Node


class MockEnemy extends Node:
	var species := "slime"
	var health := 100


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	b = load(BATTLE_PATH).new()
	root.add_child(b)
	b._build()
	var enemy := MockEnemy.new()
	root.add_child(enemy)
	b._enemy = enemy
	b._beat_sec = 0.6
	b._active = true

	# A hold on F remains active while a simultaneous G note is tapped.
	b._pattern = [
		{"time": 1.0, "lane": 0, "hold_seconds": 1.2},
		{"time": 1.6, "lane": 1},
	]
	b._judged = [false, false]
	b._build_notes()
	b._chart_time = 0.9
	b._try_hit(0, KEY_F)
	_check(b._hold_note == -1, "input during the countdown must be ignored")
	_check(not b._judged[0], "the first note must not be judged during the countdown")

	b._song_started = true
	b._try_hit(0, KEY_F)
	_check(b._hold_note == -1, "the first note cannot be hit before reaching its time")
	_check(not b._judged[0], "an early first-note press must remain unjudged")

	b._chart_time = 1.0 + b.CHART_SYNC_OFFSET
	b._try_hit(0, KEY_F)
	_check(b._hold_note == 0, "pressing the head must start its hold")
	_check(b._judged[0], "the hold head must be judged on press")

	b._chart_time = 1.6 + b.CHART_SYNC_OFFSET
	b._try_hit(1, KEY_G)
	_check(b._hold_note == 0, "a cross-lane tap must not cancel the active hold")
	_check(b._judged[1], "the cross-lane note should still be hittable")

	b._chart_time = 2.2
	b._complete_hold()
	_check(b._hold_note == -1, "a completed hold must clear its active state")
	_check(b._combo == 2, "the hold and cross-lane tap must both advance combo")

	# Releasing too early marks the hold broken, misses, and resets combo.
	b._pattern = [{"time": 3.0, "lane": 0, "hold_seconds": 1.2}]
	b._judged = [false]
	b._build_notes()
	b._chart_time = 3.0 + b.CHART_SYNC_OFFSET
	b._try_hit(0, KEY_F)
	b._break_hold()
	_check(b._hold_note == -1, "an early release must clear the hold")
	_check(bool(b._pattern[0].get("broken", false)), "an early release must mark it broken")
	_check(b._combo == 0, "an early release must break combo")

	# Ignoring the head is a miss for the complete hold, not a lingering hold.
	b._pattern = [{"time": 4.0, "lane": 2, "hold_seconds": 1.8}]
	b._judged = [false]
	b._build_notes()
	b._combo = 3
	b._chart_time = 4.0 + b.GOOD_WINDOW + 0.01 + b.CHART_SYNC_OFFSET
	b._tick_missed_notes()
	_check(b._judged[0], "an unpressed hold must be judged missed")
	_check(b._combo == 0, "missing a hold must break combo")
	_check(bool(b._pattern[0].get("broken", false)), "a missed hold must show broken")
	b._active = false
	await create_timer(0.5).timeout
	b.free()
	enemy.free()

	if _fails.is_empty():
		print("RESULT: OK")
	else:
		for failure in _fails:
			print("FAIL: " + failure)
		print("RESULT: FAIL")
	quit(0 if _fails.is_empty() else 1)


func _check(ok: bool, message: String) -> void:
	if not ok:
		_fails.append(message)
