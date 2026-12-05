extends Control
## Original painted ending backdrops, drawn in code.
##
## Four scenes, one per ending beat: the boss chamber, the deep at rest, the
## Hatman on the cliff, and the valley at dawn. Everything is layered shapes,
## gradients and a little seeded brush grain, so the ending needs no image
## files and never borrows the prologue's panels.

@export var scene := 1

var _t := 0.0
var _bg: GradientTexture2D
var _vignette: GradientTexture2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg = _gradient(_sky_colors())
	_vignette = _radial_gradient()
	set_process(true)


func _process(delta: float) -> void:
	_t += delta
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 1.0 or h <= 1.0:
		return
	draw_texture_rect(_bg, Rect2(Vector2.ZERO, size), false)
	match scene:
		2:
			_deep(w, h)
		3:
			_cliff(w, h)
		4:
			_valley(w, h)
		_:
			_cavern(w, h)
	_grain(w, h)
	draw_texture_rect(_vignette, Rect2(Vector2.ZERO, size), false)


# ------------------------------------------------------------------ palette

func _sky_colors() -> Array:
	match scene:
		2:
			return [
				Color("#060b12"), Color("#0a1a20"), Color("#0d262b"),
				Color("#05080c"),
			]
		3:
			return [
				Color("#08111e"), Color("#1b2a3a"), Color("#6f7a7c"),
				Color("#d8c08a"), Color("#17252c"), Color("#060a10"),
			]
		4:
			return [
				Color("#08111e"), Color("#223a4d"), Color("#6f8a92"),
				Color("#d9c28e"), Color("#3a4a48"), Color("#0d1519"),
			]
	return [
		Color("#070a11"), Color("#0c1720"), Color("#132a31"),
		Color("#080b10"), Color("#04060a"),
	]


func _gradient(colors: Array) -> GradientTexture2D:
	var g := Gradient.new()
	var cols := PackedColorArray()
	var offs := PackedFloat32Array()
	for i in colors.size():
		cols.append(colors[i] as Color)
		offs.append(float(i) / float(maxi(colors.size() - 1, 1)))
	g.colors = cols
	g.offsets = offs
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_LINEAR
	t.fill_from = Vector2(0.0, 0.0)
	t.fill_to = Vector2(0.0, 1.0)
	t.width = 8
	t.height = 256
	return t


func _radial_gradient() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(0.0, 0.0, 0.0, 0.0))
	g.set_color(1, Color(0.0, 0.0, 0.0, 0.62))
	g.set_offset(0, 0.42)
	g.set_offset(1, 1.0)
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 512
	t.height = 512
	return t


func _glow(c: Vector2, radius: float, color: Color) -> void:
	for i in range(7, 0, -1):
		var k := float(i) / 7.0
		draw_circle(c, radius * k, Color(color.r, color.g, color.b,
				color.a * (1.0 - k) * 0.35))


func _motes(w: float, h: float, color: Color, count: int, speed: float) -> void:
	for i in range(count):
		var fx := fposmod(sin(float(i) * 12.9898) * 43758.5453, 1.0)
		var fy := fposmod(sin(float(i) * 78.233) * 12345.6789, 1.0)
		var drift := sin(_t * 0.35 + float(i)) * 0.02
		var x := (fx + drift) * w
		var y := fposmod(fy * h - _t * speed * (0.4 + fx), h)
		var a := 0.10 + 0.22 * (0.5 + 0.5 * sin(_t * 0.8 + float(i) * 1.7))
		draw_circle(Vector2(x, y), 1.0 + fx * 1.6,
				Color(color.r, color.g, color.b, a))


func _grain(w: float, h: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9100 + scene
	for i in range(120):
		var x := rng.randf() * w
		var y := rng.randf() * h
		var length := rng.randf_range(6.0, 34.0)
		var light := rng.randf() < 0.5
		var a := rng.randf_range(0.008, 0.030)
		var col := Color(1.0, 1.0, 1.0, a) if light else Color(0.0, 0.0, 0.0, a)
		draw_line(Vector2(x, y), Vector2(x + length, y + rng.randf_range(-2.0, 2.0)),
				col, rng.randf_range(0.8, 2.4))


# ------------------------------------------------------------------ scenes

func _cavern(w: float, h: float) -> void:
	# Cold shaft falling through the boss chamber.
	_glow(Vector2(w * 0.55, h * 0.18), 260.0, Color(0.55, 0.92, 0.92, 0.18))
	draw_colored_polygon(PackedVector2Array([
		Vector2(w * 0.49, 0.0), Vector2(w * 0.59, 0.0),
		Vector2(w * 0.72, h * 0.86), Vector2(w * 0.61, h * 0.90),
	]), Color(0.55, 0.90, 0.90, 0.045))
	draw_colored_polygon(PackedVector2Array([
		Vector2(w * 0.525, 0.0), Vector2(w * 0.565, 0.0),
		Vector2(w * 0.655, h * 0.71), Vector2(w * 0.615, h * 0.72),
	]), Color(0.65, 0.96, 0.95, 0.035))

	# Floor and its pool of light.
	draw_rect(Rect2(0.0, h * 0.76, w, h * 0.24), Color("#05080b"))
	draw_set_transform(Vector2(w * 0.58, h * 0.84), 0.0, Vector2(1.0, 0.22))
	_glow(Vector2.ZERO, 260.0, Color(0.50, 0.88, 0.86, 0.16))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Bone pillars on both sides.
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	for side in [-1.0, 1.0]:
		for i in range(4):
			var base_x := w * (0.10 + 0.10 * float(i)) if side < 0.0 \
					else w * (0.90 - 0.10 * float(i))
			var half := rng.randf_range(16.0, 38.0)
			var top := rng.randf_range(h * 0.02, h * 0.20)
			var bottom := h * 0.84
			var pts := PackedVector2Array([
				Vector2(base_x - half, bottom),
				Vector2(base_x - half * 0.55, top),
				Vector2(base_x - half * 0.10, top - rng.randf_range(8.0, 42.0)),
				Vector2(base_x + half * 0.45, top),
				Vector2(base_x + half, bottom),
			])
			draw_colored_polygon(pts, Color("#0a1014"))
			draw_polyline(pts, Color(0.55, 0.68, 0.64, 0.10), 1.5)

	# Cracked throne silhouette, centre-right.
	draw_colored_polygon(PackedVector2Array([
		Vector2(w * 0.60, h * 0.78), Vector2(w * 0.63, h * 0.52),
		Vector2(w * 0.68, h * 0.50), Vector2(w * 0.71, h * 0.58),
		Vector2(w * 0.75, h * 0.55), Vector2(w * 0.78, h * 0.79),
	]), Color("#070b0f"))

	# The lich's staff, fallen, with its last ember.
	var a := Vector2(w * 0.36, h * 0.82)
	var b := Vector2(w * 0.53, h * 0.74)
	draw_line(a, b, Color("#7a6a4c"), 4.0)
	draw_line(a, b, Color(0.86, 0.72, 0.44, 0.25), 1.5)
	_glow(b, 34.0, Color(0.55, 0.96, 0.95, 0.55))
	draw_circle(b, 4.0, Color("#bffcff"))
	draw_circle(b + Vector2(0.0, 3.0), 2.0, Color(0.96, 0.74, 0.35, 0.9))

	# The small caped adventurer walking away.
	var px := w * 0.28
	var py := h * 0.83
	draw_circle(Vector2(px, py - 42.0), 8.0, Color("#05080c"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(px - 13.0, py - 34.0), Vector2(px + 12.0, py - 35.0),
		Vector2(px + 22.0, py + 2.0), Vector2(px - 26.0, py + 4.0),
	]), Color("#06090d"))
	draw_line(Vector2(px - 6.0, py + 2.0), Vector2(px - 9.0, py + 24.0),
			Color("#05080c"), 5.0)
	draw_line(Vector2(px + 7.0, py + 1.0), Vector2(px + 10.0, py + 24.0),
			Color("#05080c"), 5.0)
	draw_polyline(PackedVector2Array([
		Vector2(px - 13.0, py - 32.0), Vector2(px - 19.0, py - 6.0),
		Vector2(px - 14.0, py + 20.0),
	]), Color(0.55, 0.82, 0.82, 0.16), 1.2)

	_motes(w, h, Color(0.62, 0.92, 0.90, 1.0), 34, 7.0)


func _deep(w: float, h: float) -> void:
	_glow(Vector2(w * 0.50, h * 0.20), 300.0, Color(0.45, 0.90, 0.85, 0.12))

	# Stalactites.
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in range(9):
		var x := w * (0.03 + 0.115 * float(i))
		var half := rng.randf_range(10.0, 26.0)
		var len := rng.randf_range(h * 0.08, h * 0.26)
		draw_colored_polygon(PackedVector2Array([
			Vector2(x - half, 0.0), Vector2(x + half, 0.0),
			Vector2(x, len),
		]), Color("#050a0e"))

	# Mushroom clusters against the dark.
	var glow_col := Color(0.54, 0.92, 0.86, 0.42)
	for i in range(7):
		var x := w * (0.03 + 0.075 * float(i)) + rng.randf_range(-14.0, 14.0)
		var y := h * (0.66 - 0.018 * float(i % 3)) + rng.randf_range(-8.0, 8.0)
		_mushroom(Vector2(x, y), 1.25 + 0.35 * float(i % 3), glow_col)
	for i in range(5):
		var x := w * (0.78 + 0.055 * float(i)) + rng.randf_range(-10.0, 10.0)
		var y := h * (0.65 - 0.02 * float(i % 3))
		_mushroom(Vector2(x, y), 1.1 + 0.30 * float(i % 3), glow_col)

	# The still lake.
	draw_rect(Rect2(0.0, h * 0.64, w, h * 0.36), Color("#04080b"))
	draw_line(Vector2(0.0, h * 0.645), Vector2(w, h * 0.645),
			Color(0.45, 0.82, 0.80, 0.20), 1.5)
	_glow(Vector2(w * 0.50, h * 0.68), 190.0, Color(0.45, 0.88, 0.84, 0.16))
	for i in range(9):
		var yy := h * (0.68 + 0.03 * float(i))
		var half := w * (0.025 + 0.014 * float(i))
		draw_line(Vector2(w * 0.50 - half, yy), Vector2(w * 0.50 + half, yy),
				Color(0.55, 0.92, 0.88, 0.16 - 0.012 * float(i)), 1.2)

	# Small sleepers by the shore: rat, goblin, bat, eye.
	_sleeper(Vector2(w * 0.28, h * 0.68), 1.5, 0)
	_sleeper(Vector2(w * 0.39, h * 0.70), 1.8, 1)
	_sleeper(Vector2(w * 0.61, h * 0.67), 1.4, 2)
	_sleeper(Vector2(w * 0.70, h * 0.64), 1.5, 3)

	_motes(w, h, Color(0.58, 0.96, 0.88, 1.0), 58, 9.0)


func _mushroom(at: Vector2, s: float, glow_col: Color) -> void:
	draw_line(at, at + Vector2(0.0, -22.0 * s), Color("#22302e"), 3.0 * s)
	_glow(at + Vector2(0.0, -24.0 * s), 26.0 * s, glow_col)
	draw_colored_polygon(PackedVector2Array([
		at + Vector2(-13.0 * s, -22.0 * s),
		at + Vector2(-7.0 * s, -30.0 * s),
		at + Vector2(7.0 * s, -30.0 * s),
		at + Vector2(13.0 * s, -22.0 * s),
		at + Vector2(0.0, -19.0 * s),
	]), Color(0.62, 0.95, 0.88, 0.55))
	draw_polyline(PackedVector2Array([
		at + Vector2(-11.0 * s, -22.0 * s),
		at + Vector2(-5.0 * s, -27.0 * s),
		at + Vector2(6.0 * s, -27.0 * s),
		at + Vector2(11.0 * s, -22.0 * s),
	]), Color(0.86, 1.0, 0.96, 0.35), 1.0)


func _sleeper(at: Vector2, s: float, kind: int) -> void:
	var col := Color("#081012")
	match kind:
		0:
			draw_set_transform(at, 0.0, Vector2(s, s * 0.55))
			draw_circle(Vector2.ZERO, 14.0, col)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			draw_line(at + Vector2(12.0, 0.0), at + Vector2(30.0, 5.0),
					col, 2.0)
		1:
			draw_set_transform(at, 0.0, Vector2(s, s))
			draw_circle(Vector2.ZERO, 13.0, col)
			draw_circle(Vector2(-10.0, 2.0), 9.0, col)
			draw_colored_polygon(PackedVector2Array([
				Vector2(-12.0, -6.0), Vector2(-18.0, -15.0),
				Vector2(-7.0, -10.0),
			]), col)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		2:
			draw_colored_polygon(PackedVector2Array([
				at, at + Vector2(-20.0, -11.0), at + Vector2(-8.0, 2.0),
			]), col)
			draw_colored_polygon(PackedVector2Array([
				at, at + Vector2(20.0, -11.0), at + Vector2(8.0, 2.0),
			]), col)
			draw_circle(at, 5.0, col)
		3:
			draw_circle(at, 11.0, col)
			draw_line(at + Vector2(-7.0, 0.0), at + Vector2(7.0, 0.0),
					Color(0.45, 0.82, 0.78, 0.35), 1.5)


func _cliff(w: float, h: float) -> void:
	var horizon := h * 0.62
	_glow(Vector2(w * 0.62, horizon + 8.0), 300.0,
			Color(0.96, 0.82, 0.55, 0.30))
	_glow(Vector2(w * 0.62, horizon + 8.0), 120.0,
			Color(1.0, 0.90, 0.68, 0.30))

	# Sea.
	draw_rect(Rect2(0.0, horizon, w, h - horizon), Color("#0a171d"))
	for i in range(16):
		var yy := horizon + 4.0 + 2.8 * float(i)
		var spread := w * (0.03 + 0.012 * float(i))
		draw_line(Vector2(w * 0.62 - spread, yy),
				Vector2(w * 0.62 + spread, yy),
				Color(0.95, 0.80, 0.52, 0.22 - 0.011 * float(i)), 1.4)

	# Low cloud bands.
	for i in range(4):
		var yy := horizon - 26.0 - 18.0 * float(i)
		var half := w * (0.42 - 0.07 * float(i))
		draw_set_transform(Vector2(w * 0.58, yy), 0.0,
				Vector2(1.0, 0.10 + 0.02 * float(i)))
		draw_circle(Vector2.ZERO, half, Color(0.75, 0.75, 0.68, 0.10))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Foreground cliff.
	draw_colored_polygon(PackedVector2Array([
		Vector2(0.0, h), Vector2(0.0, h * 0.58),
		Vector2(w * 0.10, h * 0.55), Vector2(w * 0.22, h * 0.59),
		Vector2(w * 0.33, h * 0.56), Vector2(w * 0.42, h * 0.63),
		Vector2(w * 0.38, h * 0.72), Vector2(w * 0.24, h * 0.78),
		Vector2(w * 0.12, h * 0.86),
	]), Color("#050a0e"))

	# The Hatman, back to us, baton lowered.
	var px := w * 0.20
	var py := h * 0.57
	var ink := Color("#04070a")
	# Coat.
	draw_colored_polygon(PackedVector2Array([
		Vector2(px - 17.0, py - 30.0), Vector2(px + 15.0, py - 31.0),
		Vector2(px + 26.0, py + 58.0), Vector2(px - 30.0, py + 60.0),
	]), ink)
	# Head and hat.
	draw_circle(Vector2(px, py - 46.0), 9.0, ink)
	draw_set_transform(Vector2(px, py - 56.0), 0.0, Vector2(1.0, 0.30))
	draw_circle(Vector2.ZERO, 27.0, ink)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_colored_polygon(PackedVector2Array([
		Vector2(px - 15.0, py - 57.0), Vector2(px - 12.0, py - 74.0),
		Vector2(px + 12.0, py - 74.0), Vector2(px + 15.0, py - 57.0),
	]), ink)
	# Arm and baton.
	draw_line(Vector2(px + 15.0, py - 26.0), Vector2(px + 36.0, py + 8.0),
			ink, 5.0)
	draw_line(Vector2(px + 36.0, py + 8.0), Vector2(px + 55.0, py + 31.0),
			Color("#6b5d42"), 2.0)
	draw_circle(Vector2(px + 56.0, py + 32.0), 2.2,
			Color(1.0, 0.90, 0.66, 0.8))
	# Rim light down the left contour.
	draw_polyline(PackedVector2Array([
		Vector2(px - 17.0, py - 30.0), Vector2(px - 30.0, py + 58.0),
		Vector2(px - 8.0, py + 62.0),
	]), Color(1.0, 0.86, 0.58, 0.32), 1.6)
	draw_arc(Vector2(px, py - 46.0), 9.0, PI * 0.55, PI * 1.45, 12,
			Color(1.0, 0.86, 0.58, 0.35), 1.4)

	_motes(w, h, Color(1.0, 0.86, 0.58, 1.0), 46, 5.0)


func _valley(w: float, h: float) -> void:
	var horizon := h * 0.60
	_glow(Vector2(w * 0.40, horizon - 6.0), 300.0,
			Color(0.98, 0.83, 0.55, 0.30))
	_glow(Vector2(w * 0.40, horizon - 6.0), 110.0,
			Color(1.0, 0.92, 0.70, 0.25))

	# Far, middle and near ridges.
	_ridge(w, h, h * 0.54, 0.10, Color("#263b44"))
	_ridge(w, h, h * 0.60, 0.16, Color("#16272e"))
	_ridge(w, h, h * 0.68, 0.22, Color("#0b171c"))

	# River of dawn light winding to the foreground.
	var river := PackedVector2Array()
	for i in range(41):
		var t := float(i) / 40.0
		var rx := w * (0.47 + 0.055 * sin(t * PI * 2.6 + 0.4)
				+ 0.018 * sin(t * PI * 6.0))
		var ry := lerpf(h * 0.57, h, t)
		river.append(Vector2(rx, ry))
	draw_polyline(river, Color(0.95, 0.84, 0.58, 0.10), 26.0)
	draw_polyline(river, Color(0.95, 0.84, 0.58, 0.55), 9.0)
	draw_polyline(river, Color(0.98, 0.94, 0.78, 0.55), 3.0)

	# Town and castle beside the river.
	var tx := w * 0.55
	var ty := h * 0.66
	for i in range(7):
		var bw := 10.0 + 4.0 * float(i % 3)
		var bh := 8.0 + 5.0 * float(i % 4)
		var bx := tx + 9.0 * float(i) - 14.0
		draw_rect(Rect2(bx, ty - bh, bw, bh), Color("#070d10"))
		draw_colored_polygon(PackedVector2Array([
			Vector2(bx - 1.0, ty - bh), Vector2(bx + bw * 0.5, ty - bh - 6.0),
			Vector2(bx + bw + 1.0, ty - bh),
		]), Color("#070d10"))
		if i % 2 == 0:
			draw_rect(Rect2(bx + 3.0, ty - bh + 4.0, 2.0, 2.0),
					Color(0.98, 0.80, 0.46, 0.65))
	var cx := tx + 30.0
	draw_rect(Rect2(cx, ty - 30.0, 16.0, 30.0), Color("#070d10"))
	draw_rect(Rect2(cx - 5.0, ty - 36.0, 8.0, 36.0), Color("#070d10"))
	draw_rect(Rect2(cx + 13.0, ty - 36.0, 8.0, 36.0), Color("#070d10"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(cx - 5.0, ty - 36.0), Vector2(cx - 1.0, ty - 45.0),
		Vector2(cx + 3.0, ty - 36.0),
	]), Color("#070d10"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(cx + 13.0, ty - 36.0), Vector2(cx + 17.0, ty - 45.0),
		Vector2(cx + 21.0, ty - 36.0),
	]), Color("#070d10"))
	draw_rect(Rect2(cx + 5.0, ty - 24.0, 2.0, 3.0),
			Color(0.98, 0.80, 0.46, 0.65))
	draw_rect(Rect2(cx + 15.0, ty - 24.0, 2.0, 3.0),
			Color(0.98, 0.80, 0.46, 0.65))

	# Pines on the near ridge.
	var rng := RandomNumberGenerator.new()
	rng.seed = 19
	for i in range(46):
		var x := rng.randf() * w
		var base := h * (0.73 + rng.randf_range(-0.03, 0.08))
		var height := rng.randf_range(8.0, 22.0)
		draw_colored_polygon(PackedVector2Array([
			Vector2(x - height * 0.34, base),
			Vector2(x, base - height),
			Vector2(x + height * 0.34, base),
		]), Color("#050b0e"))

	# Foreground bank.
	draw_colored_polygon(PackedVector2Array([
		Vector2(0.0, h), Vector2(0.0, h * 0.89),
		Vector2(w * 0.20, h * 0.92), Vector2(w * 0.38, h * 0.88),
		Vector2(w * 0.35, h),
	]), Color("#04080b"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(w, h), Vector2(w, h * 0.90),
		Vector2(w * 0.80, h * 0.93), Vector2(w * 0.62, h * 0.89),
		Vector2(w * 0.66, h),
	]), Color("#04080b"))

	_motes(w, h, Color(1.0, 0.86, 0.56, 1.0), 62, 6.0)


func _ridge(w: float, h: float, base_y: float, amp: float, col: Color) -> void:
	var pts := PackedVector2Array()
	pts.append(Vector2(0.0, h))
	pts.append(Vector2(0.0, base_y - h * amp * 0.35))
	for i in range(9):
		var x := w * float(i) / 8.0
		var y := base_y - h * amp * (0.35 + 0.65 * absf(sin(float(i) * 1.7)))
		pts.append(Vector2(x, y))
	pts.append(Vector2(w, h))
	draw_colored_polygon(pts, col)
