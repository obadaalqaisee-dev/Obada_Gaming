class_name SurvivalRules
## Every number of the survival mode: prices, rewards, waves, injuries and extraction. No nodes and no screen, so a
## server can use the same file.

const START_CASH := 500
const KILL := {&"drifter": 70, &"sprinter": 90, &"spitter": 120, &"hulk": 600}
const HEAD := 20                         ## to whoever lands the last shot on the head
const FINISHER := 0.5                    ## share of a kill for the last shot; the rest follows the damage done
const WAVE_BONUS := 100                  ## to everyone standing when a wave ends, plus WAVE_STEP a wave
const WAVE_STEP := 25
const REVIVE := 100
const POWER_TICK := 10                   ## a second, to each person holding the generator
const POWER_BONUS := 200

const GATE := 1200                       ## the first gate, paid by anyone in instalments
const INSTALMENT := 200
const POWER_TIME := 25.0                 ## seconds somebody has to stay by the generator
const POWER_RING := 4.5

const GUNS := {"shotgun": 750, "smg": 1100, "rifle": 1500, "marksman": 1800, "lmg": 3500}
const AMMO := {"shotgun": 220, "smg": 280, "rifle": 350, "marksman": 420, "lmg": 700}      ## empty pouch to full
const BANDAGE := 200
const MOST_BANDAGES := 3
const START_BANDAGES := 1

const BLEED := 32.0                      ## seconds on the ground before it is too late
const BLEED_STEP := 5.0                  ## less for every earlier fall
const BLEED_LEAST := 16.0
const TEND := 3.2                        ## seconds of holding with a bandage
const TEND_BARE := 6.0                   ## and without one
const RISE := 0.5                        ## health after a bandage
const RISE_BARE := 0.25
const REACH := 1.9
const PATCH := 1.8                       ## seconds to bandage oneself
const PATCH_HEAL := 50.0

const BREATH := 0.7                      ## health everyone gets back to when a wave ends
const REST_FIRST := 20.0
const REST := 22.0
const TUG_TIME := 70.0                   ## from the radio call to the tug at the quay
const TUG_WAITS := 45.0


## Who gets what for one kill. dealt: person -> damage done. The parts always add up to the whole.
static func share(kind: StringName, head: bool, finisher: Variant, dealt: Dictionary) -> Dictionary:
	var whole: int = KILL.get(kind, 50)
	var out := {}
	var total := 0.0
	for p: Variant in dealt:
		total += float(dealt[p])
	var left := whole
	for p: Variant in dealt:
		if p != finisher and total > 0.0:
			var part := int(floorf(whole * (1.0 - FINISHER) * float(dealt[p]) / total / 5.0)) * 5
			if part > 0:
				out[p] = part
				left -= part
	if finisher != null:
		out[finisher] = left + (HEAD if head else 0)
	return out


## What it costs to fill this pouch now. Never less than 50 when anything is missing.
static func ammo_price(id: String, reserve: int, full: int) -> int:
	if not AMMO.has(id) or full <= 0 or reserve >= full:
		return 0
	return maxi(50, int(ceilf(float(AMMO[id]) * (full - reserve) / full / 10.0)) * 10)


static func bleed_time(earlier_falls: int) -> float:
	return maxf(BLEED_LEAST, BLEED - BLEED_STEP * earlier_falls)


static func wave_bonus(i: int) -> int:
	return WAVE_BONUS + WAVE_STEP * i


## Wave i (from 0) for a crew of this size, in the shape Waves.order reads. Kinds arrive one after another so each
## can be learnt: walkers, then runners in the second wave, throwers in the third, a giant every other wave from the fifth.
static func wave(i: int, crew: int) -> Dictionary:
	var size := (6.0 + 2.6 * i) * (0.55 + 0.2 * crew)
	var run := clampf(0.12 + 0.05 * i, 0.0, 0.42) if i >= 1 else 0.0
	var spit := mini(5, 1 + int((i - 2) * 0.7)) if i >= 2 else 0
	return {
		"drifter": maxi(4, int(roundf(size * (1.0 - run)))), "sprinter": int(roundf(size * run)), "spitter": spit,
		"hulk": (1 if i < 8 else 2) if i >= 4 and i % 2 == 0 else 0,
		"gap": maxf(0.55, 1.5 - 0.1 * i), "rise": minf(0.45, 0.08 * i), "health": 0.85 + 0.09 * i, "say": "", "rest": REST,
	}
