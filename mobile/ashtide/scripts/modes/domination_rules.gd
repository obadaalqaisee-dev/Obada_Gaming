class_name DominationRules
extends ModeRules
## Domination: held zones pay out over time. Eliminations only open the way.

var _bank := [0.0, 0.0]


func setup(d: ModeData, score_limit: int, seconds: float, point_count: int) -> void:
	super(d, score_limit, seconds, point_count)
	for i in point_count:
		points.append(CapturePoint.new())


func tick(delta: float, presence: Array) -> void:
	if over:
		return
	for i in points.size():
		var before := points[i].owner
		var e := points[i].tick(delta, presence[i], data.capture_time)
		if e != "":
			events.append({"type": e, "point": i, "team": points[i].owner if e == "captured" else before})
	for t in 2:
		_bank[t] += delta / data.score_interval * held(t)
	# pay both crews before checking the limit, so list order never decides a close match
	var pay := [int(_bank[0]), int(_bank[1])]
	for t in 2:
		_bank[t] -= pay[t]
		scores[t] = mini(limit, scores[t] + pay[t])
	if scores[0] >= limit or scores[1] >= limit:
		_finish(true)
		return
	super(delta, presence)


func held(team: int) -> int:
	var n := 0
	for p in points:
		n += int(p.owner == team)
	return n
