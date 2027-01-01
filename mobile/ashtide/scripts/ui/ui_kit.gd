class_name UIKit
## Shared look: Cairo for text, Orbitron for figures, ember accent on dark glass.

const EMBER := Color(1.0, 0.48, 0.16)
const PALE := Color(0.93, 0.92, 0.89)
const DIM := Color(0.66, 0.69, 0.73)
const GLASS := Color(0.025, 0.035, 0.05, 0.74)
const GOOD := Color(0.36, 0.92, 0.62)
const BAD := Color(1.0, 0.24, 0.14)

static var _fonts := {}
static var _theme: Theme


static func font(weight := 600) -> Font:
	if not _fonts.has(weight):
		var v := FontVariation.new()
		v.base_font = load("res://assets/fonts/cairo-arabic-wght-normal.woff2")
		var l := FontVariation.new()
		l.base_font = load("res://assets/fonts/cairo-latin-wght-normal.woff2")
		var tag := TextServerManager.get_primary_interface().name_to_tag("wght")
		v.variation_opentype = {tag: weight}
		l.variation_opentype = {tag: weight}
		v.fallbacks = [l, load("res://assets/fonts/symbols.ttf")]
		_fonts[weight] = v
	return _fonts[weight]


static func figures(weight := 700) -> Font:
	var k := "n%d" % weight
	if not _fonts.has(k):
		var v := FontVariation.new()
		v.base_font = load("res://assets/fonts/orbitron-latin-wght-normal.woff2")
		v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		v.fallbacks = [font(weight)]
		_fonts[k] = v
	return _fonts[k]


static func box(color: Color, radius := 10, border := Color.TRANSPARENT, width := 0, pad := 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.border_color = border
	s.set_border_width_all(width)
	s.content_margin_left = pad + 8
	s.content_margin_right = pad + 8
	s.content_margin_top = pad * 0.5
	s.content_margin_bottom = pad * 0.5
	s.anti_aliasing = true
	return s


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font(600)
	t.default_font_size = 24
	var line := Color(1, 1, 1, 0.12)
	t.set_stylebox("normal", "Button", box(Color(0.05, 0.065, 0.09, 0.82), 8, line, 1))
	t.set_stylebox("hover", "Button", box(Color(0.10, 0.115, 0.14, 0.9), 8, Color(EMBER, 0.55), 1))
	t.set_stylebox("pressed", "Button", box(Color(EMBER, 0.85), 8, EMBER, 1))
	t.set_stylebox("focus", "Button", box(Color(0, 0, 0, 0), 8, Color(EMBER, 0.8), 2))
	t.set_stylebox("disabled", "Button", box(Color(0.04, 0.05, 0.06, 0.5), 8, line, 1))
	t.set_color("font_color", "Button", PALE)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color(0.05, 0.03, 0.02))
	t.set_color("font_color", "Label", PALE)
	t.set_stylebox("panel", "PanelContainer", box(GLASS, 14, line, 1, 20))
	var g := box(Color(1, 1, 1, 0.14), 4, Color.TRANSPARENT, 0, 0)
	g.content_margin_top = 4
	g.content_margin_bottom = 4
	var f := box(EMBER, 4, Color.TRANSPARENT, 0, 0)
	t.set_stylebox("slider", "HSlider", g)
	t.set_stylebox("grabber_area", "HSlider", f)
	t.set_stylebox("grabber_area_highlight", "HSlider", f)
	var im := Image.create(26, 26, false, Image.FORMAT_RGBA8)
	for y in 26:
		for x in 26:
			var d := Vector2(x - 12.5, y - 12.5).length()
			im.set_pixel(x, y, Color(1, 0.95, 0.9, clampf(12.0 - d, 0.0, 1.0)))
	var ic := ImageTexture.create_from_image(im)
	for n: String in ["grabber", "grabber_highlight", "grabber_disabled"]:
		t.set_icon(n, "HSlider", ic)
	var sb := box(Color(1, 1, 1, 0.18), 3, Color.TRANSPARENT, 0, 0)
	sb.content_margin_left = 3
	sb.content_margin_right = 3
	for n: String in ["grabber", "grabber_highlight", "grabber_pressed"]:
		t.set_stylebox(n, "VScrollBar", sb)
	t.set_stylebox("scroll", "VScrollBar", StyleBoxEmpty.new())
	_theme = t
	return t


static func label(text: String, size := 24, color := PALE, weight := 600, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_override("font", font(weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("shadow_outline_size", 5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func number(size: int, color := PALE, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := label("", size, color, 700, align)
	l.add_theme_font_override("font", figures())
	l.text_direction = Control.TEXT_DIRECTION_LTR
	return l


static func button(key: String, primary := false, size := 26) -> Button:
	var b := Button.new()
	b.text = key
	b.custom_minimum_size = Vector2(300, 62)
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_font_override("font", font(700))
	if primary:
		b.add_theme_stylebox_override("normal", box(Color(0.86, 0.34, 0.07, 0.95), 8, Color(1, 0.72, 0.42, 0.7), 1))
		b.add_theme_stylebox_override("hover", box(Color(0.98, 0.44, 0.12, 1.0), 8, Color(1, 0.85, 0.6), 1))
		b.add_theme_color_override("font_color", Color(1, 0.98, 0.95))
	b.pressed.connect(func() -> void: Sfx.play(&"click", -6.0))
	return b


## Insets for notches and rounded corners, in canvas units: left, top, right, bottom.
static func safe_insets(c: Control) -> Vector4:
	if not OS.has_feature("mobile"):
		return Vector4(0, 0, 0, 0)
	var win := Vector2(DisplayServer.window_get_size())
	var safe := DisplayServer.get_display_safe_area()
	var k := c.get_viewport_rect().size / win
	return Vector4(maxf(0, safe.position.x) * k.x, maxf(0, safe.position.y) * k.y,
		maxf(0, win.x - safe.end.x) * k.x, maxf(0, win.y - safe.end.y) * k.y)
