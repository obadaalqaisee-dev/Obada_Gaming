class_name Campaign
## The story as data: which scene opens a chapter and which fight follows it. main.gd plays it.

const CHAPTERS: Array[Dictionary] = [
	{"name": "CH_1", "brief": "CH_1_D", "fight": "tdm", "limit": 20, "minutes": 3, "say": "C_1"},
	{"name": "CH_2", "brief": "CH_2_D", "fight": "domination", "limit": 75, "minutes": 3, "say": "C_2", "map": "souk"},
	{"name": "CH_3", "brief": "CH_3_D", "fight": "night", "say": "N_1"},
	{"name": "CH_4", "brief": "CH_4_D", "fight": "finale", "say": ""},
]


static func scene(n: int) -> Callable:
	match n:
		0: return Quarrel.create
		2: return Eruption.create
		3: return Secret.create
	return Callable()


static func is_room(n: int) -> bool:
	return CHAPTERS[n].fight in RoomConfig.MODES


## The room a crew chapter is fought in. The bots stay at a level that lets the story move on.
static func room(n: int, hero: String) -> RoomConfig:
	var c := RoomConfig.new()
	c.set_mode(CHAPTERS[n].fight)
	c.limit = CHAPTERS[n].limit
	c.minutes = CHAPTERS[n].minutes
	c.skill = Difficulty.now().bots
	c.hero = lead(hero)
	c.gun = Settings.primary
	c.map = CHAPTERS[n].get("map", "quay7")
	c.team = 0 if c.hero == "faris" else 1          # Obada keeps the light, Younis the fuel
	return c


## The story belongs to the two friends, whoever is picked for the other modes.
static func lead(hero: String) -> String:
	return hero if hero in ["faris", "ziad"] else "faris"
