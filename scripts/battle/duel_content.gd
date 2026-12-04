class_name DuelContent
extends RefCounted

const SONG_BY_SPECIES := {
	"SLIME": "res://audio/Music/Slime.ogg",
	"RAT": "res://audio/Music/Rat.ogg",
	"BAT": "res://audio/Music/Bat.mp3",
	"FLYING_EYE": "res://audio/Music/Flying Eye.mp3",
	"GOBLIN": "res://audio/Music/Goblin.mp3",
	"GHOST": "res://audio/Music/Ghost.mp3",
	"MIMIC": "res://audio/Music/Mimic.mp3",
	"BOSS": "res://audio/Music/Inferno Sonata (BOSS).mp3",
	## Phase 2 of the Lich King encounter: a faster, harder variation of the
	## boss theme with its own beatmap.
	"BOSS_PHASE_2": "res://audio/Music/True Form (Phase 2) - 180 BPM Variation.mp3",
}

const BEATMAP_BY_SPECIES := {
	"SLIME": "res://audio/CSV/Slime-beats.csv",
	"RAT": "res://audio/CSV/Rat-beats.csv",
	"BAT": "res://audio/CSV/Bat-beats.csv",
	"FLYING_EYE": "res://audio/CSV/Flying Eye-beats.csv",
	"GOBLIN": "res://audio/CSV/Goblin-beats.csv",
	"GHOST": "res://audio/CSV/Ghost-beats.csv",
	"MIMIC": "res://audio/CSV/Mimic-beats.csv",
	"BOSS": "res://audio/CSV/Inferno Sonata (BOSS)-beats.csv",
	## Beatmap for the Phase 2 rhythm battle.
	"BOSS_PHASE_2": "res://audio/CSV/True Form (Phase 2) - 180 BPM Variation-beats.csv",
}

const GEM_SLOT_ORDER: Array[String] = [
	"SLIME", "RAT", "BAT", "FLYING_EYE", "GOBLIN", "GHOST", "MIMIC", "BOSS",
]

const GEM_BY_SPECIES := {
	"SLIME": {
		"name": "Slime Gem",
		"path": "res://Assets/Pixel Art Gem Pack - Animated/GEM 1/GEM 1 - LIGHT GREEN - Spritesheet.png",
		"frame_size": Vector2i(18, 30),
	},
	"RAT": {
		"name": "Rat Gem",
		"path": "res://Assets/Pixel Art Gem Pack - Animated/GEM 2/GEM 2 - DARK BLUE - Spritesheet.png",
		"frame_size": Vector2i(23, 27),
	},
	"BAT": {
		"name": "Bat Gem",
		"path": "res://Assets/Pixel Art Gem Pack - Animated/GEM 3/GEM 3 - PURPLE - Spritesheet.png",
		"frame_size": Vector2i(28, 28),
	},
	"FLYING_EYE": {
		"name": "Flying Eye Gem",
		"path": "res://Assets/Pixel Art Gem Pack - Animated/GEM 4/GEM 4 - RED - Spritesheet.png",
		"frame_size": Vector2i(20, 30),
	},
	"GOBLIN": {
		"name": "Goblin Gem",
		"path": "res://Assets/Pixel Art Gem Pack - Animated/GEM 5/GEM 5 - GOLD - Spritesheet.png",
		"frame_size": Vector2i(19, 22),
	},
	"GHOST": {
		"name": "Ghost Gem",
		"path": "res://Assets/Pixel Art Gem Pack - Animated/GEM 6/GEM 6 - TURQUOISE - Spritesheet.png",
		"frame_size": Vector2i(24, 26),
	},
	"MIMIC": {
		"name": "Mimic Gem",
		"path": "res://Assets/Pixel Art Gem Pack - Animated/GEM 7/GEM 7 - LIGHT GREEN - Spritesheet.png",
		"frame_size": Vector2i(21, 25),
	},
	"BOSS": {
		"name": "Lich Gem",
		"path": "res://Assets/Pixel Art Gem Pack - Animated/GEM 8/GEM 8 - LILAC - Spritesheet.png",
		"frame_size": Vector2i(26, 23),
	},
}

const SPARK_FRAMES_DIR := "res://Assets/Pixel Art Gem Pack - Animated/Spark/Sprites/"
const PICKUP_SFX := "res://Assets/Sound/driken5482-retro-coin-4-236671.mp3"
const PICKUP_SFX_VOLUME_DB := -18.0
