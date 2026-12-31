class_name ModeData
extends Resource
## Tuning for one arena mode. The rules script holds the logic; numbers live here.

@export var id: StringName
@export var name_key: String
@export var brief_key: String           ## one line shown in the room and at the start
@export var rules: GDScript
@export var minute_choices: Array[int] = [3, 5, 8]
@export var default_minutes := 5
@export var limit_choices: Array[int] = [15, 25, 40]
@export var default_limit := 25
@export var duel := false               ## one against one; between phones no bot ever takes a seat
@export var respawn_time := 4.0
@export var spawn_shield := 1.8
@export var damage_scale := 0.72        ## weapon damage between people; the Ashen are unaffected
@export_group("Zones")
@export var uses_points := false
@export var capture_time := 6.0         ## seconds for one person to turn a neutral zone
@export var score_interval := 1.5       ## seconds per point for each held zone
