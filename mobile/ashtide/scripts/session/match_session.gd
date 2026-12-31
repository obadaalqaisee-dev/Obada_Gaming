class_name MatchSession
extends RefCounted
## The one door between the game and whoever runs the room.
## Menus, HUD and the arena talk to this class only. LocalSession answers on this device today;
## a networked session can replace it later. See docs/MULTIPLAYER.md.

signal room_changed                       ## config, seats or status changed
signal started                            ## the match should be built now
signal state_changed(state: Dictionary)   ## a new authoritative snapshot
signal ended(result: Dictionary)
signal closed(reason: String)
signal seat_found(who: RoomMember)        ## the same phone is back in the seat it lost
signal seat_lost(who: RoomMember)         ## someone dropped out mid-match; a bot has the seat now

enum Status { IDLE, ROOM, LIVE, RESULT }

var status := Status.IDLE
var config := RoomConfig.new()
var members: Array[RoomMember] = []
var me := -1                              ## id of the seat on this device
var state := {}                           ## last snapshot; the HUD reads scores only from here
var result := {}
var host_name := ""                       ## who runs a shared room, for the guests' screens


## True when this device decides hits, scores and results.
func is_authority() -> bool:
	return false


func is_online() -> bool:
	return false


## A shared match cannot be frozen by one player.
func can_pause() -> bool:
	return false


func create_room(_config: RoomConfig) -> Error:
	return ERR_UNAVAILABLE


func join_room(_code: String) -> Error:
	return ERR_UNAVAILABLE


func update_config(_config: RoomConfig) -> Error:
	return ERR_UNAVAILABLE


func choose_team(_team: int) -> Error:
	return ERR_UNAVAILABLE


## The character, gun and crew of the person on this device.
func set_profile(_hero: String, _gun: String, _team: int) -> void:
	pass


func start_match() -> Error:
	return ERR_UNAVAILABLE


## A duel between phones waits here until the rival has arrived.
func can_start() -> bool:
	return true


func leave_room() -> void:
	pass


## Called before another session takes over.
func retire() -> void:
	leave_room()


## Authority only: hand a snapshot or the final result to everyone in the room.
func publish_state(_state: Dictionary) -> void:
	pass


func publish_result(_result: Dictionary) -> void:
	pass


func member(id: int) -> RoomMember:
	for m in members:
		if m.id == id:
			return m
	return null


func crew(team: int) -> Array[RoomMember]:
	var out: Array[RoomMember] = []
	for m in members:
		if m.team == team:
			out.append(m)
	return out
