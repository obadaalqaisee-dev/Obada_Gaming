class_name LoadingScreen
extends Control
## Shown while files are read or a map is built: pictures that drift and melt into each other, a bar, and a tip.
## Each wait starts on the next picture, so short waits still show them all in time.

const DIR := "res://assets/loading/"
const SLIDES: Array[String] = ["cover", "horde", "obada", "younis", "strip", "both"]
const TIPS := 14
const HOLD := 2.6                  ## seconds a picture stays
const MELT := 0.7

static var _next := 0              ## carries on from wait to wait
static var _tip := -1

var value := 0.0                   ## 0..1; below zero the bar runs back and forth
var _a: TextureRect
var _b: TextureRect
var _bar: Control
var _text: Label
var _t := 0.0
var _shown := 0.0
var _kept := {}                    ## path -> Texture2D; the first is read at once, the others while it shows


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	_a = _picture()
	_b = _picture()
	var shade := TextureRect.new()                 # dark only where the words are
	var g := Gradient.new()
	g.set_color(0, Color(0.01, 0.015, 0.025, 0.0))
	g.set_color(1, Color(0.01, 0.015, 0.025, 0.94))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0.55)
	gt.fill_to = Vector2(0, 0.92)
	shade.texture = gt
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)
	_text = UIKit.label("", 23, UIKit.PALE, 700)
	_text.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	_text.offset_top = -120
	_text.offset_bottom = -76
	add_child(_text)
	_bar = Control.new()
	_bar.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	_bar.offset_left = 200
	_bar.offset_right = -200
	_bar.offset_top = -56
	_bar.offset_bottom = -48
	_bar.mouse_filter = MOUSE_FILTER_IGNORE
	_bar.draw.connect(_draw_bar)
	add_child(_bar)
	visibility_changed.connect(func() -> void:
		if visible:
			begin())
	begin()


func _picture() -> TextureRect:
	var t := TextureRect.new()
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(t)
	return t


## A new wait: the next picture and the next tip.
func begin() -> void:
	value = -1.0
	_shown = 0.0
	_b.modulate.a = 0.0
	_show_next(_a)
	_change_tip()


func _show_next(t: TextureRect) -> void:
	t.texture = _slide(_next)
	_next += 1
	_t = 0.0
	if not _kept.has(_path(_next)):
		ResourceLoader.load_threaded_request(_path(_next))


func _path(i: int) -> String:
	return DIR + SLIDES[i % SLIDES.size()] + ".jpg"


func _slide(i: int) -> Texture2D:
	var p := _path(i)
	if not _kept.has(p):
		_kept[p] = ResourceLoader.load_threaded_get(p) if ResourceLoader.load_threaded_get_status(p) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE else load(p)
	return _kept[p]


func _arrived(i: int) -> bool:
	return _kept.has(_path(i)) or ResourceLoader.load_threaded_get_status(_path(i)) == ResourceLoader.THREAD_LOAD_LOADED


func _change_tip() -> void:
	_tip = (_tip + 1) % TIPS
	_text.text = "TIP_%d" % _tip
	_text.modulate.a = 0.0
	create_tween().tween_property(_text, "modulate:a", 1.0, 0.35)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	delta = minf(delta, 0.05)                       # a long frame must not make the picture jump
	_t += delta
	_shown = lerpf(_shown, maxf(0.0, value), 1.0 - exp(-delta * 10.0))
	var front := _b if _b.modulate.a > 0.0 else _a
	_move(front, _t)
	if front == _b:
		_move(_a, _t + HOLD)
		_b.modulate.a = minf(1.0, _t / MELT)
		if _b.modulate.a >= 1.0:                    # the new picture has taken over; swap roles unseen
			_a.texture = _b.texture
			_move(_a, _t)
			_b.modulate.a = 0.0
	elif _t > HOLD and _arrived(_next):
		_b.modulate.a = 0.001
		_show_next(_b)
		_change_tip()
	_bar.queue_redraw()


## A slow push in.
func _move(p: TextureRect, t: float) -> void:
	p.position = Vector2.ZERO
	p.size = Vector2(size.x, maxf(size.y, size.x * 9.0 / 16.0))      # a wide phone loses the bottom, never the faces
	p.pivot_offset = Vector2(size.x * 0.5, 0.0)
	p.scale = Vector2.ONE * (1.04 + t * 0.013)


func _draw_bar() -> void:
	var w := _bar.size.x
	_bar.draw_rect(Rect2(0, 0, w, 6), Color(1, 1, 1, 0.16))
	var rtl := Loc.rtl()
	if value < 0.0:
		var k := fmod(Time.get_ticks_msec() / 1000.0, 1.6) / 1.6
		var x := (w * 1.3) * k - w * 0.3
		var r := Rect2(maxf(0.0, x), 0, minf(w, x + w * 0.3) - maxf(0.0, x), 6)
		if rtl:
			r.position.x = w - r.end.x
		_bar.draw_rect(r, UIKit.EMBER)
		return
	var l := w * _shown
	_bar.draw_rect(Rect2(w - l if rtl else 0.0, 0, l, 6), UIKit.EMBER)
	_bar.draw_circle(Vector2(w - l if rtl else l, 3), 6.0, Color(1.0, 0.8, 0.55))
