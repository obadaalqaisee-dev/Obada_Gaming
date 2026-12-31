class_name EnemyData
extends Resource
## Tuning for one kind of Ashen.

@export var id: StringName
@export var models: Array[PackedScene] = []
@export var health := 90.0
@export var speed := 1.6
@export var walk_anims: Array[StringName] = [&"walk_a"]
## Ground speed in m/s at which the walk clip plays without foot sliding.
@export var anim_speed := 0.8
@export var damage := 12.0
@export var reach := 1.5
@export var attack_anims: Array[StringName] = [&"attack_a", &"attack_b"]
@export var attack_time := 1.0
@export var attack_hit_at := 0.46
@export var attack_cooldown := 0.35
@export var radius := 0.34
@export var height := 1.75
@export var score := 100
@export var stagger_at := 45.0
@export var heat := 0.0
@export var boss := false
@export var name_key := "HULK"          ## shown over the health bar of a boss

@export_group("Senses")
@export var view_range := 24.0
@export var view_angle := 75.0          ## half angle in degrees
@export var hearing := 1.0              ## multiplies how far noises carry
@export var flank_chance := 0.35        ## share of this kind that circles instead of walking straight in

@export_group("Ranged")
@export var ranged := false             ## keeps its distance and throws embers
@export var keep := Vector2(8.0, 14.0)  ## distance it tries to hold
@export var throw_damage := 14.0
@export var throw_speed := 12.0
@export var burn_time := 3.0

@export_group("Call")
@export var calls := false              ## stops to call the dead up; hurts double while it does
@export var call_every := 12.0

@export_group("Charge")
@export var charges := false            ## roars, then rushes in a straight line
@export var charge_speed := 6.4
@export var charge_time := 1.35
@export var charge_every := 9.0
