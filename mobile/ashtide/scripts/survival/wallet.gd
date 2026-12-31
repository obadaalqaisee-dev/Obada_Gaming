class_name Wallet
extends RefCounted
## One person's money and tally in a survival match. Nobody else can spend from it: every purchase names its buyer,
## and the match takes the price from that buyer's wallet only.

signal changed(cash: int, by: int)

var cash := 0
var earned := 0
var spent := 0
var given := 0                  ## put into gates for the whole crew
var kills := 0
var headshots := 0
var revives := 0
var downs := 0
var mended := 0                 ## health given back to the generator


func _init(start := 0) -> void:
	cash = start


func earn(n: int) -> void:
	if n <= 0:
		return
	cash += n
	earned += n
	changed.emit(cash, n)


## Takes the price and answers true, or takes nothing and answers false.
func pay(n: int) -> bool:
	if n < 0 or cash < n:
		return false
	cash -= n
	spent += n
	changed.emit(cash, -n)
	return true


## A guest's copy of what the host says.
func mirror(now: int, k: int, r: int, d: int) -> void:
	kills = k
	revives = r
	downs = d
	if now != cash:
		var by := now - cash
		cash = now
		changed.emit(cash, by)


func to_dict() -> Dictionary:
	return {"cash": cash, "earned": earned, "spent": spent, "given": given, "kills": kills, "headshots": headshots, "revives": revives, "downs": downs, "mended": mended}
