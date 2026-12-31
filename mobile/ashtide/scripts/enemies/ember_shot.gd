class_name EmberShot
extends Node3D
## A lobbed ember: slow enough to walk away from, and it leaves the ground burning for a moment.

const GRAVITY := 11.0
const POOL := 1.5
const TICK := 0.4

var fx: FX
var victims: Array[Player] = []      ## who it can hurt
var velocity := Vector3.ZERO
var damage := 14.0
var burn := 3.0
var _burning := false
var _tick := 0.0
var _light: OmniLight3D
var _ball: MeshInstance3D
var _pool: MeshInstance3D


## Velocity that lands on a point after flying at roughly the given ground speed.
static func aim(from: Vector3, to: Vector3, speed: float) -> Vector3:
	var flat := Vector3(to.x - from.x, 0, to.z - from.z)
	var t := maxf(0.35, flat.length() / speed)
	return flat / t + Vector3.UP * ((to.y - from.y) / t + 0.5 * GRAVITY * t)


func _ready() -> void:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = load("res://assets/textures/glow.png")
	m.albedo_color = Color(1.0, 0.5, 0.14)
	var q := QuadMesh.new()
	q.size = Vector2(0.75, 0.75)
	q.material = m
	_ball = MeshInstance3D.new()
	_ball.mesh = q
	_ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ball)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.45, 0.12)
	_light.light_energy = 2.2
	_light.omni_range = 5.0
	add_child(_light)


func _physics_process(delta: float) -> void:
	if _burning:
		_burn(delta)
		return
	velocity.y -= GRAVITY * delta
	var from := global_position
	var to := from + velocity * delta
	for p in victims:
		if p.alive and Geometry3D.get_closest_point_to_segment(p.global_position + Vector3.UP * 1.0, from, to).distance_to(p.global_position + Vector3.UP * 1.0) < 0.62:
			p.hurt(damage, from)
			_land(p.global_position)
			return
	var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
	if h:
		_land(h.position)
		return
	global_position = to
	if to.y < -2.0:
		queue_free()


func _land(at: Vector3) -> void:
	_burning = true
	global_position = Vector3(at.x, 0.05, at.z) if at.y < 1.2 else at
	reset_physics_interpolation()
	_ball.visible = false
	fx.burst("ember", global_position + Vector3.UP * 0.1)
	fx.burst("spark", global_position + Vector3.UP * 0.1)
	Sfx.at(&"spit_burn", global_position, 0.0, randf_range(0.9, 1.1))
	if at.y >= 1.2:                         # broke on a wall: no pool
		burn = 0.25
		return
	fx.scorch(global_position, POOL * 2.0)
	_pool = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2.ONE * POOL * 2.3
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = load("res://assets/textures/ring.png")
	m.albedo_color = Color(1.0, 0.36, 0.08)
	pm.material = m
	_pool.mesh = pm
	_pool.position.y = 0.02
	_pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_pool)


func _burn(delta: float) -> void:
	burn -= delta
	_light.light_energy = 1.8 * clampf(burn, 0.0, 1.0)
	_tick -= delta
	if _tick <= 0.0 and _pool:
		_tick = TICK
		fx.burst("ember", global_position + Vector3(randf_range(-1, 1), 0.05, randf_range(-1, 1)))
		for p in victims:
			var d := p.global_position - global_position
			if p.alive and Vector2(d.x, d.z).length() < POOL:
				p.hurt(4.0, global_position)
	if burn <= 0.0:
		queue_free()
