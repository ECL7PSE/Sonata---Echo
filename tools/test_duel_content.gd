extends SceneTree
## Verifies every requested duel has a song, beatmap, and unique gem asset.

const DuelData := preload("res://scripts/battle/duel_content.gd")

var _fails: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if DuelData.SONG_BY_SPECIES.size() != DuelData.GEM_SLOT_ORDER.size():
		_fails.append("song mapping does not cover the eight gem slots")
	if DuelData.BEATMAP_BY_SPECIES.size() != DuelData.GEM_SLOT_ORDER.size():
		_fails.append("beatmap mapping does not cover the eight gem slots")
	if DuelData.GEM_BY_SPECIES.size() != DuelData.GEM_SLOT_ORDER.size():
		_fails.append("gem mapping does not cover the eight slots")

	var gem_paths: Array[String] = []
	for species in DuelData.GEM_SLOT_ORDER:
		if not DuelData.SONG_BY_SPECIES.has(species):
			_fails.append("%s has no song mapping" % species)
			continue
		if not DuelData.BEATMAP_BY_SPECIES.has(species):
			_fails.append("%s has no beatmap mapping" % species)
			continue
		if not DuelData.GEM_BY_SPECIES.has(species):
			_fails.append("%s has no gem mapping" % species)
			continue

		var song_path: String = DuelData.SONG_BY_SPECIES[species]
		var stream := load(song_path) as AudioStream
		if stream == null or stream.get_length() <= 0.0:
			_fails.append("%s song is missing or has no length: %s"
					% [species, song_path])
			continue

		var beatmap_path: String = DuelData.BEATMAP_BY_SPECIES[species]
		var file := FileAccess.open(beatmap_path, FileAccess.READ)
		if file == null:
			_fails.append("%s beatmap could not be opened: %s"
					% [species, beatmap_path])
			continue
		var header := file.get_csv_line()
		var seconds_column := header.find("seconds")
		if seconds_column < 0:
			_fails.append("%s beatmap has no seconds column" % species)
			continue
		var row_count := 0
		while not file.eof_reached():
			var row := file.get_csv_line()
			if row.size() <= seconds_column or not row[seconds_column].is_valid_float():
				continue
			row_count += 1
		if row_count == 0:
			_fails.append("%s beatmap has no valid note rows" % species)

		var gem: Dictionary = DuelData.GEM_BY_SPECIES[species]
		var gem_path := str(gem.get("path", ""))
		if not ResourceLoader.exists(gem_path):
			_fails.append("%s gem sheet is missing: %s" % [species, gem_path])
		if gem_path in gem_paths:
			_fails.append("%s shares a gem sheet" % species)
		gem_paths.append(gem_path)
		print("%s rows=%d song_length=%.3fs gem=%s"
				% [species, row_count, stream.get_length(), gem_path])

	if _fails.is_empty():
		print("RESULT: OK - all eight species have unique duel assets")
		quit(0)
		return
	for failure in _fails:
		print("FAIL: " + failure)
	print("RESULT: %d problem(s)" % _fails.size())
	quit(1)
