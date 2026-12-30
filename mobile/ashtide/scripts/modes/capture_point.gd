class_name CapturePoint
extends RefCounted
## One zone. control runs from -1 (crew 0) to +1 (crew 1). Pure logic, no scene access.

var owner := -1
var control := 0.0
var contested := false
var pushing := -1        ## crew currently turning the zone, or -1


## counts: people of each crew inside. Returns "captured", "lost" or "".
func tick(delta: float, counts: Array, capture_time: float) -> String:
	contested = counts[0] > 0 and counts[1] > 0
	pushing = -1
	if contested:
		return ""
	var team := 0 if counts[0] > 0 else (1 if counts[1] > 0 else -1)
	if team < 0:                          # an empty zone settles back to whoever holds it
		var rest := 0.0 if owner < 0 else float(owner * 2 - 1)
		control = move_toward(control, rest, delta / capture_time * 0.5)
		return ""
	var goal := float(team * 2 - 1)
	if is_equal_approx(control, goal) and owner == team:
		return ""
	pushing = team
	var rate := (1.0 + 0.5 * (mini(int(counts[team]), 3) - 1)) / capture_time
	control = move_toward(control, goal, delta * rate)
	if owner >= 0 and owner != team and control * goal >= 0.0:
		owner = -1
		return "lost"
	if owner != team and is_equal_approx(control, goal):
		owner = team
		return "captured"
	return ""


func to_dict() -> Dictionary:
	return {"owner": owner, "control": snappedf(control, 0.01), "contested": contested, "pushing": pushing}
