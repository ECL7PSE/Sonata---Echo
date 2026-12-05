extends CanvasLayer
## Explorer's ledger: one overlay, two pages.
##
## MAP is the maroon sheet the dungeon builder's room table is drawn onto;
## ECHOES is what you own and are wearing. Tab opens it anywhere in the run, Q
## and E turn the page. SaveManager owns the single instance so the bench and
## the keyboard open the same one. The navy plate, skull banner, serif title
## and corner flourishes are the same Canva skin the pause, shop and bench use.

signal closed

const GothUI := preload("res://scripts/ui/gothic_ui.gd")
const CanvaUI := preload("res://scripts/ui/canva_ui.gd")
const EchoIcon := preload("res://scripts/ui/echo_icon.gd")
const BUILDER_PATH := "res://scripts/world/dungeon_builder.gd"
const DuelData := preload("res://scripts/battle/duel_content.gd")
const CORNER_PATH := "res://Assets/UI/start_screen/corner.png"

const PAGE_MAP := 0
const PAGE_ECHOES := 1

## Portrait ledger, sized to the Canva mockup: a tall navy plate with the map
## sheet under the title and the page keys along the bottom edge.
const PANEL_W := 520.0
const PANEL_H := 588.0
const SHEET_X := 60.0
const SHEET_Y := 120.0
const SHEET_W := 400.0
const SHEET_H := 372.0
## Ink margin inside the sheet.
const MAP_PAD := 18.0
const CORNER_W := 74.0
## Content column for the ECHOES page.
const CONTENT_X := 30.0
const CONTENT_W := 440.0
const ECHO_CELL_W := 208.0
const ECHO_CELL_H := 92.0
const ECHO_GAP_X := 12.0
const ECHO_STEP_Y := 100.0

# --- sheet palette: maroon ink on a dark rose wash
const SHEET_TOP := Color("#2b0f20")
const SHEET_BOTTOM := Color("#15070f")
const SHEET_LINE := Color("#652545")
const INK := Color("#a33a68")
const INK_SOFT := Color("#4e1d33")
const ROOM_INK := Color("#2a0d1f")
const LINK_INK := Color("#5a2040")
const ROOM_LABEL := Color("#c77a9e")

var _panel: Panel
var _title: Label
var _map_page: Control
var _echo_page: Control
var _board: Control
var _sheet: Panel
var _echoes_box: Control
var _worn_box: Control
var _gem_sockets_box: Control
var _echo_scroll: ScrollContainer
var _legend: Label
var _legend2: Label
var _worn: Label
var _coins: Label
var _page := PAGE_MAP
var _i_paused := false
## Map fit: parchment pixels per dungeon cell, and where cell (0,0) landed.
var _k := 1.0
var _base := Vector2.ZERO
var _origin := Vector2.ZERO
var _world_scale := 1.0


func _ready() -> void:
	layer = 34
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not InputMap.has_action("map"):
		InputMap.add_action("map")
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_TAB
		InputMap.action_add_event("map", ev)
	_build()
	var state := _game_state()
	if state != null:
		state.connect("echoes_changed", Callable(self, "_on_state_changed"))
		state.connect("coins_changed", Callable(self, "_on_state_changed"))
		state.connect("gems_changed", Callable(self, "_on_state_changed"))


func open(pause := false) -> void:
	_build()
	_refresh()
	visible = true
	if pause and not get_tree().paused:
		get_tree().paused = true
		_i_paused = true


func close() -> void:
	visible = false
	if _i_paused:
		get_tree().paused = false
		_i_paused = false
	closed.emit()


func toggle() -> void:
	if visible:
		close()
	else:
		open(true)


## Q/E turn the page, wrapping.
func turn(step: int) -> void:
	_page = wrapi(_page + step, 0, 2)
	_refresh()


func _build() -> void:
	if _panel != null:
		return
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.01, 0.04, 0.86)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)

	# Portrait navy ledger with the single maroon rule across its top, exactly
	# the Canva plate the pause and shop screens wear.
	_panel = CanvaUI.modal_panel(root, Vector2(PANEL_W, PANEL_H))

	# The hairline pokes out past the plate at both ends, as in the mockup.
	for d in [-1.0, 1.0]:
		var overhang := ColorRect.new()
		overhang.color = CanvaUI.MAROON
		overhang.position = Vector2(-14.0 if d < 0.0 else PANEL_W, 0.0)
		overhang.size = Vector2(14.0, 2.0)
		overhang.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_panel.add_child(overhang)

	# Skull-and-notes banner on the top edge, sized to sit beside the title
	# rather than dominate it.
	CanvaUI.skull_banner(_panel, 230.0, -28.0)

	_title = CanvaUI.serif_label("Map", 40, CanvaUI.TEAL)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.anchor_right = 1.0
	_title.offset_top = 52
	_title.offset_bottom = 96
	_panel.add_child(_title)

	_coins = GothUI.label("coins: 0", 16, CanvaUI.TEAL)
	_coins.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_coins.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_coins.anchor_left = 1.0
	_coins.anchor_right = 1.0
	_coins.offset_left = -240
	_coins.offset_right = -30
	_coins.offset_top = 34
	_coins.offset_bottom = 62
	_panel.add_child(_coins)

	_build_map_page()
	_build_echo_page()
	_build_tabs()


func _build_map_page() -> void:
	_map_page = Control.new()
	_map_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_map_page)

	# A fixed maroon sheet. The room table is fitted inside it instead of the
	# sheet hugging the table, so the corner flourishes always land on the same
	# four points and the bottom strip stays free for the legend.
	_sheet = Panel.new()
	var sheet_style := StyleBoxFlat.new()
	sheet_style.bg_color = SHEET_BOTTOM
	sheet_style.border_color = SHEET_LINE
	sheet_style.set_border_width_all(1)
	sheet_style.set_corner_radius_all(0)
	sheet_style.anti_aliasing = false
	_sheet.add_theme_stylebox_override("panel", sheet_style)
	_sheet.position = Vector2(SHEET_X, SHEET_Y)
	_sheet.size = Vector2(SHEET_W, SHEET_H)
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_page.add_child(_sheet)

	# A rose wash, lighter at the top, over the sheet fill.
	var wash := TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, SHEET_TOP)
	grad.set_color(1, SHEET_BOTTOM)
	var grad_tex := GradientTexture2D.new()
	grad_tex.gradient = grad
	grad_tex.fill_from = Vector2(0.0, 0.0)
	grad_tex.fill_to = Vector2(0.0, 1.0)
	grad_tex.width = 8
	grad_tex.height = 64
	wash.texture = grad_tex
	wash.position = Vector2(SHEET_X + 1.0, SHEET_Y + 1.0)
	wash.size = Vector2(SHEET_W - 2.0, SHEET_H - 2.0)
	wash.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wash.stretch_mode = TextureRect.STRETCH_SCALE
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_page.add_child(wash)

	# The same flourish as the title screen, mirrored onto all four corners.
	if ResourceLoader.exists(CORNER_PATH):
		var corner_src := load(CORNER_PATH) as Texture2D
		if corner_src != null:
			var corner_tex := CanvaUI.crop(corner_src)
			for c in [[0.0, 0.0], [1.0, 0.0], [0.0, 1.0], [1.0, 1.0]]:
				_map_page.add_child(_sheet_corner(corner_tex, c[0], c[1]))

	_board = Control.new()
	_board.position = Vector2(SHEET_X, SHEET_Y)
	_board.size = Vector2(SHEET_W, SHEET_H)
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_page.add_child(_board)

	# The legend sits as a caption under the sheet, clear of the corner vines.
	var legend_y := SHEET_Y + SHEET_H + 4.0
	_legend = GothUI.label("outline = unexplored    filled = explored    X = the way down", 11, ROOM_LABEL)
	_legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_legend.position = Vector2(0.0, legend_y)
	_legend.size = Vector2(PANEL_W, 16.0)
	_legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_page.add_child(_legend)

	_legend2 = GothUI.label("gold = chest    red = boss", 11, ROOM_LABEL)
	_legend2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_legend2.position = Vector2(0.0, legend_y + 16.0)
	_legend2.size = Vector2(PANEL_W, 16.0)
	_legend2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_page.add_child(_legend2)


## Places one corner flourish so its L-bend sits just outside a sheet corner
## and its arms run along the outside of the two edges.
func _sheet_corner(tex: Texture2D, ax: float, ay: float) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.flip_h = ax == 1.0
	t.flip_v = ay == 1.0
	var s := CanvaUI.fit(tex, CORNER_W)
	var inset := 4.0
	t.position = Vector2(
		SHEET_X - inset if ax == 0.0 else SHEET_X + SHEET_W + inset - s.x,
		SHEET_Y - inset if ay == 0.0 else SHEET_Y + SHEET_H + inset - s.y)
	t.size = s
	return t


func _build_echo_page() -> void:
	_echo_page = Control.new()
	_echo_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_echo_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_echo_page.visible = false
	_panel.add_child(_echo_page)

	_worn = GothUI.label("WORN 0/3", 16, GothUI.DIM)
	_worn.position = Vector2(CONTENT_X, 104)
	_worn.size = Vector2(CONTENT_W, 24)
	_echo_page.add_child(_worn)

	_worn_box = Control.new()
	_worn_box.position = Vector2(CONTENT_X, 132)
	_worn_box.size = Vector2(CONTENT_W, 80)
	_worn_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_echo_page.add_child(_worn_box)

	_gem_sockets_box = Control.new()
	_gem_sockets_box.position = Vector2(CONTENT_X, 224)
	_gem_sockets_box.size = Vector2(CONTENT_W, 76)
	_gem_sockets_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_echo_page.add_child(_gem_sockets_box)

	_echo_scroll = ScrollContainer.new()
	_echo_scroll.position = Vector2(CONTENT_X, 320)
	_echo_scroll.size = Vector2(CONTENT_W, 176)
	_echo_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_echo_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_echo_page.add_child(_echo_scroll)

	_echoes_box = Control.new()
	_echoes_box.custom_minimum_size = Vector2(CONTENT_W, 176)
	_echoes_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_echo_scroll.add_child(_echoes_box)


## Q and E sit in the bottom corners as maroon keys, the way the mockup shows
## them. Their letters are the serif face, like every other heading.
func _build_tabs() -> void:
	var key_y := PANEL_H - 60.0
	_page_key("Q", Vector2(30.0, key_y), -1)
	_page_key("E", Vector2(PANEL_W - 30.0 - 46.0, key_y), 1)


func _page_key(letter: String, pos: Vector2, step: int) -> void:
	var b := Button.new()
	b.text = letter
	b.position = pos
	b.size = Vector2(46.0, 38.0)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed"]:
		var s := StyleBoxFlat.new()
		s.bg_color = Color("#3a1226") if state == "normal" else Color("#4e1d33")
		s.border_color = CanvaUI.MAROON
		s.set_border_width_all(2)
		s.set_corner_radius_all(4)
		s.anti_aliasing = false
		b.add_theme_stylebox_override(state, s)
	b.add_theme_font_override("font", CanvaUI.serif_font())
	b.add_theme_font_size_override("font_size", 22)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, CanvaUI.TEAL)
	b.pressed.connect(turn.bind(step))
	_panel.add_child(b)


func _refresh() -> void:
	_title.text = "Map" if _page == PAGE_MAP else "Echoes"
	var state := _game_state()
	if state != null and _coins != null:
		_coins.text = "coins: %d" % int(state.get("coins"))
	_map_page.visible = _page == PAGE_MAP
	_echo_page.visible = _page == PAGE_ECHOES
	if _page == PAGE_MAP:
		_refresh_map()
	else:
		_refresh_echoes()


## Rebuilds the sheet from GameState.explored and the live player.
##
## Maroon ink on a rose wash: the whole dungeon is outlined, the rooms you have
## walked into are filled and named, and it is fitted to the fixed sheet rather
## than sitting in one corner of it.
func _refresh_map() -> void:
	for c in _board.get_children():
		c.queue_free()
	var script = load(BUILDER_PATH)
	if script == null:
		return
	var builder = script.new()
	var rooms: Dictionary = builder.ROOMS
	# Through /root so this script compiles in --script tools too.
	var state := _game_state()
	var explored: Array = state.get("explored") if state != null else []
	var boss_rooms: Array = state.get("boss_rooms") if state != null else []
	var bell: bool = bool(state.call("echo_on", "grave_bell")) if state != null else false
	var bell_level: int = int(state.call("echo_level", "grave_bell")) if state != null else 0

	# Fit the dungeon's footprint to the fixed sheet and centre it on both axes,
	# so the ink margin reads the same on every side.
	var bounds := Rect2i()
	var names: Array = rooms.keys()
	for i in names.size():
		var r: Rect2i = rooms[names[i]]
		bounds = r if i == 0 else bounds.merge(r)
	var area := Vector2(SHEET_W - MAP_PAD * 2.0, SHEET_H - MAP_PAD * 2.0)
	_k = minf(area.x / maxf(1.0, float(bounds.size.x)),
		area.y / maxf(1.0, float(bounds.size.y)))
	_base = Vector2(bounds.position)
	var drawn := Vector2(bounds.size) * _k
	_origin = Vector2(MAP_PAD, MAP_PAD) + Vector2(
		(area.x - drawn.x) * 0.5, (area.y - drawn.y) * 0.5)
	_world_scale = float(builder.GRID) * float(builder.SCALE)

	# Hallways first, so the rooms ink over their ends.
	for i in names.size():
		for j in range(i + 1, names.size()):
			_link(rooms[names[i]], rooms[names[j]], LINK_INK)

	for room_name in names:
		var r: Rect2i = rooms[room_name]
		var box := Rect2(_pt(r.position), Vector2(r.size) * _k)
		var seen: bool = room_name in explored
		if seen:
			_rect(box, ROOM_INK)
		_outline(box, INK if seen else INK_SOFT, 1.5 if seen else 1.0)
		# The boss is marked before the fight, not remembered after it.
		if room_name in boss_rooms:
			_marker(_ptf(Vector2(r.position) + Vector2(r.size) * 0.5),
				GothUI.CRIMSON, 9.0)
		# Grave Bell at +1 reads every room, walked or not.
		if not seen and not (bell and bell_level > 0):
			continue
		if seen and box.size.x >= 90.0 and box.size.y >= 34.0:
			_label(room_name.replace("_", " ").to_upper(), box.grow(-4.0), ROOM_LABEL, 14)
		if room_name == "bone_hall":
			_label("X", Rect2(box.position + Vector2(0, 1), Vector2(box.size.x, 16.0)),
				GothUI.CRIMSON, 13)
		if bell:
			_label(str(_enemies_left(room_name)),
				Rect2(box.position + Vector2(0, box.size.y - 15.0), Vector2(box.size.x, 15.0)),
				INK if seen else INK_SOFT, 10)

	# Grave Bell at +2 adds a running tally of everything still standing.
	_legend.text = "outline = unexplored    filled = explored    X = the way down"
	if bell and bell_level > 1:
		var total := 0
		for room_name in names:
			total += _enemies_left(room_name)
		_legend2.text = "gold = chest    red = boss    enemies left: %d" % total
	else:
		_legend2.text = "gold = chest    red = boss"

	# A gold dot on every chest that is still waiting to be opened. This is the
	# map paying off: the loot is where the dot is.
	for chest in _live_chests():
		if not bool(chest.get("opened")):
			_dot(_to_board(chest.global_position), Color("#d4af37"))

	var start: Variant = _player_start()
	if start != null:
		_marker(_to_board(Vector2(start)), Color("#b8860b"))

	var player := _find_player()
	if player != null:
		_marker(_to_board(player.global_position), Color("#1a9fb2"), 8.0)

	builder.free()


## World pixels to parchment pixels.
func _to_board(world: Vector2) -> Vector2:
	if _world_scale <= 0.0:
		return Vector2.ZERO
	return _ptf(world / _world_scale)


func _pt(cell: Vector2i) -> Vector2:
	return _ptf(Vector2(cell))


func _ptf(cell: Vector2) -> Vector2:
	return _origin + (cell - _base) * _k


## A thin ink outline, so rooms read as drawn boxes rather than fills.
func _outline(box: Rect2, color: Color, weight: float) -> void:
	_rect(Rect2(box.position, Vector2(box.size.x, weight)), color)
	_rect(Rect2(box.position + Vector2(0, box.size.y - weight), Vector2(box.size.x, weight)), color)
	_rect(Rect2(box.position, Vector2(weight, box.size.y)), color)
	_rect(Rect2(box.position + Vector2(box.size.x - weight, 0), Vector2(weight, box.size.y)), color)


## Straight hallway between two rooms, drawn only where their footprints line up.
func _link(a: Rect2i, b: Rect2i, color: Color) -> void:
	var oy := mini(a.end.y, b.end.y) - maxi(a.position.y, b.position.y)
	var ox := mini(a.end.x, b.end.x) - maxi(a.position.x, b.position.x)
	if oy >= 2:
		var x0 := mini(a.end.x, b.end.x)
		var x1 := maxi(a.position.x, b.position.x)
		if x1 > x0 and x1 - x0 <= 9:
			var y := float(maxi(a.position.y, b.position.y)) + float(oy) * 0.5
			_rect(Rect2(_ptf(Vector2(x0, y - 0.9)), Vector2(float(x1 - x0), 1.8) * _k), color)
	if ox >= 2:
		var y0 := mini(a.end.y, b.end.y)
		var y1 := maxi(a.position.y, b.position.y)
		if y1 > y0 and y1 - y0 <= 9:
			var x := float(maxi(a.position.x, b.position.x)) + float(ox) * 0.5
			_rect(Rect2(_ptf(Vector2(x - 0.9, y0)), Vector2(1.8, float(y1 - y0)) * _k), color)



## The three worn slots, then only the echoes you actually own. Empty until you
## buy one - this is your bag, not the shop's shelf.
func _refresh_echoes() -> void:
	for c in _echoes_box.get_children():
		c.queue_free()
	for c in _worn_box.get_children():
		c.queue_free()
	var state := _game_state()
	if state == null:
		return
	var echoes: Dictionary = state.get("ECHOES")
	var owned: Array = state.get("echoes_owned")
	var worn: Array = state.get("echoes_equipped")
	var slots: int = int(state.get("ECHO_SLOTS"))
	_worn.text = "WORN %d/%d" % [worn.size(), slots]
	# A complete family says what it does for you.
	var bonus := str(state.call("family_bonus"))
	if not bonus.is_empty():
		_worn.text += "    " + bonus
	_refresh_gem_sockets()

	# Slots across the top.
	var slot_w := 76.0
	var gap := 14.0
	var total := slots * slot_w + (slots - 1) * gap
	var sx := (CONTENT_W - total) * 0.5
	for i in slots:
		var box := Rect2(Vector2(sx + float(i) * (slot_w + gap), 0.0), Vector2(slot_w, slot_w))
		_plate_into(_worn_box, box, Color("#2a1020"), SHEET_LINE)
		if i < worn.size():
			var icon := EchoIcon.new(str(worn[i]))
			icon.position = box.position + Vector2((slot_w - 48.0) * 0.5, 6)
			icon.size = Vector2(48, 48)
			_worn_box.add_child(icon)
			var tag := GothUI.label(str(echoes.get(worn[i], {}).get("name", "")), 10, GothUI.CYAN)
			tag.position = box.position + Vector2(0, 56)
			tag.size = Vector2(slot_w, 16)
			tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_worn_box.add_child(tag)

	# Nothing bought yet: say so instead of showing a catalogue.
	if owned.is_empty():
		var empty := GothUI.label("EMPTY", 20, GothUI.DIM)
		empty.position = Vector2(0, 8)
		empty.size = Vector2(CONTENT_W, 28)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_echoes_box.add_child(empty)
		_echoes_box.custom_minimum_size = Vector2(CONTENT_W, 176)
		return

	# What you own, two columns.
	var top := 0.0
	var rows := int(ceil(float(owned.size()) / 2.0))
	_echoes_box.custom_minimum_size = Vector2(CONTENT_W, maxf(176.0,
			top + float(rows) * ECHO_STEP_Y))
	for i in owned.size():
		var id := str(owned[i])
		var col := i % 2
		var row := i / 2
		var cell := Rect2(
			Vector2(float(col) * (ECHO_CELL_W + ECHO_GAP_X),
				top + float(row) * ECHO_STEP_Y),
			Vector2(ECHO_CELL_W, ECHO_CELL_H))
		_add_echo_cell(id, cell, true, id in worn, 0)


func _add_echo_cell(id: String, cell: Rect2, owned: bool, worn: bool, cost: int) -> void:
	var button := GothUI.make_button("", cell.size, 12)
	button.position = cell.position
	button.pressed.connect(_on_echo_pressed.bind(id))
	_echoes_box.add_child(button)

	var icon := EchoIcon.new(id)
	icon.position = Vector2(10, 10)
	icon.size = Vector2(44, 44)
	icon.modulate = Color(1, 1, 1, 1) if owned else Color(1, 1, 1, 0.4)
	button.add_child(icon)

	var info: Dictionary = {}
	var state := _game_state()
	if state != null:
		info = state.get("ECHOES").get(id, {})

	var name_label := GothUI.label(str(info.get("name", id)), 14, GothUI.CYAN if worn else GothUI.TEXT)
	name_label.position = Vector2(56, 4)
	name_label.size = Vector2(146, 20)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(name_label)

	var desc := GothUI.label(_wrap(str(info.get("desc", "")), 22), 11, GothUI.DIM)
	desc.position = Vector2(56, 26)
	desc.size = Vector2(146, 44)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(desc)

	var tag_text := "WORN" if worn else ("EQUIP" if owned else "buy at a bench - %d" % cost)
	var tag := GothUI.label(tag_text, 11, GothUI.CRIMSON if worn else GothUI.DIM)
	tag.position = Vector2(56, 72)
	tag.size = Vector2(146, 16)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(tag)


## Label autowrap does not survive being sized by code here, so break the line
## by hand at a fixed character count.
func _wrap(text: String, width: int) -> String:
	var out := ""
	var line := ""
	for word in text.split(" ", false):
		if line.length() + word.length() + 1 > width:
			out += line + "\n"
			line = word
		else:
			line = word if line.is_empty() else line + " " + word
	return out + line

func _on_echo_pressed(id: String) -> void:
	var state := _game_state()
	if state == null:
		return
	if not bool(state.call("has_echo", id)):
		return
	state.call("toggle_echo", id)
	_refresh_echoes()


func _on_state_changed(_value = null) -> void:
	if not visible:
		return
	if _page == PAGE_ECHOES:
		_refresh_echoes()


func _refresh_gem_sockets() -> void:
	if _gem_sockets_box == null:
		return
	for child in _gem_sockets_box.get_children():
		child.queue_free()
	var title := GothUI.label("GEM SOCKETS", 12, GothUI.DIM)
	title.position = Vector2(0, 0)
	title.size = Vector2(CONTENT_W, 18)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gem_sockets_box.add_child(title)

	var state := _game_state()
	var collected: Array = state.get("gems_collected") if state != null else []
	var slot_size := 44.0
	var gap := 10.0
	var total := float(DuelData.GEM_SLOT_ORDER.size()) * slot_size \
			+ float(DuelData.GEM_SLOT_ORDER.size() - 1) * gap
	var start_x := (CONTENT_W - total) * 0.5
	for i in DuelData.GEM_SLOT_ORDER.size():
		var species: String = DuelData.GEM_SLOT_ORDER[i]
		var box := Rect2(Vector2(start_x + float(i) * (slot_size + gap), 22),
				Vector2(slot_size, slot_size))
		_gem_plate(box)
		var info: Dictionary = DuelData.GEM_BY_SPECIES[species]
		var slot := TextureRect.new()
		slot.name = species + "GemSlot"
		slot.position = box.position + Vector2(6, 6)
		slot.size = Vector2(slot_size - 12, slot_size - 12)
		slot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		slot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		slot.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		slot.tooltip_text = str(info["name"])
		slot.mouse_filter = Control.MOUSE_FILTER_STOP
		if species in collected:
			var sheet := load(str(info["path"])) as Texture2D
			if sheet == null:
				push_error("Gem socket sprite could not be loaded: " + str(info["path"]))
			else:
				var atlas := AtlasTexture.new()
				atlas.atlas = sheet
				atlas.region = Rect2(Vector2.ZERO, info["frame_size"])
				slot.texture = atlas
		_gem_sockets_box.add_child(slot)


func _gem_plate(box: Rect2) -> void:
	var border := ColorRect.new()
	border.color = SHEET_LINE
	border.position = box.position
	border.size = box.size
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gem_sockets_box.add_child(border)
	var fill := ColorRect.new()
	fill.color = Color("#2a1020")
	fill.position = box.position + Vector2(2, 2)
	fill.size = box.size - Vector2(4, 4)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gem_sockets_box.add_child(fill)


func _game_state() -> Node:
	var main_loop := Engine.get_main_loop()
	if main_loop is not SceneTree:
		return null
	return (main_loop as SceneTree).root.get_node_or_null("GameState")


func _rect(box: Rect2, color: Color) -> void:
	var c := ColorRect.new()
	c.color = color
	c.position = box.position
	c.size = box.size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.add_child(c)


func _plate_into(parent: Control, box: Rect2, fill: Color, border: Color) -> void:
	var outer := ColorRect.new()
	outer.color = border
	outer.position = box.position
	outer.size = box.size
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(outer)
	_rect_into(parent, box.grow(-2.0), fill)


func _rect_into(parent: Control, box: Rect2, color: Color) -> void:
	var c := ColorRect.new()
	c.color = color
	c.position = box.position
	c.size = box.size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)


func _dot(cell: Vector2, color: Color) -> void:
	var glow := Color(color.r, color.g, color.b, 0.22)
	_rect(Rect2(cell - Vector2(6, 6), Vector2(12, 12)), glow)
	_rect(Rect2(cell - Vector2(2.5, 2.5), Vector2(5, 5)), color)


func _marker(cell: Vector2, color: Color, spread := 5.0) -> void:
	_rect(Rect2(cell - Vector2(spread * 1.6, spread * 1.6), Vector2(spread * 3.2, spread * 3.2)),
		Color(color.r, color.g, color.b, 0.2))
	_rect(Rect2(cell - Vector2(spread, spread) * 0.5, Vector2(spread, spread)), color)


func _label(text: String, box: Rect2, color: Color, size: int) -> void:
	var l := GothUI.label(text, size, color)
	l.position = box.position
	l.size = box.size
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.add_child(l)


func _enemies_left(room_name: String) -> int:
	if not is_inside_tree():
		return 0
	var marker := "Enemy_%s_" % room_name
	var n := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		if str(e.name).begins_with(marker):
			n += 1
	return n


## The chests standing in the live dungeon.
##
## Read off the real nodes, so the `opened` flag is the truth: a chest the
## player has already looted loses its gold dot.
func _live_chests() -> Array:
	var out: Array = []
	if not is_inside_tree():
		return out
	var cs := get_tree().current_scene
	if cs == null:
		cs = get_tree().root
	if cs == null:
		return out
	var dungeon := cs.find_child("Dungeon", true, false)
	if dungeon == null:
		return out
	var props := dungeon.get_node_or_null("Props")
	if props == null:
		return out
	for child in props.get_children():
		if str(child.name).begins_with("Chest_"):
			out.append(child)
	return out


## PlayerStart of the current floor, in world pixels.
func _player_start() -> Variant:
	if not is_inside_tree():
		return null
	var cs := get_tree().current_scene
	if cs == null:
		return null
	var node := cs.find_child("PlayerStart", true, false) as Node2D
	if node == null:
		return null
	return node.global_position


func _find_player() -> Node2D:
	if not is_inside_tree():
		return null
	for n in get_tree().get_nodes_in_group("player"):
		if n is Node2D:
			return n
	return null


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("map"):
		toggle()
		get_viewport().set_input_as_handled()
		return
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_Q:
				turn(-1)
				get_viewport().set_input_as_handled()
				return
			KEY_E:
				turn(1)
				get_viewport().set_input_as_handled()
				return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
