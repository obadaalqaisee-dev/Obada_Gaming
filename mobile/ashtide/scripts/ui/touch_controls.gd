class_name TouchControls
extends Control
## All player input. Touch: floating stick on the left, look area on the right, thumb-arc buttons.
## PC: keyboard and mouse. Gamepads work everywhere.

signal pause_pressed

const LOOK := 0.0042
const STICK := 92.0
const MOUSE := 0.0015           ## radians per screen pixel; no acceleration, so aim is repeatable

class Btn:
	var id: String
	var pos: Vector2          ## offset from the bottom right corner of the safe area
	var r: float
	var finger := -1
	var look := false         ## dragging the button also aims
	func _init(i: String, p: Vector2, radius: float, l := false) -> void:
		id = i
		pos = p
		r = radius
		look = l

var input: PlayerInput
var player: Player
var visible_touch := true
var _btns: Array[Btn] = [
	Btn.new("fire", Vector2(-172, -182), 86, true), Btn.new("aim", Vector2(-332, -108), 52, true), Btn.new("dodge", Vector2(-84, -340), 50),
	Btn.new("reload", Vector2(-300, -262), 46), Btn.new("swap", Vector2(-206, -384), 44), Btn.new("grab", Vector2(-430, -262), 50), Btn.new("heal", Vector2(-330, -392), 44),
]
var _stick := -1
var _origin := Vector2.ZERO
var _knob := Vector2.ZERO
var _look := {}
var _aim_toggle := false
var _mouse_fire := false
var _mouse_aim := false
var _last_cd := -1.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	visible_touch = not Settings.desktop() or "--touch" in OS.get_cmdline_user_args()


func reset() -> void:
	_stick = -1
	_look.clear()
	_aim_toggle = false
	_mouse_fire = false
	_mouse_aim = false
	for b in _btns:
		b.finger = -1
	if input:
		input.move = Vector2.ZERO
		input.fire = false
		input.aim = false
		input.use = false


func _at(b: Btn) -> Vector2:
	var s := UIKit.safe_insets(self)
	return size - Vector2(s.z, s.w * 0.5) + b.pos * lerpf(1.0, Settings.button_scale, 0.6)


func _can_grab() -> bool:
	return player != null and (is_instance_valid(player.near_drop) or not player.offer.is_empty())


## Buttons that are only there when they do something.
func _hidden(b: Btn) -> bool:
	if player and not player.alive and b.id != "grab":
		return true
	return b.id == "grab" and not _can_grab() or b.id == "heal" and (player.bandages <= 0 or player.health > player.max_health * 0.95)


func _radius(b: Btn) -> float:
	return b.r * Settings.button_scale


func _home() -> Vector2:
	return Vector2(UIKit.safe_insets(self).x + 190, size.y - 190)


func _unhandled_input(e: InputEvent) -> void:
	if input == null or player == null or not player.control:
		return
	if e is InputEventScreenTouch:
		visible_touch = true
		_touch(e)
	elif e is InputEventScreenDrag:
		_drag(e)
	elif e.device == InputEvent.DEVICE_ID_EMULATION:
		return
	elif e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look_by(e.screen_relative * MOUSE)
	elif e is InputEventMouseButton:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			if e.pressed:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				visible_touch = false
			return
		match e.button_index:
			MOUSE_BUTTON_LEFT: _mouse_fire = e.pressed
			MOUSE_BUTTON_RIGHT: _mouse_aim = e.pressed
			MOUSE_BUTTON_WHEEL_DOWN: input.swap = input.swap or e.pressed
			MOUSE_BUTTON_WHEEL_UP:
				if e.pressed:
					input.select = posmod(player.arsenal.index - 1, player.arsenal.slots.size())
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_R: input.reload = true
			KEY_Q: input.swap = true
			KEY_E: input.grab = true
			KEY_H: input.heal = true
			KEY_SPACE: input.dodge = true
			KEY_1, KEY_2, KEY_3: input.select = e.physical_keycode - KEY_1
	elif e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_X: input.reload = true
			JOY_BUTTON_Y: input.swap = true
			JOY_BUTTON_A, JOY_BUTTON_B: input.dodge = true
			JOY_BUTTON_DPAD_UP: input.grab = true
			JOY_BUTTON_DPAD_DOWN: input.heal = true


func _touch(e: InputEventScreenTouch) -> void:
	if e.pressed:
		var hit: Btn = null                          # the nearest button wins, and a near miss still counts
		var near := 1.3
		for b in _btns:
			if _hidden(b):
				continue
			var k := e.position.distance_to(_at(b)) / _radius(b)
			if k < near:
				near = k
				hit = b
		if hit:
			hit.finger = e.index
			_press(hit)
			return
		if e.position.x < size.x * 0.42 and _stick < 0:
			_stick = e.index
			_origin = e.position
			_knob = Vector2.ZERO
		else:
			_look[e.index] = true
		return
	if e.index == _stick:
		_stick = -1
		_knob = Vector2.ZERO
	_look.erase(e.index)
	for b in _btns:
		if b.finger == e.index:
			b.finger = -1


func _drag(e: InputEventScreenDrag) -> void:
	if e.index == _stick:
		_knob = e.position - _origin
		if _knob.length() > STICK * 1.35:      # the base trails the thumb so direction changes stay quick
			_origin += _knob - _knob.normalized() * STICK * 1.35
			_knob = e.position - _origin
		return
	if _look.has(e.index):
		_turn(e.relative)
		return
	for b in _btns:
		if b.finger == e.index and b.look:
			_turn(e.relative)


func _press(b: Btn) -> void:
	Settings.buzz(8)
	match b.id:
		"aim": _aim_toggle = not _aim_toggle
		"dodge": input.dodge = true
		"reload": input.reload = true
		"swap": input.swap = true
		"grab": input.grab = true
		"heal": input.heal = true


## Finer steps for small movements, faster turns for flicks.
func _turn(d: Vector2) -> void:
	var gain := 0.75 + minf(d.length() * 0.022, 0.75)
	_look_by(d * LOOK * gain)


func _look_by(d: Vector2) -> void:
	var v := d * Settings.sensitivity * (0.62 if input.aim else 1.0)
	input.look += Vector2(v.x, v.y * (-1.0 if Settings.invert_y else 1.0))


func _process(delta: float) -> void:
	if input == null or player == null:
		return
	if not player.control:
		queue_redraw()
		return
	var m := Vector2(Input.get_axis(&"ui_left", &"ui_right"), Input.get_axis(&"ui_down", &"ui_up"))
	var k := Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S)))
	var keys := k != Vector2.ZERO
	if keys:
		m = k
	if _stick >= 0:
		m = Vector2(_knob.x, -_knob.y) / STICK
		m = Vector2.ZERO if m.length() < 0.14 else m
	var pad := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if pad.length() > 0.16:
		_look_by(pad * pad.length() * delta * 3.0)
	if get_meta("bot", false):
		return
	input.move = m.limit_length(1.0)
	keys = keys and _stick < 0
	input.rush = keys and Input.is_physical_key_pressed(KEY_SHIFT)
	input.sprint = not keys or input.rush
	var firing := _mouse_fire or Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) > 0.5
	var using := Input.is_physical_key_pressed(KEY_E) or Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_UP)
	for b in _btns:
		if b.id == "fire" and b.finger >= 0:
			firing = true
		if b.id == "grab" and b.finger >= 0:
			using = true
	input.use = using
	input.fire = firing
	input.aim = _aim_toggle or _mouse_aim or Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT) > 0.5
	queue_redraw()


# ------------------------------------------------------------ drawing
func _draw() -> void:
	if not visible_touch or player == null or not player.control or (not player.alive and player.offer.is_empty()):
		return
	var o := _origin if _stick >= 0 else _home()
	var a := 0.9 if _stick >= 0 else 0.45
	draw_circle(o, STICK * 1.12, Color(0.02, 0.03, 0.04, 0.28 * a), true, -1, true)
	draw_arc(o, STICK * 1.12, 0, TAU, 48, Color(1, 1, 1, 0.30 * a), 2.0, true)
	var kn := _knob.limit_length(STICK)
	if kn.length() > STICK * 0.9:
		var g := kn.angle()
		draw_arc(o, STICK * 1.12, g - 0.45, g + 0.45, 16, UIKit.EMBER, 5.0, true)
	draw_circle(o + kn, 40, Color(0.92, 0.93, 0.95, 0.42 * a + 0.1), true, -1, true)
	draw_arc(o + kn, 40, 0, TAU, 32, Color(1, 1, 1, 0.55 * a), 2.0, true)
	for b in _btns:
		if _hidden(b):
			continue
		var c := _at(b)
		var on := b.finger >= 0 or (b.id == "aim" and _aim_toggle)
		var fill := Color(UIKit.EMBER, 0.62) if on else (Color(0.55, 0.13, 0.03, 0.55) if b.id == "fire" else Color(0.03, 0.04, 0.06, 0.48))
		draw_circle(c, _radius(b), fill, true, -1, true)
		draw_arc(c, _radius(b), 0, TAU, 48, Color(1, 0.62, 0.35, 0.85) if b.id == "fire" else Color(1, 1, 1, 0.34), 2.5, true)
		_icon(b, c)


func _icon(b: Btn, c: Vector2) -> void:
	var w := Color(1, 1, 1, 0.94)
	var r := _radius(b)
	match b.id:
		"fire":
			for i in 3:
				var x := c + Vector2((i - 1) * r * 0.32, 0)
				draw_rect(Rect2(x + Vector2(-r * 0.10, -r * 0.05), Vector2(r * 0.20, r * 0.38)), w)
				draw_colored_polygon(PackedVector2Array([x + Vector2(-r * 0.10, -r * 0.09), x + Vector2(-r * 0.07, -r * 0.27), x + Vector2(0, -r * 0.38), x + Vector2(r * 0.07, -r * 0.27), x + Vector2(r * 0.10, -r * 0.09)]), w)
		"aim":
			draw_arc(c, r * 0.40, 0, TAU, 32, w, 3.0, true)
			for i in 4:
				var d := Vector2.from_angle(i * PI * 0.5)
				draw_line(c + d * r * 0.24, c + d * r * 0.62, w, 3.0, true)
		"dodge":
			for i in 3:
				var x := c + Vector2((i - 1) * r * 0.30 - r * 0.08, 0)
				draw_polyline(PackedVector2Array([x + Vector2(-r * 0.10, -r * 0.30), x + Vector2(r * 0.18, 0), x + Vector2(-r * 0.10, r * 0.30)]), Color(1, 1, 1, 0.4 + 0.27 * i), 4.0, true)
			if player._dodge_cd > 0.0:
				draw_arc(c, r * 0.92, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - player._dodge_cd / (1.15 * player.dodge_cooldown_mult)), 40, UIKit.EMBER, 5.0, true)
		"reload":
			draw_arc(c, r * 0.42, -0.4, PI * 1.35, 28, w, 4.0, true)
			var e := c + Vector2.from_angle(-0.4) * r * 0.42
			draw_colored_polygon(PackedVector2Array([e + Vector2(-r * 0.20, -r * 0.02), e + Vector2(r * 0.18, -r * 0.04), e + Vector2(r * 0.02, -r * 0.32)]), w)
			if player.arsenal.reloading > 0.0:
				var d := player.arsenal.current().data
				draw_arc(c, r * 0.92, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - player.arsenal.reloading / (d.reload_time * player.arsenal.reload_mult)), 40, UIKit.EMBER, 5.0, true)
		"grab":                                       # a hand closing: arrow into a tray
			draw_line(c + Vector2(0, -r * 0.45), c + Vector2(0, r * 0.12), w, 5.0, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.24, r * 0.02), c + Vector2(r * 0.24, r * 0.02), c + Vector2(0, r * 0.28)]), w)
			draw_polyline(PackedVector2Array([c + Vector2(-r * 0.42, r * 0.18), c + Vector2(-r * 0.42, r * 0.44), c + Vector2(r * 0.42, r * 0.44), c + Vector2(r * 0.42, r * 0.18)]), w, 4.0, true)
		"heal":
			draw_rect(Rect2(c - Vector2(r * 0.42, r * 0.13), Vector2(r * 0.84, r * 0.26)), UIKit.GOOD)
			draw_rect(Rect2(c - Vector2(r * 0.13, r * 0.42), Vector2(r * 0.26, r * 0.84)), UIKit.GOOD)
		"swap":
			for s: float in [-1.0, 1.0]:
				var y := c.y + s * r * 0.17
				draw_line(Vector2(c.x - r * 0.38, y), Vector2(c.x + r * 0.38, y), w, 3.5, true)
				var t := Vector2(c.x + s * r * 0.44, y)
				draw_colored_polygon(PackedVector2Array([t, t + Vector2(-s * r * 0.26, -r * 0.17), t + Vector2(-s * r * 0.26, r * 0.17)]), w)
