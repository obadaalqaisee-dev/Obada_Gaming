extends Node
## Sound bank with voice pools, so combat never allocates players.

const DIR := "res://assets/audio/"
const VOICES_3D := 20
const VOICES_2D := 8

var _bank := {}
var _p3: Array[AudioStreamPlayer3D] = []
var _p2: Array[AudioStreamPlayer] = []
var _i3 := 0
var _i2 := 0
var _music := {}
var _last := {}
var silent := false            ## sped-up tests: no placed sounds, no music fades. Godot 4.7.2 frees their mix data too early, see docs/SURVIVAL.md


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for b: String in ["Music", "Effects"]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, &"Master")
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -0.6
	AudioServer.add_bus_effect(0, lim)
	for i in VOICES_3D:
		var p := AudioStreamPlayer3D.new()
		p.bus = &"Effects"
		p.unit_size = 7.0
		p.max_distance = 70.0
		p.attenuation_filter_cutoff_hz = 7000.0
		add_child(p)
		_p3.append(p)
	for i in VOICES_2D:
		var p := AudioStreamPlayer.new()
		p.bus = &"Effects"
		add_child(p)
		_p2.append(p)


func stream(n: StringName) -> AudioStream:
	if not _bank.has(n):
		var path := DIR + String(n) + ".ogg"
		_bank[n] = load(path) if ResourceLoader.exists(path) else null
		if _bank[n] == null:
			push_warning("missing sound " + path)
	return _bank[n]


## Any numbered variant: any("zombie", 5) plays zombie_1..zombie_5
func variant(prefix: String, count: int, first := 1) -> StringName:
	return StringName("%s_%d" % [prefix, first + randi() % count])


func play(n: StringName, db := 0.0, pitch := 1.0) -> void:
	var s := stream(n)
	if s == null or silent:
		return
	var p := _p2[_i2]
	_i2 = (_i2 + 1) % VOICES_2D
	p.stream = s
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()


func at(n: StringName, pos: Vector3, db := 0.0, pitch := 1.0, min_gap := 0.0) -> void:
	if min_gap > 0.0:
		var now := Time.get_ticks_msec()
		if now - int(_last.get(n, -99999)) < min_gap * 1000.0:
			return
		_last[n] = now
	var s := stream(n)
	if s == null or silent:
		return
	var p := _p3[_i3]
	_i3 = (_i3 + 1) % VOICES_3D
	p.stream = s
	p.volume_db = db
	p.pitch_scale = pitch
	p.position = pos
	p.play()


## The recording of a line of text, or null when it is not voiced. "SAY_1" is voice_say1.
func voice(key: String) -> AudioStream:
	var n := voice_name(key)
	return stream(n) if n != &"" else null


## The Arabic recording when that is the language of the voices and there is one, else the English. Empty for neither.
func voice_name(key: String) -> StringName:
	var n := key.to_lower().replace("_", "")
	if n.begins_with("sv"):                      # a character's own version: SV_MEDIC1_faris is voice_svmedic1_faris
		for who: String in Heroes.ALL:
			if n.ends_with(who):
				n = n.trim_suffix(who) + "_" + who
	for v: String in (["voice_ar_" + n, "voice_" + n] if Settings.voice_lang == "ar" else ["voice_" + n]):
		if ResourceLoader.exists(DIR + v + ".ogg"):
			return StringName(v)
	return &""


## Cuts every one-shot at once.
func hush() -> void:
	for p in _p2:
		p.stop()
	for p in _p3:
		p.stop()


func loop(n: StringName) -> AudioStream:
	var s := stream(n)
	if s is AudioStreamOggVorbis:
		s.loop = true
	return s


## Cross-fades the layered score. weights: {"music_menu": 1.0, "music_combat": 0.4}
func score(weights: Dictionary, time := 2.5) -> void:
	if silent:
		return
	for n: StringName in weights:
		if not _music.has(n):
			var p := AudioStreamPlayer.new()
			p.stream = loop(n)
			p.bus = &"Music"
			p.volume_db = -60.0
			add_child(p)
			_music[n] = p
	for n: StringName in _music:
		var p: AudioStreamPlayer = _music[n]
		var w: float = weights.get(n, 0.0)
		if w > 0.0 and not p.playing:
			p.play()
		var tw := create_tween()
		tw.tween_property(p, "volume_db", linear_to_db(maxf(w, 0.001)), time)
		if w <= 0.0:
			tw.tween_callback(p.stop)
