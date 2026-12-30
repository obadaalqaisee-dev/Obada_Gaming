class_name WeaponData
extends Resource
## Tuning for one weapon. Add a .tres in data/weapons and list it in Arsenal to ship a new gun.

@export var id: StringName
@export var name_key: String
@export var model: PackedScene
@export_enum("rifle", "pistol") var stance := "rifle"
@export var fire_anim: StringName
@export var reload_anim: StringName
@export var fire_sound: StringName
@export var damage := 20.0
@export var head_multiplier := 2.4
@export var pellets := 1
@export var rounds_per_minute := 600.0
@export var automatic := true
@export var magazine := 30
@export var reserve := 120
@export var infinite_reserve := false
@export var reload_time := 1.9
@export var spread_hip := 1.6
@export var spread_aim := 0.5
@export var spread_kick := 0.35
@export var recoil := 0.55
@export var range_m := 60.0
@export var falloff_start := 18.0
@export var knockback := 1.0
@export var muzzle := Vector3(0, 0.069, 0.67)
@export var hold_offset := Vector3.ZERO
@export var flash_scale := 1.0
@export var zoom_fov := 50.0             ## field of view when aiming
@export var move := 1.0                  ## how it changes walking speed
@export var ideal := Vector2(8, 19)      ## range in metres where bots like to use it
