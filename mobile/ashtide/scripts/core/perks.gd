class_name Perks
## Between-wave upgrades. Each entry applies itself to the running match.

const IDS: Array[String] = ["DAMAGE", "RELOAD", "HEALTH", "SPEED", "LEECH", "MAG", "BLAST"]


static func roll(owned: Array[String]) -> Array[String]:
	var pool: Array[String] = []
	for p in IDS:
		if p not in owned or p in ["DAMAGE", "HEALTH"]:
			pool.append(p)
	pool.shuffle()
	return pool.slice(0, 3)


static func apply(id: String, m: Match) -> void:
	var p := m.player
	match id:
		"DAMAGE": p.arsenal.damage_mult += 0.25
		"RELOAD": p.arsenal.reload_mult *= 0.7
		"HEALTH":
			p.max_health += 35.0
			p.heal(p.max_health)
		"SPEED":
			p.speed_mult *= 1.12
			p.dodge_cooldown_mult *= 0.65
		"LEECH": m.leech = 6.0
		"MAG":
			p.arsenal.magazine_mult = 1.4
			p.arsenal.ammo_changed.emit()
		"BLAST": m.blast_mult = 1.6
