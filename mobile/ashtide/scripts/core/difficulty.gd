class_name Difficulty
## One switch for how hard the fighting is. Applies to the night, the story and how shooting feels everywhere.

const LEVELS: Array[String] = ["easy", "normal", "hard"]
const TABLE := {
	# cone: how far from the target a shot is still pulled in (radians). pull: how strongly. follow: how much the view
	# keeps up with a target while firing. seek: holding fire turns the view to someone this far off the sights.
	# trigger: how close to the sights counts as on target for automatic fire. target: size of what counts as a hit. kick and spread scale the weapons.
	# siege: how many may press at once while the tug is on its way, on top of two for everyone standing.
	"easy": {"enemy_health": 0.72, "enemy_damage": 0.55, "crowd": 0.85, "regen": 0.65, "cone": 0.125, "pull": 0.95, "follow": 7.0, "seek": 0.9, "trigger": 0.055, "target": 1.35, "kick": 0.35, "spread": 0.55, "siege": 1, "bots": "easy"},
	"normal": {"enemy_health": 1.0, "enemy_damage": 0.85, "crowd": 1.0, "regen": 0.45, "cone": 0.075, "pull": 0.80, "follow": 3.0, "seek": 0.35, "trigger": 0.025, "target": 1.1, "kick": 0.7, "spread": 0.8, "siege": 3, "bots": "normal"},
	"hard": {"enemy_health": 1.0, "enemy_damage": 1.0, "crowd": 1.0, "regen": 0.35, "cone": 0.045, "pull": 0.65, "follow": 0.0, "seek": 0.0, "trigger": 0.0, "target": 1.0, "kick": 1.0, "spread": 1.0, "siege": 5, "bots": "hard"},
}


## Between phones everyone shoots with the same help, whatever each has chosen for himself.
static var shared := false
const FAIR := {"seek": 0.3}


## How strong the Ashen are. In a shared siege the room says, whatever each phone is set to.
static var room := ""


static func level() -> String:
	return room if room in LEVELS else Settings.difficulty


static func foes() -> Dictionary:
	return TABLE[level()]


static func now() -> Dictionary:
	return TABLE.easy.merged(FAIR, true) if shared else TABLE[Settings.difficulty]
