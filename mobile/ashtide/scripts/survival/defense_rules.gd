class_name DefenseRules
## The numbers of the generator's defence. Everything not named here is the same as in SurvivalRules.

const WAVES := 7
const START_CASH := 750
const REST_FIRST := 25.0
const HEALTH := 1300.0
const BLOW := {&"drifter": 11.0, &"sprinter": 8.0, &"spitter": 8.0, &"hulk": 75.0}      ## a hit on the generator, before difficulty
const SEEK := {&"drifter": 0.85, &"sprinter": 0.6, &"spitter": 0.0, &"hulk": 1.0}         ## share of each kind that goes for it
const NEAR := 1.7                        ## a person this close is attacked first
const QUAY := 1500                       ## optional: better guns, and two more ways in
const MEND := 45.0                       ## health a second while someone holds the button
const MEND_COST := 10                    ## for every MEND_STEP
const MEND_STEP := 25.0
const REACH := 2.6
const REST_MEND := 0.12                  ## share it recovers by itself between attacks


static func blow(kind: StringName) -> float:
	return float(BLOW.get(kind, 10.0)) * float({"easy": 0.7, "normal": 1.0, "hard": 1.3}[Difficulty.level()])


## The same waves as survival, with a giant always in the last one.
static func wave(i: int, crew: int) -> Dictionary:
	var w := SurvivalRules.wave(i, crew)
	return w.merged({"hulk": 1}, true) if i == WAVES - 1 else w


## 0..1 of the batteries: whole attacks held, plus the part of this one already beaten.
static func charge(done: int, beaten: float) -> float:
	return clampf((done + clampf(beaten, 0.0, 1.0)) / WAVES, 0.0, 1.0)
