class_name Difficulty
## One switch for how hard the fighting is. Applies to the night, the story and how shooting feels everywhere.

const LEVELS: Array[String] = ["easy", "normal", "hard"]
const TABLE := {
	# cone: how far from the target a shot is still pulled in (radians). pull: how strongly. follow: how much the view
	# keeps up with a target while firing. target: size of what counts as a hit. kick and spread scale the weapons.
	"easy": {"enemy_health": 0.72, "enemy_damage": 0.55, "crowd": 0.85, "regen": 0.65, "cone": 0.125, "pull": 0.95, "follow": 4.5, "target": 1.35, "kick": 0.35, "spread": 0.55, "bots": "easy"},
	"normal": {"enemy_health": 1.0, "enemy_damage": 0.85, "crowd": 1.0, "regen": 0.45, "cone": 0.075, "pull": 0.80, "follow": 2.0, "target": 1.1, "kick": 0.7, "spread": 0.8, "bots": "normal"},
	"hard": {"enemy_health": 1.0, "enemy_damage": 1.0, "crowd": 1.0, "regen": 0.35, "cone": 0.045, "pull": 0.65, "follow": 0.0, "target": 1.0, "kick": 1.0, "spread": 1.0, "bots": "hard"},
}


static func now() -> Dictionary:
	return TABLE[Settings.difficulty]
