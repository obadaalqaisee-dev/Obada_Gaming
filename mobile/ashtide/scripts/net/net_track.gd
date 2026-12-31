class_name NetTrack
extends RefCounted
## Where someone on another phone was, moment by moment. Shown a tenth of a second late so gaps in the
## Wi-Fi are filled between two known places instead of guessed.

const LATE := 0.10
const KEEP := 24

var _b: Array[Array] = []          ## [time, pos, yaw, pitch, flags, gun]
var _off := 0.0
var _has := false


static func clock() -> float:
	return Time.get_ticks_usec() / 1000000.0


func clear() -> void:
	_b.clear()
	_has = false


func push(t: float, pos: Vector3, yaw: float, pitch: float, flags: int, gun: int) -> void:
	if not _b.is_empty() and t <= float(_b[-1][0]):
		return
	var o := t - clock()
	if not _has or absf(o - _off) > 0.5:
		_off = o
		_has = true
	else:                              # follow the quickest arrivals; late packets barely move it
		_off = lerpf(_off, o, 0.25 if o > _off else 0.02)
	_b.append([t, pos, yaw, pitch, flags, gun])
	if _b.size() > KEEP:
		_b.pop_front()


func has_any() -> bool:
	return not _b.is_empty()


## The last thing heard, without waiting for it to be shown.
func newest() -> Vector3:
	return _b[-1][1]


func flags() -> int:
	return 0 if _b.is_empty() else int(_b[-1][4])


## The sender's time that is on screen right now.
func shown() -> float:
	return clock() + _off - LATE


## [pos, yaw, pitch, flags, gun, velocity], or empty before anything arrived.
func sample() -> Array:
	if _b.is_empty():
		return []
	var t := shown()
	for i in range(_b.size() - 1, 0, -1):
		var a: Array = _b[i - 1]
		var b: Array = _b[i]
		if t >= float(a[0]):
			var span := maxf(0.001, float(b[0]) - float(a[0]))
			var k := clampf((t - float(a[0])) / span, 0.0, 1.0 + minf(1.0, 0.08 / span))     # a short guess past the newest
			var v: Vector3 = (b[1] - a[1]) / span
			return [(a[1] as Vector3) + v * span * k, lerp_angle(a[2], b[2], minf(k, 1.0)), lerpf(a[3], b[3], minf(k, 1.0)), b[4], b[5], v if k <= 1.0 else v * 0.5]
	var f: Array = _b[0]
	return [f[1], f[2], f[3], f[4], f[5], Vector3.ZERO]
