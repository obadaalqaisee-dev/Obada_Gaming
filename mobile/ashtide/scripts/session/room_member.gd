class_name RoomMember
extends RefCounted
## One seat in a room, human or bot, with its tally for the current match.

const NAMES := [["BOT_SALIM", "BOT_HALA", "BOT_IDRIS", "BOT_RIMA"], ["BOT_KASIR", "BOT_WARDA", "BOT_JABER", "BOT_ZUBAYDA"]]
const LOOKS := [["keeper_a", "keeper_b"], ["trader_a", "trader_b"]]

var id := 0
var name_key := ""
var team := 0
var bot := true
var look := "layth"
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
	return {"id": id, "name": name_key, "team": team, "bot": bot, "look": look, "kills": kills, "deaths": deaths, "assists": assists, "captures": captures}
