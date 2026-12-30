class_name ExplosiveBarrel
extends StaticBody3D
## Fuel drum: burns for a moment after enough damage, then blows up and can chain to its neighbours.

signal exploded(at: Vector3)

var health := 45.0
var fuse := -1.0
var dead := false
var last_by: Player            ## whoever set it off gets the credit


func _init() -> void:
	collision_layer = 1
	collision_mask = 0
	add_to_group("barrels")


func _ready() -> void:
	var c := CollisionShape3D.new()
	var s := CylinderShape3D.new()
	s.radius = 0.32
	s.height = 0.9
	c.shape = s
	c.position.y = 0.45
	add_child(c)


func hurt(amount: float, by: Player = null) -> void:
	if dead:
		return
	if by and fuse < 0.0:
		last_by = by
	health -= amount
	if health <= 0.0 and fuse < 0.0:
		fuse = 0.12


func _physics_process(delta: float) -> void:
	if fuse < 0.0 or dead:
		return
	fuse -= delta
	if fuse <= 0.0:
		burst()
		exploded.emit(global_position)


func burst() -> void:
	dead = true
	visible = false
	collision_layer = 0
	remove_from_group("barrels")


func respawn() -> void:
	if not dead:
		return
	dead = false
	last_by = null
	health = 45.0
	fuse = -1.0
	visible = true
	collision_layer = 1
	add_to_group("barrels")
