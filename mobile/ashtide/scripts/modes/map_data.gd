class_name MapData
extends Resource
## Where an arena match happens: spawns, zones and supplies for one map.

@export var id: StringName
@export var name_key: String
@export var spawns_a: Array[Vector3] = []
@export var spawns_b: Array[Vector3] = []
@export var points: Array[Vector3] = []
@export var point_keys: Array[String] = []
@export var point_radius := 3.2
@export var ammo: Array[Vector3] = []
@export var health: Array[Vector3] = []
@export var hot_spots: Array[Vector3] = []   ## places bots patrol when nobody is in sight
