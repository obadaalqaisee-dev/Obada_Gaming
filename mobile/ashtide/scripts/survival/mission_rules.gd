class_name MissionRules
## The numbers of the mission: bring the medicine out of the customs hall. Everything else is SurvivalRules.

enum { FUEL, POWER, SAFE, ESCAPE }
const STAGES := 4
const START_CASH := 900
const GRACE := 12.0                      ## quiet after landing
const LULL := 7.0                        ## quiet after each stage
const CANS := 1                          ## as many cans as people, and this many more; up to two on the quay, the rest in the yard
const SPOTS := [[Vector3(-17.2, 0, 2.2), Vector3(17.4, 0, 14.4), Vector3(-12.4, 0, 14.0), Vector3(13.4, 0, 2.0), Vector3(-30.4, 0, 9.4), Vector3(29.6, 0, 5.6)],
	[Vector3(-16.4, 0, -16.6), Vector3(16.6, 0, -16.4), Vector3(-9.4, 0, -1.9), Vector3(12.6, 0, -8.6), Vector3(10.0, 0, -16.4), Vector3(30.2, 0, -8.0), Vector3(-29.4, 0, -8.2)]]
const SAFE_AT := Vector3(-6.0, 0, -33.3)
const CRACK := 18.0                      ## seconds of holding, kept when it is interrupted
const REACH := 2.0
const LOAD := 0.84                       ## walking speed with something in the arms
const TUG_IN := 32.0                     ## from the open safe to the tug at the quay
const TUG_STAYS := 80.0                  ## and how long it waits there
const CAN_PAY := 150
const SAFE_PAY := 300
const STAGE_PAY := 150                   ## to everyone standing
const HELP_AFTER := 40.0                 ## bots start the work themselves when nobody else has


## How many may be about: more people, more stages and more dawdling bring more of them.
static func crowd(stage: int, standing: int, stage_time: float) -> int:
	return 2 + int(Difficulty.foes().siege) + 2 * standing + stage + mini(4, int(stage_time / 35.0))


static func gap(stage: int) -> float:
	return [2.4, 1.7, 1.8, 1.5][stage]


static func health(stage: int) -> float:
	return [0.9, 1.0, 1.1, 1.2][stage]


## Kinds by weight.
static func kind(stage: int, dice: float) -> StringName:
	var run: float = [0.15, 0.25, 0.28, 0.42][stage]
	var spit: float = [0.0, 0.08, 0.12, 0.08][stage]
	return &"spitter" if dice < spit else (&"sprinter" if dice < spit + run else &"drifter")


## The stage that brings a giant, once.
static func giant(stage: int) -> bool:
	return stage == POWER or stage == ESCAPE and Difficulty.level() != "easy"
