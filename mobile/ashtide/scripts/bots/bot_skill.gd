class_name BotSkill
extends Resource
## How good a bot is. Bots obey the same ammo, recoil, reload and movement rules as people.

@export var id: StringName
@export var reaction := 0.42            ## seconds from seeing someone clearly to acting on it
@export var view_range := 38.0
@export var view_angle := 62.0          ## half angle in degrees
@export var hearing := 1.0              ## multiplies how far noises carry
@export var turn_speed := 5.5           ## radians per second at most
@export var aim_error := 2.6            ## degrees of wander once settled
@export var settle_time := 0.9          ## seconds for the first, larger error to shrink
@export var recoil_control := 0.6
@export var head_chance := 0.12
@export var burst := Vector2i(3, 6)
@export var burst_pause := Vector2(0.35, 0.8)
@export var strafe := 0.7               ## 0 stands still in a fight, 1 keeps moving
@export var dodge_chance := 0.15
@export var teamwork := 0.7             ## how quickly sightings reach the rest of the crew
