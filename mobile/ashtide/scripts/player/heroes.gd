class_name Heroes
## Who the player can be. id = character model, value = name key in Loc. Add a line here to offer another.

const ALL := {"faris": "HERO_FARIS", "ziad": "HERO_ZIAD", "layth": "LAYTH"}


static func valid(id: String) -> String:
	return id if ALL.has(id) else "faris"


static func name_key(id: String) -> String:
	return ALL[valid(id)]


## The old friend who leads the other crew.
static func rival(id: String) -> String:
	return "ziad" if valid(id) == "faris" else "faris"
