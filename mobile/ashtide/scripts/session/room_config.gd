class_name RoomConfig
extends RefCounted
## Everything that defines a room. Plain values only, so it can be saved or sent over a wire unchanged.

const MODES: Array[String] = ["tdm", "domination", "duel"]
const MAPS: Array[String] = ["quay7", "souk", "tunnels"]
const SIEGES: Array[String] = ["survival", "defense", "mission"]      ## one crew against the Ashen; shared rooms only
const SIEGE_MAP := "terminal"
const CREW := 4                          ## people and bots in a siege
const SKILLS: Array[String] = ["easy", "normal", "hard"]
const MAX_MATES := 3
const MAX_FOES := 4

var mode := "tdm"
var map := "quay7"
var skill := "easy"
var mates := 3            ## bots on the player's crew; 0 plays alone
var foes := 4             ## bots on the other crew
var minutes := 5
var limit := 35           ## score that ends the match
var gun := "rifle"         ## the long gun the player starts each life with
var hero := "faris"       ## who the player is, see Heroes.ALL
var team := 0             ## crew the player joins


func mode_data() -> ModeData:
	return load("res://data/modes/%s.tres" % mode)


## Everyone on one side.
func siege() -> bool:
	return mode in SIEGES


## Seats on a crew before anyone extra joins.
func crew_size(t: int) -> int:
	if siege():
		return mates + 1 if t == 0 else 0
	if mode_data().duel:
		return 1
	return mates + 1 if t == team else foes


func map_data() -> MapData:
	return load("res://data/maps/%s.tres" % map)


func skill_data() -> BotSkill:
	return load("res://data/bots/%s.tres" % skill)


func set_mode(id: String) -> void:
	mode = id
	if siege():
		map = SIEGE_MAP
		team = 0
	elif map == SIEGE_MAP:
		map = MAPS[0]
	limit = mode_data().default_limit
	minutes = mode_data().default_minutes


## Anything out of range is pulled back to a playable value. Never trust a saved file or a remote peer.
func sanitize() -> RoomConfig:
	if mode not in MODES + SIEGES:
		mode = MODES[0]
	if siege():
		map = SIEGE_MAP
		team = 0
	elif map not in MAPS:
		map = MAPS[0]
	if skill not in SKILLS:
		skill = "easy"
	mates = clampi(mates, 0, MAX_MATES)
	foes = clampi(foes, 1, MAX_FOES)
	team = clampi(team, 0, 1)
	hero = Heroes.valid(hero)
	if gun not in Arsenal.PRIMARIES:
		gun = "rifle"
	var d := mode_data()
	if minutes not in d.minute_choices:
		minutes = d.default_minutes
	if limit not in d.limit_choices:
		limit = d.default_limit
	return self


func to_dict() -> Dictionary:
	return {"mode": mode, "map": map, "skill": skill, "mates": mates, "foes": foes, "minutes": minutes, "limit": limit, "hero": hero, "gun": gun, "team": team}


static func from_dict(d: Dictionary) -> RoomConfig:
	var c := RoomConfig.new()
	for k: String in c.to_dict():
		if d.has(k) and typeof(d[k]) == typeof(c.get(k)):
			c.set(k, d[k])
	return c.sanitize()
