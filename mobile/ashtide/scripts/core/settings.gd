extends Node
## Persistent options, quality presets, device detection and the adaptive resolution governor.

signal changed

const PATH := "user://settings.cfg"
const PRESETS := ["low", "medium", "high", "ultra"]
## Internal 3D heights (short side of the screen, in pixels). 2160 is only offered on 4K panels.
const HEIGHTS := [540, 720, 900, 1080, 1440, 2160]
## ssao, volumetric and ssr need the Forward+ renderer, so only desktop shows them.
const TABLE := {
	"low": {"height": 720, "shadow": 0, "msaa": 0, "glow": false, "particles": 0.35, "alive": 10, "lights": 3, "probe": false, "lod": 3.0, "beams": false, "ssao": false, "ssr": false, "volumetric": false},
	"medium": {"height": 900, "shadow": 1024, "msaa": 0, "glow": true, "particles": 0.65, "alive": 13, "lights": 6, "probe": true, "lod": 2.0, "beams": true, "ssao": false, "ssr": false, "volumetric": false},
	"high": {"height": 1080, "shadow": 2048, "msaa": 1, "glow": true, "particles": 1.0, "alive": 16, "lights": 12, "probe": true, "lod": 1.2, "beams": true, "ssao": true, "ssr": false, "volumetric": false},
	"ultra": {"height": 1440, "shadow": 4096, "msaa": 2, "glow": true, "particles": 1.3, "alive": 20, "lights": 16, "probe": true, "lod": 0.8, "beams": true, "ssao": true, "ssr": true, "volumetric": true},
}

var quality := ""
var height := 0              ## 0 follows the preset
var fps_cap := 60           ## 0 is unlimited (desktop only)
var fullscreen := true       ## desktop only, like vsync
var vsync := true
var adaptive := true
var sensitivity := 1.0
var auto_fire := false
var aim_assist := true
var vibration := true
var show_fps := false
var brightness := 1.0
var invert_y := false
var music := 0.7
var effects := 1.0
var language := ""
var best_score := 0
var best_wave := 0
var wins := 0

var persist := true          ## tests turn this off
var scale_now := 1.0         ## live 3D scale chosen by the governor
var _acc := 0.0
var _frames := 0
var _good := 0.0
var _ceiling := 1.0
var _warm := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if desktop():
		fps_cap = 0
		aim_assist = false       # a mouse does not need it; gamepad players can switch it on
	load_file()
	if "--windowed" in OS.get_cmdline_user_args():
		fullscreen = false
		persist = false
	if desktop():
		get_window().min_size = Vector2i(960, 540)
	get_window().size_changed.connect(_rescale)
	if quality not in PRESETS:
		quality = detect_quality()
	if language == "":
		language = "ar" if OS.get_locale_language() == "ar" else "en"
	apply()


func desktop() -> bool:
	return not OS.has_feature("mobile") and not OS.has_feature("web")


func forward_plus() -> bool:
	return RenderingServer.get_current_rendering_method() == "forward_plus"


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
	if desktop():
		match RenderingServer.get_video_adapter_type():
			RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU: return "medium"
			RenderingDevice.DEVICE_TYPE_CPU: return "low"
		return "high"
	var gpu := RenderingServer.get_video_adapter_name().to_lower()
	var ram_gb: float = float(OS.get_memory_info().get("physical", 0)) / 1073741824.0
	var tier := 1
	if ram_gb > 0.0 and ram_gb < 3.6:
		tier = 0
	elif ram_gb > 7.0:
		tier = 2
	var re := RegEx.create_from_string("adreno \\(tm\\) (\\d+)|mali-g(\\d+)|immortalis-g(\\d+)|xclipse (\\d+)")
	var m := re.search(gpu)
	if m:
		var adreno := m.get_string(1).to_int()
		var mali := m.get_string(2).to_int()
		if adreno >= 830 or m.get_string(3) != "":
			tier = maxi(tier, 2)
		elif adreno >= 700 or (mali >= 610 and mali < 1000):
			tier = clampi(tier, 1, 2)
		elif adreno > 0 and adreno < 620 or mali > 0 and mali < 60:
			tier = 0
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
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if forward_plus() else Viewport.SCALING_3D_MODE_BILINEAR
	RenderingServer.directional_shadow_atlas_set_size(maxi(256, p.shadow), true)
	for b: Array in [["Music", music], ["Effects", effects]]:
		var i := AudioServer.get_bus_index(b[0])
		if i >= 0:
			AudioServer.set_bus_volume_db(i, linear_to_db(maxf(0.0001, b[1])))
			AudioServer.set_bus_mute(i, b[1] <= 0.01)
	changed.emit()


func _apply_window() -> void:
	if not desktop() or DisplayServer.get_name() == "headless" or Engine.is_embedded_in_editor():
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


## The 3D scale is relative to the window, so it is worked out again whenever that changes.
func _rescale() -> void:
	scale_now = base_scale()
	_ceiling = 1.0
	_good = 0.0
	_warm = 0.0
	get_viewport().scaling_3d_scale = scale_now


## Frame rate the governor defends. A cap the screen or a desktop user cannot need must not cost resolution.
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
	if _acc < 1.0:
		return
	var ms := _acc / _frames * 1000.0
	_acc = 0.0
	_frames = 0
	if not adaptive or get_tree().paused:
		return
	_warm += 1.0
	if _warm < 4.0:
		return
	var goal := 1000.0 / _goal_fps()
	var base := base_scale()
	var ratio := scale_now / base
	if ms > goal * 1.15:
		_ceiling = maxf(0.6, minf(_ceiling, ratio))
		ratio = maxf(0.55, ratio - (0.10 if ms > goal * 1.5 else 0.05))
		_good = 0.0
	else:
		_good += 1.0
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


const KEYS := ["quality", "height", "fps_cap", "fullscreen", "vsync", "adaptive", "sensitivity", "auto_fire", "aim_assist", "vibration", "show_fps", "brightness",
	"invert_y", "music", "effects", "language", "best_score", "best_wave", "wins"]


func load_file() -> void:
	var c := ConfigFile.new()
	if c.load(PATH) != OK:
		return
	for k: String in KEYS:
		var v: Variant = c.get_value("ashtide", k, get(k))
		if typeof(v) == typeof(get(k)):
			set(k, v)
	if height not in HEIGHTS:
		height = 0


func save_file() -> void:
	if not persist:
		return
	var c := ConfigFile.new()
	for k: String in KEYS:
		c.set_value("ashtide", k, get(k))
	c.save(PATH)
