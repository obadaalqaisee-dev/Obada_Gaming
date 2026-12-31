class_name Radio
extends Node
## Nora's voice on the crew's radio. Lines wait their turn, never repeat straight away, get out of the way of loud
## moments, and the ones that no longer matter are dropped instead of being said late.

const GAP := 3.5                         ## quiet after any line
const LINES := {                         ## topic -> [variants, priority, seconds before the same topic may return, seconds it stays worth saying]
	"start": [["SV_START"], 2, 0.0, 9.0], "wave": [["SV_WAVE1", "SV_WAVE2", "SV_WAVE3"], 2, 15.0, 5.0], "clear": [["SV_CLEAR1", "SV_CLEAR2"], 1, 30.0, 5.0],
	"ask": [["SV_ASK"], 0, 90.0, 8.0], "gate": [["SV_GATE"], 3, 5.0, 4.0], "power": [["SV_POWER"], 2, 40.0, 8.0], "poweron": [["SV_POWERON"], 3, 5.0, 5.0],
	"hulk": [["SV_HULK"], 3, 25.0, 6.0], "spit": [["SV_SPIT"], 1, 80.0, 8.0], "ammo": [["SV_AMMO"], 1, 50.0, 6.0],
	"down": [["SV_DOWN1", "SV_DOWN2"], 3, 9.0, 5.0], "you": [["SV_YOU"], 3, 9.0, 4.0], "dead": [["SV_DEAD"], 3, 5.0, 6.0],
	"mstart": [["SV_MSTART"], 2, 60.0, 9.0], "mfuel": [["SV_MFUEL"], 1, 45.0, 4.0], "mpower": [["SV_MPOWER"], 3, 30.0, 7.0], "mhall": [["SV_MHALL"], 3, 30.0, 7.0],
	"mcase": [["SV_MCASE"], 4, 30.0, 7.0], "mdrop": [["SV_MDROP"], 4, 10.0, 4.0], "mhurry": [["SV_MHURRY"], 4, 60.0, 6.0], "mwin": [["SV_MWIN"], 5, 5.0, 9.0],
	"defend": [["SV_DEFEND"], 2, 60.0, 9.0], "genhit": [["SV_GENHIT"], 2, 24.0, 3.0], "genlow": [["SV_GENLOW"], 4, 22.0, 5.0], "half": [["SV_HALF"], 2, 60.0, 6.0],
	"last": [["SV_LAST"], 4, 60.0, 6.0], "done": [["SV_DONE"], 5, 5.0, 9.0], "gendead": [["SV_GENDEAD"], 5, 5.0, 9.0],
	"radio": [["SV_RADIO"], 4, 5.0, 8.0], "boat": [["SV_BOAT"], 5, 5.0, 10.0],
}

var world: GameWorld
var said: Array[String] = []             ## everything spoken, newest last; the tests read it
var _wait: Array[Dictionary] = []        ## {topic, left}
var _last := {}                          ## topic -> time it was last spoken
var _pick := {}                          ## topic -> last variant
var _quiet := 1.0
var mute := false                         ## a guest hears the host's lines instead
var _loud := 0.0
var _now := 0.0


func say(topic: String) -> void:
	if mute or _now - float(_last.get(topic, -999.0)) < float(LINES[topic][2]) or _wait.any(func(w: Dictionary) -> bool: return w.topic == topic):
		return
	_wait.append({"topic": topic, "left": LINES[topic][3]})
	_wait.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return LINES[a.topic][1] > LINES[b.topic][1])


## No longer true, so no longer worth saying.
func drop(topic: String) -> void:
	_wait = _wait.filter(func(w: Dictionary) -> bool: return w.topic != topic)


## Something loud is happening: ordinary lines hold back for a moment.
func hush(seconds: float) -> void:
	_loud = maxf(_loud, seconds)


func _physics_process(delta: float) -> void:
	_now += delta
	_quiet -= delta
	_loud -= delta
	for w in _wait:
		w.left -= delta
	_wait = _wait.filter(func(w: Dictionary) -> bool: return w.left > 0.0)
	if _wait.is_empty():
		return
	var urgent: bool = LINES[_wait[0].topic][1] >= 3      # these only wait for the last word, not for the pause after it
	if _quiet > (GAP - 0.3 if urgent else 0.0) or (_loud > 0.0 and not urgent):
		return
	var topic: String = _wait.pop_front().topic
	var all: Array = LINES[topic][0]
	var i := 0
	if all.size() > 1:
		i = randi() % all.size()
		if i == int(_pick.get(topic, -1)):
			i = (i + 1) % all.size()
	_pick[topic] = i
	_last[topic] = _now
	var v := Sfx.voice(all[i])
	_quiet = (v.get_length() if v else 2.5) + GAP
	said.append(all[i])
	world.order.emit(all[i], "NORA")
