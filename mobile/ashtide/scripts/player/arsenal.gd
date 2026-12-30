class_name Arsenal
extends Node
## Owns the weapons Layth carries: ammo, cadence, reloads and spread.

signal ammo_changed
signal weapon_changed
signal fired(data: WeaponData)
signal reload_started(data: WeaponData, time: float)
signal dry

const ALL: Array[String] = ["pistol", "rifle", "smg", "shotgun", "marksman", "lmg"]
const PRIMARIES: Array[String] = ["rifle", "smg", "shotgun", "marksman", "lmg"]
const ROOM := 3                 ## a pistol and two long guns

class Slot:
	var data: WeaponData
	var rounds := 0
	var reserve := 0

var slots: Array[Slot] = []
var index := 0
var cooldown := 0.0
var reloading := 0.0
var bloom := 0.0
var damage_mult := 1.0
var reload_mult := 1.0
var magazine_mult := 1.0
var _swap := 0.0
var _dry_gap := 0.0


func give(id: String) -> void:
	for s in slots:
		if s.data.id == id:
			s.reserve = mini(s.data.reserve, s.reserve + s.data.magazine * 2)
			ammo_changed.emit()
			return
	var s := Slot.new()
	s.data = load("res://data/weapons/%s.tres" % id)
	s.rounds = magazine_of(s.data)
	s.reserve = s.data.reserve
	slots.append(s)


func has(id: StringName) -> bool:
	return slots.any(func(s: Slot) -> bool: return s.data.id == id)


## Starts a life with exactly these guns, full.
func reset_kit(ids: Array) -> void:
	slots.clear()
	index = 0
	for id: String in ids:
		give(id)
	index = slots.size() - 1
	restock()
	weapon_changed.emit()


## Puts a found gun in the hands. With no room left, the long gun being carried is handed back.
func take(id: StringName, rounds: int, reserve: int) -> Slot:
	var s := Slot.new()
	s.data = load("res://data/weapons/%s.tres" % id)
	s.rounds = rounds
	s.reserve = reserve
	var out: Slot = null
	if slots.size() < ROOM:
		slots.append(s)
		index = slots.size() - 1
	else:
		var i := index if not slots[index].data.infinite_reserve else slots.size() - 1
		out = slots[i]
		slots[i] = s
		index = i
	reloading = 0.0
	bloom = 0.0
	_swap = 0.32
	weapon_changed.emit()
	ammo_changed.emit()
	return out


## Shows a gun without the change-over: for people played on another phone.
func hold(id: StringName) -> void:
	for i in slots.size():
		if slots[i].data.id == id:
			if i != index:
				index = i
				weapon_changed.emit()
			return
	take(id, 1, 1)


func current() -> Slot:
	return slots[index]


func magazine_of(d: WeaponData) -> int:
	return int(round(d.magazine * magazine_mult))


func select(i: int) -> void:
	if i == index or i < 0 or i >= slots.size():
		return
	index = i
	reloading = 0.0
	bloom = 0.0
	_swap = 0.32
	weapon_changed.emit()
	ammo_changed.emit()


func next() -> void:
	select((index + 1) % slots.size())


func busy() -> bool:
	return reloading > 0.0 or _swap > 0.0


## pressed: trigger went down this frame. Returns true when a shot leaves the barrel.
func trigger(held: bool, pressed: bool) -> bool:
	var s := current()
	if not held or cooldown > 0.0 or busy():
		return false
	if not s.data.automatic and not pressed:
		return false
	if s.rounds <= 0:
		if s.reserve > 0 or s.data.infinite_reserve:
			reload()
		elif _dry_gap <= 0.0:
			_dry_gap = 0.35
			dry.emit()
		return false
	s.rounds -= 1
	cooldown = 60.0 / s.data.rounds_per_minute
	bloom = minf(1.0, bloom + s.data.spread_kick)
	fired.emit(s.data)
	ammo_changed.emit()
	return true


func reload() -> void:
	var s := current()
	if busy() or s.rounds >= magazine_of(s.data) or (s.reserve <= 0 and not s.data.infinite_reserve):
		return
	reloading = s.data.reload_time * reload_mult
	reload_started.emit(s.data, reloading)


func refill(fraction: float) -> void:
	for s in slots:
		if not s.data.infinite_reserve:
			s.reserve = mini(s.data.reserve, s.reserve + int(ceil(s.data.reserve * fraction)))
	ammo_changed.emit()


## Full magazines and pouches, as after a respawn.
func restock() -> void:
	for s in slots:
		s.rounds = magazine_of(s.data)
		s.reserve = s.data.reserve
	reloading = 0.0
	cooldown = 0.0
	bloom = 0.0
	_swap = 0.0
	ammo_changed.emit()


func spread(aiming: bool, moving: float) -> float:
	var d := current().data
	return deg_to_rad((d.spread_aim if aiming else d.spread_hip) * (1.0 + bloom * 1.1 + moving * 0.5))


func _physics_process(delta: float) -> void:
	cooldown = maxf(0.0, cooldown - delta)
	_swap = maxf(0.0, _swap - delta)
	_dry_gap = maxf(0.0, _dry_gap - delta)
	bloom = move_toward(bloom, 0.0, delta * 2.2)
	if reloading > 0.0:
		reloading -= delta
		if reloading <= 0.0:
			reloading = 0.0
			var s := current()
			var need := magazine_of(s.data) - s.rounds
			var take := need if s.data.infinite_reserve else mini(need, s.reserve)
			s.rounds += take
			if not s.data.infinite_reserve:
				s.reserve -= take
			ammo_changed.emit()
