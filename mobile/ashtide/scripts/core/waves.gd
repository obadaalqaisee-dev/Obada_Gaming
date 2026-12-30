class_name Waves
## The night's schedule. Counts per kind, spawn rhythm and difficulty multipliers.

const KINDS: Array[String] = ["drifter", "sprinter", "spitter", "hulk"]
const LIST: Array[Dictionary] = [
	{"drifter": 9, "gap": 1.5, "rise": 0.15, "health": 0.9, "say": "SAY_1", "rest": 11.0},
	{"drifter": 9, "sprinter": 5, "gap": 1.25, "rise": 0.3, "health": 1.0, "say": "SAY_2", "rest": 12.0},
	{"drifter": 12, "sprinter": 7, "spitter": 2, "gap": 1.0, "rise": 0.4, "health": 1.05, "say": "SAY_3", "rest": 12.0},
	{"drifter": 12, "sprinter": 8, "spitter": 3, "hulk": 1, "gap": 0.95, "rise": 0.4, "health": 1.12, "say": "SAY_4", "rest": 14.0},
	{"drifter": 16, "sprinter": 13, "spitter": 4, "hulk": 2, "gap": 0.75, "rise": 0.5, "health": 1.2, "say": "SAY_5", "rest": 0.0},
]


## Expands a wave into a shuffled spawn order with the hulks in the back half.
static func order(i: int) -> Array[StringName]:
	var w := LIST[i]
	var out: Array[StringName] = []
	for k: String in ["drifter", "sprinter", "spitter"]:
		for n in int(w.get(k, 0)):
			out.append(StringName(k))
	out.shuffle()
	for n in int(w.get("hulk", 0)):
		out.insert(int(out.size() * (0.45 + 0.35 * n)), &"hulk")
	return out
