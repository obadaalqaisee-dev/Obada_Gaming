class_name ModeRules
extends RefCounted
## Score, clock and victory for one match. Pure logic: no nodes, no input, no transport,
## so the same rules can run on a phone against bots or on a server.

const DRAW := -1

var data: ModeData
var limit := 25
var scores := [0, 0]
var time_left := 300.0
var over := false
var winner := DRAW
var by_limit := false
var points: Array[CapturePoint] = []
var events: Array[Dictionary] = []     ## drained by the arena after each tick


func setup(d: ModeData, score_limit: int, seconds: float, _point_count: int) -> void:
	data = d
	limit = score_limit
	time_left = seconds


## presence: for every zone, [people of crew 0, people of crew 1]
func tick(delta: float, _presence: Array) -> void:
	if over:
		return
	time_left = maxf(0.0, time_left - delta)
	if time_left <= 0.0:
		_finish(false)


func elimination(_killer_team: int, _victim_team: int) -> void:
	pass


func leader() -> int:
	return DRAW if scores[0] == scores[1] else (0 if scores[0] > scores[1] else 1)


func snapshot() -> Dictionary:
	var p: Array = []
	for c in points:
		p.append(c.to_dict())
	return {"scores": scores.duplicate(), "limit": limit, "time": time_left, "points": p, "over": over, "winner": winner}


func _add(team: int, n: int) -> void:
	if over or team < 0:
		return
	scores[team] = mini(limit, scores[team] + n)
	if scores[team] >= limit:
		_finish(true)


## One side has nobody left to play it.
func forfeit(team: int) -> void:
	if over:
		return
	_finish(false)
	winner = 1 - team


func _finish(reached: bool) -> void:
	over = true
	by_limit = reached
	winner = leader()
