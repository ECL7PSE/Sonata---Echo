extends CanvasLayer
## Echo shop overlay, built entirely in code.
##
## Sells relics, not stat boosts: each echo bends one rule of the game. Bought
## echoes go straight into a free slot; a worn echo can be taken off again to
## make room. A CanvasLayer so it draws over the bench panel that opens it.
##
## The layout follows the painted Echoes mockup: a wide navy plate with the
## skull-and-notes banner on its top edge, mirrored magenta scrollwork outside
## the sides, and a two-column list. The serif face is only used for the title,
## item names and buttons; the small rune labels keep the pixel HUD font.

signal closed
signal purchase_succeeded

const GothUI := preload("res://scripts/ui/gothic_ui.gd")
const CanvaUI := preload("res://scripts/ui/canva_ui.gd")

const PANEL_W := 820.0
const PANEL_H := 470.0
const PANEL_DROP := 10.0
const ROW_Y := 154.0
const ROW_STEP := 72.0
const COL_X := [42.0, 420.0]
const BTN_X := [310.0, 688.0]
const TEXT_W := 262.0
const BTN_W := 84.0
const BTN_H := 32.0
const UP_H := 22.0

var _root: Control
var _coins: Label
var _slots: Label
var _bonus: Label
var _rows: Array[Dictionary] = []


func _ready() -> void:
	# Opened by a merchant, or from the Bench's Shop button.
	layer = 33
	visible = false
	_build()
	GameState.coins_changed.connect(_on_changed)
	GameState.echoes_changed.connect(_on_changed)


## Shows the shop and syncs every label to the current GameState.
func open() -> void:
	visible = true
	_refresh()


## Hides the shop and tells whoever opened it.
func close() -> void:
	visible = false
	closed.emit()


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.01, 0.04, 0.86)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)

	var panel := CanvaUI.modal_panel(_root, Vector2(PANEL_W, PANEL_H),
			false, PANEL_DROP)
	# On top of the plate, below the text: the full scrollwork stays visible
	# instead of being clipped behind the panel edge.
	CanvaUI.shop_filigree(panel, Vector2(PANEL_W, PANEL_H), PANEL_DROP)
	CanvaUI.skull_banner(panel, 179.0)

	_add_title(panel)
	_add_header(panel)
	_add_rows(panel)
	_add_close(panel)


func _add_title(panel: Control) -> void:
	var title := CanvaUI.serif_label("Echoes", 52, CanvaUI.TEAL)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.anchor_right = 1.0
	title.offset_top = 58.0
	title.offset_bottom = 132.0
	panel.add_child(title)


func _add_header(panel: Control) -> void:
	_slots = GothUI.label("worn: 0/3", 18, CanvaUI.TEAL)
	_slots.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_slots.offset_left = 72.0
	_slots.offset_right = 330.0
	_slots.offset_top = 64.0
	_slots.offset_bottom = 88.0
	panel.add_child(_slots)

	_coins = GothUI.label("coins: 0", 18, CanvaUI.TEAL)
	_coins.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_coins.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_coins.anchor_left = 1.0
	_coins.anchor_right = 1.0
	_coins.offset_left = -290.0
	_coins.offset_right = -56.0
	_coins.offset_top = 64.0
	_coins.offset_bottom = 88.0
	panel.add_child(_coins)

	_bonus = GothUI.label("", 13, CanvaUI.TEAL_DIM)
	_bonus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bonus.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_bonus.anchor_right = 1.0
	_bonus.offset_top = 420.0
	_bonus.offset_bottom = 442.0
	panel.add_child(_bonus)


func _add_rows(panel: Control) -> void:
	var ids := GameState.ECHOES.keys()
	if ids.is_empty():
		return
	var per_col := int(ceil(float(ids.size()) / 2.0))
	for i in ids.size():
		var col := i / per_col
		var row := i % per_col
		_add_row(panel, str(ids[i]), COL_X[col],
				ROW_Y + float(row) * ROW_STEP, BTN_X[col])


func _add_row(panel: Control, id: String, x: float, y: float,
		button_x: float) -> void:
	var info: Dictionary = GameState.ECHOES[id]

	var name_row := HBoxContainer.new()
	name_row.position = Vector2(x, y)
	name_row.size = Vector2(TEXT_W, 24.0)
	name_row.add_theme_constant_override("separation", 10)
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(name_row)

	var name_label := CanvaUI.serif_label(str(info.name).to_lower(), 20,
			CanvaUI.TEAL)
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_row.add_child(name_label)

	# The price rides beside the name, leaving the area under the button clear.
	var cost := GothUI.label("", 11, Color("#ffd166"))
	cost.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cost.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cost.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_row.add_child(cost)

	var desc := GothUI.label(str(info.desc), 9, CanvaUI.TEAL_DIM)
	desc.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	desc.position = Vector2(x, y + 24.0)
	desc.size = Vector2(TEXT_W, 20.0)
	desc.clip_text = true
	panel.add_child(desc)

	var buy := GothUI.make_button("buy", Vector2(BTN_W, BTN_H), 18)
	CanvaUI.style_serif_button(buy, 18)
	buy.position = Vector2(button_x, y + 6.0)
	buy.size = Vector2(BTN_W, BTN_H)
	buy.pressed.connect(_on_press.bind(id))
	panel.add_child(buy)

	# Upgrades sit under the button once the echo is owned.
	var up := GothUI.make_button("up", Vector2(BTN_W, UP_H), 14)
	CanvaUI.style_serif_button(up, 14)
	up.position = Vector2(button_x, y + BTN_H + 12.0)
	up.size = Vector2(BTN_W, UP_H)
	up.visible = false
	up.pressed.connect(_on_upgrade.bind(id))
	panel.add_child(up)

	_rows.append({"id": id, "name": name_label, "desc": desc, "button": buy,
			"cost": cost, "up": up})


func _add_close(panel: Control) -> void:
	var btn := CanvaUI.plain_close(42.0, close)
	btn.anchor_left = 1.0
	btn.anchor_right = 1.0
	btn.offset_left = -68.0
	btn.offset_right = -26.0
	btn.offset_top = 20.0
	btn.offset_bottom = 62.0
	panel.add_child(btn)


func _on_press(id: String) -> void:
	if GameState.has_echo(id):
		GameState.toggle_echo(id)
	else:
		if GameState.buy_echo(id):
			purchase_succeeded.emit()
	_refresh()


func _on_upgrade(id: String) -> void:
	if GameState.upgrade_echo(id):
		purchase_succeeded.emit()
	_refresh()


func _refresh() -> void:
	if _coins == null:
		return
	_coins.text = "coins: %d" % GameState.coins
	_slots.text = "worn: %d/%d" % [GameState.echoes_equipped.size(),
			GameState.ECHO_SLOTS]
	var bonus := GameState.family_bonus()
	_bonus.text = bonus
	_bonus.visible = not bonus.is_empty()

	for row in _rows:
		var id: String = row.id
		var own: bool = GameState.has_echo(id)
		var worn: bool = GameState.echo_on(id)
		var full: bool = GameState.echoes_equipped.size() >= GameState.ECHO_SLOTS
		var button: Button = row.button
		var name_label: Label = row.name
		var desc: Label = row.desc
		var cost_label: Label = row.cost
		var up: Button = row.up
		var level: int = GameState.echo_level(id)

		name_label.text = str(GameState.ECHOES[id].name).to_lower() \
				+ ("" if level == 0 else " +%d" % level)
		name_label.add_theme_color_override("font_color",
				CanvaUI.TEAL if worn else CanvaUI.TEAL_DIM)
		desc.text = GameState.echo_desc(id)
		button.disabled = false

		if not own:
			var price := GameState.echo_cost(id)
			button.text = "buy"
			button.disabled = GameState.coins < price
			cost_label.text = "%d coins" % price
			cost_label.visible = true
			up.visible = false
		else:
			cost_label.visible = false
			up.visible = true
			if worn:
				button.text = "unequip"
			elif full:
				button.text = "full"
				button.disabled = true
			else:
				button.text = "equip"

			var up_cost := GameState.echo_upgrade_cost(id)
			up.disabled = false
			if up_cost <= 0:
				up.text = "max"
				up.disabled = true
			else:
				up.text = "up %d" % up_cost
				up.disabled = GameState.coins < up_cost


func _on_changed(_value = null) -> void:
	if not is_inside_tree():
		return
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("ui_cancel"):
		return
	close()
	get_viewport().set_input_as_handled()
