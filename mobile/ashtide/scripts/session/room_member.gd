class_name RoomMember
extends RefCounted
## One seat in a room, human or bot, with its tally for the current match.

const NAMES := [["BOT_SALIM", "BOT_HALA", "BOT_IDRIS", "BOT_RIMA"], ["BOT_KASIR", "BOT_WARDA", "BOT_JABER", "BOT_ZUBAYDA"]]
const LOOKS := [["keeper_a", "keeper_b"], ["trader_a", "trader_b"]]
const BOT_GUNS: Array[String] = ["rifle", "smg", "rifle", "shotgun", "lmg", "rifle", "smg", "marksman"]

var id := 0
var name_key := ""
var team := 0
var bot := true
var look := "layth"
var gun := "rifle"
var peer := 0            ## which phone plays this seat; 0 for bots and rooms on one device
var kills := 0
var deaths := 0
var assists := 0
var captures := 0


func points() -> int:
	return kills * 100 + assists * 40 + captures * 150


func clear_tally() -> void:
	kills = 0
	deaths = 0
	assists = 0
	captures = 0


func to_dict() -> Dictionary:
	return {"id": id, "name": name_key, "team": team, "bot": bot, "look": look, "gun": gun, "peer": peer, "kills": kills, "deaths": deaths, "assists": assists, "captures": captures}


## Seats arrive from another phone, so every value is checked before it is used.
static func from_dict(d: Dictionary) -> RoomMember:
	var m := RoomMember.new()
	m.id = clampi(int(d.get("id", 0)), 0, 7)
	m.name_key = str(d.get("name", "?")).left(24)
	m.team = clampi(int(d.get("team", 0)), 0, 1)
	m.bot = bool(d.get("bot", true))
	m.peer = int(d.get("peer", 0))
	var l := str(d.get("look", ""))
	m.look = l if Heroes.ALL.has(l) or l in LOOKS[0] or l in LOOKS[1] else "layth"
	var g := str(d.get("gun", ""))
	m.gun = g if g in Arsenal.PRIMARIES else "rifle"
	return m
