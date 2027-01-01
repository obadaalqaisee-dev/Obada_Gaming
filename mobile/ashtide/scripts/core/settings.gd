extends Node
## Persistent options, quality presets, device detection and the adaptive resolution governor.

signal changed

const PATH := "user://settings.cfg"
const PRESETS := ["low", "medium", "high", "ultra"]
## Internal 3D heights (short side of the screen, in pixels). 2160 is only offered on 4K panels.
const HEIGHTS := [540, 720, 900, 1080, 1440, 2160]
const TABLE := {
	"low": {"height": 540, "shadow": 0, "msaa": 0, "glow": false, "particles": 0.3, "alive": 9, "lights": 3, "probe": false, "lod": 5.0, "beams": false},
	"medium": {"height": 720, "shadow": 1024, "msaa": 0, "glow": true, "particles": 0.5, "alive": 12, "lights": 4, "probe": false, "lod": 3.0, "beams": true},
	"high": {"height": 900, "shadow": 2048, "msaa": 0, "glow": true, "particles": 0.9, "alive": 15, "lights": 12, "probe": true, "lod": 1.2, "beams": true},
	"ultra": {"height": 1440, "shadow": 4096, "msaa": 2, "glow": true, "particles": 1.3, "alive": 20, "lights": 16, "probe": true, "lod": 0.8, "beams": true},
}

var quality := ""
var height := 0              ## 0 follows the preset
var fps_cap := 60           ## 0 is unlimited (PC only)
var fullscreen := true       ## PC only, like vsync
var vsync := true
var adaptive := true
var sensitivity := 1.0
var auto_fire := false
var difficulty := "easy"
var tuned := 0               ## last round of defaults this device has received
var auto_quality := true     ## step the graphics down a level when lower resolution is not enough
var aim_assist := true
var vibration := true
var camera_shake := 1.0
var calm_scares := false     ## softer jump scares: no lunge, no shake, quieter hits
var button_scale := 1.0      ## size of the touch buttons
var muted := false
var play_intro := true       ## the opening with the name; the story after it always plays
var launch_story := true     ## not saved: tests and captures go straight to the menu
var seen_story := false
var chapter := 0             ## furthest story chapter open; 4 once the story is finished
var coop := true             ## the night with the friend, or alone
var device := ""             ## random, only to recognise a phone that comes back to the same room
var nick := ""               ## name shown to friends in a shared room
var hero := "faris"           ## see Heroes.ALL
var primary := "rifle"       ## the long gun a fight starts with
var room := {}               ## last room set up on this device
var show_fps := false
var brightness := 1.0
var invert_y := false
var music := 0.7
var effects := 1.0
var language := ""
var voice_lang := ""          ## language of the voices on the radio, where both were recorded
var radio_voice := true      ## hear the commander and Nora; their subtitles stay
var mates := 2               ## friends beside you in survival
var best_survival := 0       ## furthest wave
var best_defense := 0        ## fullest batteries, percent
var best_mission := 0        ## quickest success, seconds
var siege_mode := "survival" ## one of SIEGES
const SIEGES := ["survival", "defense", "mission"]
var best_score := 0
var best_wave := 0
var wins := 0

var persist := true          ## tests turn this off
var scale_now := 1.0         ## live 3D scale chosen by the governor
var preparing := false       ## a map is being made ready behind the loading picture
var _acc := 0.0
var _frames := 0
var _good := 0.0
var _ceiling := 1.0
var _warm := 0.0
var _slow := 0.0             ## seconds spent too slow with the resolution already at its floor


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_file()
	if "--windowed" in OS.get_cmdline_user_args():
		fullscreen = false
	if desktop() and not web():
		get_window().min_size = Vector2i(960, 540)
	get_window().size_changed.connect(_rescale)
	if difficulty not in Difficulty.LEVELS:
		difficulty = "easy"
	if tuned < 1:                                # 0.6: lighter graphics and easier shooting for everyone once
		tuned = 1
		auto_fire = phone()
		if OS.has_feature("mobile"):
			quality = ""
			height = 0
	if tuned < 2:                                # 0.8: shooting made easier again, so everyone starts from it
		tuned = 2
		aim_assist = true
		difficulty = "easy"
		adaptive = true
		auto_quality = true
	if device == "":
		device = "%08x%08x" % [randi(), randi()]
		save_file.call_deferred()
	if quality not in PRESETS:
		quality = detect_quality()
	if language == "":
		language = "ar" if OS.get_locale_language() == "ar" else "en"
	if voice_lang not in ["ar", "en"]:
		voice_lang = language
	mates = clampi(mates, 1, 3)
	if siege_mode not in SIEGES:
		siege_mode = "survival"
	apply()


## Keyboard and mouse at hand: a PC, or a browser on one.
func desktop() -> bool:
	return not phone()


## A touch screen, as an app or in a browser. An iPad's browser says it is a Mac, so it is asked about touch too.
func phone() -> bool:
	return OS.has_feature("mobile") or web() and (OS.has_feature("web_android") or OS.has_feature("web_ios")
		or OS.has_feature("web_macos") and DisplayServer.is_touchscreen_available())


## In a browser the page owns the window, the frame rate and the way out.
func web() -> bool:
	return OS.has_feature("web")


func preset() -> Dictionary:
	return TABLE[quality]


func native_height() -> int:
	var s := DisplayServer.window_get_size()
	return maxi(1, mini(s.x, s.y))


## Resolutions this screen can actually show. Rendering above the panel is never offered.
func available_heights() -> Array[int]:
	var out: Array[int] = [0]
	for h: int in HEIGHTS:
		if h <= native_height():
			out.append(h)
	return out


func target_height() -> int:
	var h: int = height if height > 0 else preset().height
	return mini(h, native_height())


func detect_quality() -> String:
	if web():                                    # browsers hide the graphics card; the governor lowers it further if needed
		return "low" if phone() else "medium"
	if desktop():                                # a laptop's built-in graphics are about as strong as a good phone's
		match RenderingServer.get_video_adapter_type():
			RenderingDevice.DEVICE_TYPE_DISCRETE_GPU: return "high"
			RenderingDevice.DEVICE_TYPE_CPU: return "low"
		return "medium"
	var gpu := RenderingServer.get_video_adapter_name().to_lower()
	var ram_gb: float = float(OS.get_memory_info().get("physical", 0)) / 1073741824.0
	var tier := 1
	if ram_gb > 0.0 and ram_gb < 3.6:
		tier = 0
	elif ram_gb > 11.0:
		tier = 2
	var re := RegEx.create_from_string("adreno \\(tm\\) (\\d+)|mali-g(\\d+)|immortalis-g(\\d+)|xclipse (\\d+)")
	var m := re.search(gpu)
	if m:
		var adreno := m.get_string(1).to_int()
		var mali := m.get_string(2).to_int()
		if adreno >= 830 or m.get_string(3) != "":
			tier = maxi(tier, 2)
		elif adreno > 0 and adreno < 640 or mali > 0 and mali < 78:
			tier = 0
		elif adreno >= 730 or (mali >= 710 and mali < 1000):
			tier = clampi(tier, 1, 2)
		else:
			tier = mini(tier, 1)
	return PRESETS[tier]


func apply() -> void:
	Engine.max_fps = fps_cap
	TranslationServer.set_locale(language)
	_apply_window()
	_rescale()
	var vp := get_viewport()
	var p := preset()
	vp.msaa_3d = p.msaa as Viewport.MSAA
	vp.mesh_lod_threshold = p.lod
	RenderingServer.directional_shadow_atlas_set_size(maxi(256, p.shadow), true)
	AudioServer.set_bus_mute(0, muted)
	for b: Array in [["Music", music], ["Effects", effects]]:
		var i := AudioServer.get_bus_index(b[0])
		if i >= 0:
			AudioServer.set_bus_volume_db(i, linear_to_db(maxf(0.0001, b[1])))
			AudioServer.set_bus_mute(i, b[1] <= 0.01)
	changed.emit()


func _apply_window() -> void:
	if not desktop() or web() or DisplayServer.get_name() == "headless" or Engine.is_embedded_in_editor():
		return
	var w := get_window()
	var full := w.mode == Window.MODE_FULLSCREEN or w.mode == Window.MODE_EXCLUSIVE_FULLSCREEN
	if full != fullscreen:
		w.mode = Window.MODE_FULLSCREEN if fullscreen else Window.MODE_WINDOWED
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)


func toggle_fullscreen() -> void:
	fullscreen = not fullscreen
	_apply_window()
	save_file()


## While a map is prepared its frames say nothing about this device's speed, so they must not lower the quality;
## and nobody sees them, so they are drawn small.
func prepare(on: bool) -> void:
	preparing = on
	_rescale()


## The 3D scale is relative to the window, so it is worked out again whenever that changes.
func _rescale() -> void:
	scale_now = base_scale()
	_ceiling = 1.0
	_good = 0.0
	_warm = 0.0
	_slow = 0.0
	get_viewport().scaling_3d_scale = 0.25 if preparing else scale_now


## Frame rate the governor defends. A cap above what the screen shows, or above 60 on a PC, must not cost resolution.
func _goal_fps() -> float:
	var f := float(fps_cap if fps_cap > 0 else 60)
	if desktop():
		f = minf(f, 60.0)
	var hz := DisplayServer.screen_get_refresh_rate()
	return minf(f, hz) if hz > 1.0 else f


func base_scale() -> float:
	return clampf(float(target_height()) / float(native_height()), 0.25, 1.0)


## Lowers the 3D resolution when frames run long and recovers slowly, which also keeps heat in check.
func _process(delta: float) -> void:
	_acc += delta
	_frames += 1
	if _acc < 0.5:
		return
	var ms := _acc / _frames * 1000.0
	_acc = 0.0
	_frames = 0
	if not adaptive or preparing or get_tree().paused:
		return
	_warm += 0.5
	if _warm < 1.5:
		return
	var goal := 1000.0 / _goal_fps()
	var base := base_scale()
	var ratio := scale_now / base
	if ms > goal * 1.15:
		_ceiling = maxf(0.6, minf(_ceiling, ratio))
		if ratio <= 0.56 and auto_quality:
			_slow += 0.5
			if _slow > 5.0 and PRESETS.find(quality) > 0:
				_slow = 0.0
				quality = PRESETS[PRESETS.find(quality) - 1]
				save_file()
				apply()
				return
		ratio = maxf(0.55, ratio - (0.15 if ms > goal * 1.5 else 0.07))
		_good = 0.0
	else:
		_good += 0.5
		_slow = 0.0
		if _good > 6.0 and ratio < _ceiling:
			ratio = minf(_ceiling, ratio + 0.05)
			_good = 0.0
		elif _good > 45.0:
			_ceiling = minf(1.0, _ceiling + 0.05)
			_good = 0.0
	var s := base * ratio
	if absf(s - scale_now) > 0.004:
		scale_now = s
		get_viewport().scaling_3d_scale = s


func buzz(ms: int) -> void:
	if vibration and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)


const KEYS := ["quality", "height", "fps_cap", "fullscreen", "vsync", "adaptive", "sensitivity", "auto_fire", "difficulty", "tuned", "auto_quality", "aim_assist", "vibration", "camera_shake", "calm_scares", "button_scale", "muted", "play_intro", "seen_story", "chapter", "coop", "device", "nick", "hero", "primary", "room", "show_fps", "brightness",
	"invert_y", "music", "effects", "language", "voice_lang", "radio_voice", "mates", "best_survival", "best_defense", "best_mission", "siege_mode", "best_score", "best_wave", "wins"]


func load_file() -> void:
	var c := ConfigFile.new()
	if c.load(PATH) != OK:
		return
	for k: String in KEYS:
		var v: Variant = c.get_value("ashtide", k, get(k))
		if typeof(v) == typeof(get(k)):
			set(k, v)
	hero = Heroes.valid(hero)
	if primary not in Arsenal.PRIMARIES:
		primary = "rifle"
	if height not in HEIGHTS:
		height = 0


func save_file() -> void:
	if not persist:
		return
	var c := ConfigFile.new()
	for k: String in KEYS:
		c.set_value("ashtide", k, get(k))
	c.save(PATH)
