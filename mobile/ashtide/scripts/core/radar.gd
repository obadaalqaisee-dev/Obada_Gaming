class_name Radar
extends Node
## What the player's side knows about the enemy, for the small map. The Ashen are always heard; people only
## show for a moment after they fire or while somebody on the crew can see them.

const MEMORY := 2.5
const SIGHT := 34.0

var world: GameWorld
var _seen := {}                    ## Player -> seconds left on the map
var _turn := 0


func mark(who: Player) -> void:
	if who.team != world.player.team:
		_seen[who] = MEMORY


func _physics_process(delta: float) -> void:
	for p: Player in _seen.keys():
		_seen[p] -= delta
		if _seen[p] <= 0.0 or not p.alive:
			_seen.erase(p)
	if world is not ArenaMatch or world.people.is_empty():
		return
	_turn = (_turn + 1) % world.people.size()      # one person a tick keeps this cheap
	var foe := world.people[_turn]
	if foe.team == world.player.team or not foe.alive:
		return
	var at := foe.global_position + Player.EYE
	for f in world.people:
		if f.team != world.player.team or not f.alive:
			continue
		var eye := f.global_position + Player.EYE
		if eye.distance_to(at) < SIGHT and f.forward().dot((at - eye).normalized()) > 0.45 and world.sees(eye, at):
			mark(foe)
			return


## Where the known enemies are.
func enemies() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if world is Match:
		for a: Ashen in (world as Match).alive:
			if a.state != Ashen.SPAWN:
				out.append(a.global_position)
	else:
		for p: Player in _seen:
			out.append(p.global_position)
	return out
