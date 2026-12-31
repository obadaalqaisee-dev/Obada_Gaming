class_name GeneratorPost
extends Node3D
## The generator as something that can be attacked and mended. It stands where the map already put the model.

signal struck(health: float)
signal broken

const RADIUS := 0.95                    ## how close its attackers come

var full := 1000.0
var health := 1000.0
var quiet := 99.0                       ## seconds since the last blow
var _ring: MeshInstance3D
var _mat: StandardMaterial3D
var _light: OmniLight3D
var _smoke := 0.0
var _t := 0.0
var fx: FX


func _ready() -> void:
	var q := PlaneMesh.new()
	q.size = Vector2(5.2, 5.2)
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.albedo_texture = load("res://assets/textures/ring.png")
	q.material = _mat
	_ring = MeshInstance3D.new()
	_ring.mesh = q
	_ring.position.y = 0.04
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	_light = OmniLight3D.new()
	_light.position.y = 1.9
	_light.omni_range = 7.5
	add_child(_light)


func share() -> float:
	return clampf(health / full, 0.0, 1.0)


func hurt(amount: float) -> void:
	if health <= 0.0:
		return
	health = maxf(0.0, health - amount)
	show_blow()
	struck.emit(health)
	if health <= 0.0:
		if fx:
			fx.explode(global_position + Vector3.UP * 0.5, 2.0)
		broken.emit()


func show_blow() -> void:
	quiet = 0.0
	Sfx.at(Sfx.variant("metal", 3, 0), global_position + Vector3.UP * 0.6, 1.0, randf_range(0.8, 1.1), 0.15)
	if fx:
		fx.burst("spark", global_position + Vector3(randf_range(-0.4, 0.4), 0.8, randf_range(-0.4, 0.4)))


func mend(amount: float) -> void:
	health = minf(full, health + amount)


func _process(delta: float) -> void:
	_t += delta
	quiet += delta
	var k := share()
	var col := UIKit.BAD.lerp(Color(0.45, 0.85, 1.0), smoothstep(0.2, 0.7, k))
	var hit := maxf(0.0, 1.0 - quiet * 3.0)
	_mat.albedo_color = Color(col, 0.30 + 0.5 * hit)
	_light.light_color = col
	# the lamp stutters more the worse it runs
	_light.light_energy = 0.0 if health <= 0.0 else 2.4 * (1.0 if k > 0.5 or fmod(_t * 7.3, 1.0) > (0.5 - k) else 0.25)
	_smoke -= delta
	if _smoke <= 0.0 and k < 0.6 and fx:
		_smoke = 0.35 + k * 1.6
		fx.burst("dust" if k > 0.3 else "ash", global_position + Vector3.UP * 1.0)
