class_name TdmRules
extends ModeRules
## Team deathmatch: one point for every opponent put down. Friendly fire and accidents score nothing.


func elimination(killer_team: int, victim_team: int) -> void:
	if killer_team >= 0 and killer_team != victim_team:
		_add(killer_team, 1)
