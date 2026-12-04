extends CanvasLayer
## The coin counter. Hearts live in health_ui.gd.
##
## Shares the Health UI's CanvasLayer idea: a separate canvas, so the dungeon
## ambient and the torch lights never touch it.
##
## The hotbar was removed entirely - no slots, no panel, no toggle. Nothing in
## the game puts anything in an inventory yet, so it was four empty boxes
## covering the bottom of the screen.

const COIN_ICON := preload("res://Assets/UI/pixel_ui/icons/coin.png")

## LAYOUT. Every position and size is here, so the HUD can be nudged without
## hunting through node paths.
##
## --- hearts (health_ui.gd owns these; the coin row is positioned under them)
const HEARTS_ORIGIN := Vector2(12, 10)
const HEART_SIZE := 16 * 3        # 16px source at 3x
const HEART_COUNT := 5
const COIN_SEPARATION := 14
## 16x16 coin at 2x = 32px. It was previously drawn from the 80px G001 spin
## sheet, which rendered ~150px on screen and ran over everything.
const COIN_SCALE := 2
const COUNT_FONT_SIZE := 18

var coin_icon: TextureRect
var coin_count: Label
var reward_toast: Label


## The coin row: a 16px icon at 2x with the count to its RIGHT, pinned in the
## top-right corner of the screen. Built here rather than authored in the scene so the
## layout constants above are the single source of truth.
func _build_coin_row() -> void:
	var row := HBoxContainer.new()
	row.name = "CoinRow"
	row.add_theme_constant_override("separation", COIN_SEPARATION)
	row.z_index = 1
	add_child(row)

	coin_icon = TextureRect.new()
	coin_icon.name = "CoinIcon"
	coin_icon.texture = COIN_ICON
	coin_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	coin_icon.custom_minimum_size = Vector2(
			COIN_ICON.get_width() * COIN_SCALE,
			COIN_ICON.get_height() * COIN_SCALE)
	# Drawn at the size the container allocates - stretching the texture instead
	# of scaling the node, so it cannot overpaint the count beside it.
	coin_icon.stretch_mode = TextureRect.STRETCH_SCALE
	coin_icon.pivot_offset = Vector2(
			COIN_ICON.get_width() * COIN_SCALE,
			COIN_ICON.get_height() * COIN_SCALE) * 0.5
	row.add_child(coin_icon)

	coin_count = Label.new()
	coin_count.name = "CoinCount"
	coin_count.text = "0"
	coin_count.add_theme_font_size_override("font_size", COUNT_FONT_SIZE)
	# Vertically centred on the coin rather than baseline-aligned to it.
	coin_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	coin_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	coin_count.custom_minimum_size = Vector2(44, 0)
	coin_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(coin_count)

	# Pinned to the top-right corner, clear of the hearts on the left.
	var w := coin_icon.custom_minimum_size.x + COIN_SEPARATION + coin_count.custom_minimum_size.x
	row.anchor_left = 1.0
	row.anchor_right = 1.0
	row.offset_right = -16
	row.offset_left = -16 - w
	row.offset_top = 12
	row.offset_bottom = 12 + coin_icon.custom_minimum_size.y

	reward_toast = Label.new()
	reward_toast.name = "RewardToast"
	reward_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reward_toast.add_theme_font_size_override("font_size", 22)
	reward_toast.add_theme_color_override("font_color", Color("#ffd166"))
	reward_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	reward_toast.add_theme_constant_override("outline_size", 4)
	reward_toast.anchor_left = 0.5
	reward_toast.anchor_right = 0.5
	reward_toast.offset_left = -180
	reward_toast.offset_right = 180
	reward_toast.offset_top = 72
	reward_toast.offset_bottom = 108
	reward_toast.visible = false
	add_child(reward_toast)


func _ready() -> void:
	layer = 10
	_build_coin_row()

	# Autoloads are resolved through the tree rather than as bare identifiers, so
	# this script still compiles under --script where autoloads are not set up.
	var tree := get_tree()
	if tree == null:
		return
	var state := tree.root.get_node_or_null("GameState")
	if state != null and not state.coins_changed.is_connected(_on_coins_changed):
		state.coins_changed.connect(_on_coins_changed)
		_on_coins_changed(state.coins)
	if state != null and not state.reward_toast_requested.is_connected(
			_on_reward_toast_requested):
		state.reward_toast_requested.connect(_on_reward_toast_requested)
	# The Inventory autoload is left in place for future use, but nothing here
	# listens to it any more: with no slots there is nothing to refresh.


func _on_coins_changed(current: int) -> void:
	coin_count.text = str(current)
	# Hide the row entirely at zero. A lone "0" under the hearts read as a stray
	# piece of UI rather than a coin count, and there is nothing to report until
	# the first coin is actually picked up.
	var row := coin_count.get_parent() as Control
	if row != null:
		row.visible = current > 0
	if current > 0:
		_pop()


func _on_reward_toast_requested(text: String) -> void:
	reward_toast.text = text
	reward_toast.modulate.a = 1.0
	reward_toast.visible = true
	var tween := reward_toast.create_tween()
	tween.tween_interval(1.7)
	tween.tween_property(reward_toast, "modulate:a", 0.0, 0.5)
	tween.tween_callback(func() -> void: reward_toast.visible = false)


## A short scale punch so a pickup reads as an event.
func _pop() -> void:
	var tween := coin_icon.create_tween()
	tween.tween_property(coin_icon, "scale", Vector2.ONE * 1.2, 0.09)
	tween.tween_property(coin_icon, "scale", Vector2.ONE, 0.11)


func _unused() -> void:
	pass


# ---------------------------------------------------------------- inventory
## The panel the chest button opens. Nothing in the game fills an item slot yet,
## so it reports what does exist: coins and the echoes bought at the bench.

const PANEL_SIZE := Vector2(460.0, 340.0)
const PIXEL_FONT := preload("res://Assets/UI/pixel_ui/font/pixel_ui_font.fnt")

var _panel: Panel
var _body: Label
var _open := false


func is_open() -> bool:
	return _open


func toggle() -> void:
	if _open:
		close()
	else:
		open()


func open() -> void:
	if _panel == null:
		_build_panel()
	_refresh_panel()
	_panel.visible = true
	_open = true
	# The world stops behind the panel, exactly like the pause menu, so the
	# player cannot be walked around while reading it.
	get_tree().paused = true


func close() -> void:
	if _panel != null:
		_panel.visible = false
	if not _open:
		return
	_open = false
	get_tree().paused = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _open:
		close()


func _build_panel() -> void:
	_panel = Panel.new()
	_panel.name = "ItemsPanel"
	_panel.process_mode = Node.PROCESS_MODE_ALWAYS
	_panel.size = PANEL_SIZE
	_panel.position = (get_viewport().get_visible_rect().size - PANEL_SIZE) * 0.5
	var box := StyleBoxFlat.new()
	box.bg_color = Color("#131a2c")
	box.border_color = Color("#4fead1")
	box.set_border_width_all(2)
	_panel.add_theme_stylebox_override("panel", box)
	add_child(_panel)

	var title := Label.new()
	title.text = "INVENTORY"
	title.add_theme_font_override("font", PIXEL_FONT)
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color("#f2eef7"))
	title.position = Vector2(28.0, 22.0)
	_panel.add_child(title)

	var x := Button.new()
	x.text = "X"
	x.add_theme_font_override("font", PIXEL_FONT)
	x.add_theme_font_size_override("font_size", 20)
	x.position = PANEL_SIZE - Vector2(60.0, 48.0)
	x.size = Vector2(44.0, 40.0)
	x.pressed.connect(close)
	_panel.add_child(x)

	_body = Label.new()
	_body.add_theme_font_override("font", PIXEL_FONT)
	_body.add_theme_font_size_override("font_size", 16)
	_body.add_theme_color_override("font_color", Color("#cfd8dc"))
	_body.position = Vector2(28.0, 74.0)
	_body.size = PANEL_SIZE - Vector2(56.0, 96.0)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_panel.add_child(_body)


func _refresh_panel() -> void:
	var tree := get_tree()
	var state := tree.root.get_node_or_null("GameState") if tree != null else null
	var coins := 0
	var worn: Array = []
	var owned: Array = []
	var echo_names := {}
	if state != null:
		coins = int(state.coins)
		worn = state.echoes_equipped
		owned = state.echoes_owned
		var map: Dictionary = state.get_script().get_script_constant_map()
		echo_names = map.get("ECHOES", {})
	var lines: Array[String] = []
	lines.append("COINS   %d" % coins)
	lines.append("")
	lines.append("WORTH WEARING")
	if worn.is_empty():
		lines.append("  nothing yet")
	else:
		for id in worn:
			lines.append("  " + _echo_line(str(id), echo_names, state))
	lines.append("")
	lines.append("BOUGHT")
	var spare: Array = []
	for id in owned:
		if not worn.has(id):
			spare.append(id)
	if spare.is_empty():
		lines.append("  nothing spare")
	else:
		for id in spare:
			lines.append("  " + _echo_line(str(id), echo_names, state))
	lines.append("")
	lines.append("ITEM SLOTS   nothing found yet")
	_body.text = "\n".join(lines)


func _echo_line(id: String, echo_names: Dictionary, state: Node) -> String:
	var info: Dictionary = echo_names.get(id, {})
	var label := str(info.get("name", id.to_upper()))
	var level := 0
	if state != null:
		level = int(state.call("echo_level", id))
	return "%s   lv %d" % [label, level]