class_name Commander
extends Node
## Watches the match and tells the player what to do next: a mission line, a mark on the map and a spoken order.
## Runs on every phone from what that phone already knows, so nothing about it has to be sent.

const GAP := 11.0                  ## quiet between two orders, seconds
const ZONES := ["A", "B", "C"]

var world: GameWorld
var target := Vector3.INF          ## where the mission is, for the map; INF when it has no place
var _quiet := 5.0
var _said := {}                    ## orders that are given once a match, or their wait
var _t := 0.0
var _zone := -1
var _mission := ""


func _ready() -> void:
	if world is ArenaMatch:
		(world as ArenaMatch).zone_event.connect(_on_zone)


## Speaks unless someone just did. urgent orders only wait for the last one to end.
func _order(key: String, urgent := false) -> bool:
	if _quiet > (GAP - 4.0 if urgent else 0.0):
		return false
	_quiet = GAP
	world.order.emit(key, "COMMANDER" if world is ArenaMatch else "NORA")
	return true


func _once(key: String, urgent := false) -> void:
	if not _said.has(key) and _order(key, urgent):
		_said[key] = INF


func _give(text: String, at := Vector3.INF) -> void:
	target = at
	if text != _mission:
		_mission = text
		world.mission.emit(text)


func _physics_process(delta: float) -> void:
	_quiet -= delta
	_t -= delta
	for k: String in _said:
		_said[k] -= delta
	if _t > 0.0 or not world.player.control:
		return
	_t = 0.5
	var p := world.player
	if world is SurvivalMatch:                  # its own radio speaks; only the mission line and the mark come from here
		var b := (world as SurvivalMatch).brief()
		_give(b[0], b[1])
		return
	if p.alive:
		if p.health < p.max_health * 0.35 and _said.get("hurt", 0.0) <= 0.0 and _order("C_HURT", true):
			_said["hurt"] = 40.0
		var g := p.arsenal.current()
		if not g.data.infinite_reserve and g.reserve <= 0 and g.rounds < g.data.magazine * 0.5 and _said.get("ammo", 0.0) <= 0.0 and _order("C_AMMO", true):
			_said["ammo"] = 45.0
	if world is ArenaMatch:
		_room(world as ArenaMatch)
	else:
		_night(world as Match)


func _night(m: Match) -> void:
	var gun: WeaponDrop = null
	for w in m.get_children():
		if w is WeaponDrop and (w as WeaponDrop).life > 1000.0:
			gun = w
	if m.phase == Match.Phase.BOARDING:
		_give(tr("OBJ_BOARD"), m.harbor.zone.global_position)
	elif gun:
		_give(tr("M_GUN"), gun.global_position)
		if _said.get("gun", 0.0) <= 0.0 and _order("C_GUN"):
			_said["gun"] = 60.0
	else:
		_give(tr("M_SURVIVE"))


func _room(a: ArenaMatch) -> void:
	var st := a.session.state
	if a.phase != ArenaMatch.Phase.LIVE or not st.has("scores"):
		return
	var mine: int = a.player.team
	var us: int = st.scores[mine]
	var them: int = st.scores[1 - mine]
	var goal: int = st.limit
	if st.points.is_empty():
		_give("%s  %d / %d" % [tr("M_DUEL" if a.mode.duel else "M_ELIM"), us, goal])
	else:
		_pick_zone(a, st.points, mine)
	if not _said.has("start"):
		if _order("C_DUEL" if a.mode.duel else ("C_TDM" if st.points.is_empty() else "C_TAKE_" + ZONES[maxi(0, _zone)])):
			_said["start"] = INF
	elif us >= goal * 0.85 and us > them:
		_once("C_FINISH", true)
	elif st.time < 62.0 and st.time > 20.0:
		_once("C_LAST", true)
	elif a.time > 40.0 and not a.mode.duel and not _said.has("C_SUPPLY"):
		_once("C_SUPPLY")
	elif them > us + goal * 0.2:
		if _said.get("behind", 0.0) <= 0.0 and _order("C_BEHIND"):
			_said["behind"] = 60.0
	elif us > them + goal * 0.25:
		if _said.get("ahead", 0.0) <= 0.0 and _order("C_AHEAD"):
			_said["ahead"] = 70.0


## The mission is the nearest zone that is not ours, and stays with it until it falls.
func _pick_zone(a: ArenaMatch, pts: Array, mine: int) -> void:
	var before := _zone
	if _zone < 0 or pts[_zone].owner == mine:
		_zone = -1
		var best := INF
		for i in pts.size():
			var d := a.player.global_position.distance_to(a.map.points[i])
			if pts[i].owner != mine and d < best:
				best = d
				_zone = i
	if _zone < 0:
		_give(tr("M_HOLD"))
		if before >= 0:
			_order("C_HOLD", true)
		return
	_give(tr("M_TAKE") % tr(a.map.point_keys[_zone]), a.map.points[_zone])
	if before != _zone and before >= 0:
		_order("C_TAKE_" + ZONES[_zone], true)


func _on_zone(kind: String, point: int, team: int) -> void:
	if kind == "captured" and team != world.player.team and (world as ArenaMatch).phase == ArenaMatch.Phase.LIVE:
		_zone = point
		_order("C_LOST_" + ZONES[point], true)
