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
