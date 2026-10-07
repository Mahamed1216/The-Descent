class_name InstanceRoster
extends RefCounted
## Who an instance takes in, where each party comes in, and who it holds while their connection
## is down (decision 0054).
##
## - **New parties** only in the instance's first minutes, its window, and only six of them; after
##   that it takes nobody new. A party already inside may still bring its own.
## - **Each party comes in at the free entrance farthest from those already taken**, every member
##   at the same one ([EntrancePicker]).
## - **A dropped player is held**: their delver stands where it was, unable to act, for ninety
##   seconds, and coming back in that time picks it up again. After that they are gone, which is
##   abandoning the run, and abandoning is dying, as the bible rules. Nothing pauses.
## - **The instance is over** once its window has closed and nobody is in it or held.
##
## Time is whatever the caller counts in, in seconds, so the rules can be tested without waiting.

## How long a dropped player's delver is held for them, in seconds.
const HOLD_SECONDS: float = 90.0

## Why somebody was not let in.
const CLOSED: String = "closed"
const FULL: String = "full"

var window_seconds: float = 240.0
var max_parties: int = 6

var _plan: FloorPlan = null
var _entrances: PackedInt32Array = PackedInt32Array()
var _opened_at: float = 0.0
## Each party's entrance, as a place in the list, and how many of it have come in.
var _party_entrance: Dictionary = {}
var _party_members: Dictionary = {}
## Each held player, by account: {"since", "party", "state"}.
var _held: Dictionary = {}


func _init(
	plan: FloorPlan = null, entrances: PackedInt32Array = PackedInt32Array(), opened_at: float = 0.0
) -> void:
	_plan = plan
	_entrances = entrances
	_opened_at = opened_at


## Whether the window for new parties is still open at [param now].
func is_open(now: float) -> bool:
	return now - _opened_at <= window_seconds


## Why [param account] of [param party] may not come in at [param now], or empty when they may.
func refusal(account: String, party: String, now: float) -> String:
	if _held.has(account) or _party_entrance.has(party):
		return ""
	if not is_open(now):
		return CLOSED
	if _party_entrance.size() >= max_parties or _taken().size() >= _entrances.size():
		return FULL
	return ""


## A member of [param party] comes in: which entrance, as a place in the list, and which of the
## party's members they are, counting from nought. The party's entrance is chosen when its first
## member arrives.
func arrive(party: String) -> Vector2i:
	if not _party_entrance.has(party):
		var place: int = EntrancePicker.farthest_free(_plan, _entrances, _taken())
		_party_entrance[party] = maxi(place, 0)
		_party_members[party] = 0
	var member: int = int(_party_members[party])
	_party_members[party] = member + 1
	return Vector2i(int(_party_entrance[party]), member)


## Holds [param account] of [param party], dropped at [param now], with [param state] to give
## back if they return.
func hold(account: String, party: String, state: Dictionary, now: float) -> void:
	_held[account] = {"since": now, "party": party, "state": state}


func is_held(account: String) -> bool:
	return _held.has(account)


## Gives back what was held for [param account], and stops holding it; empty when nothing was.
func take_back(account: String) -> Dictionary:
	var held: Dictionary = _held.get(account, {})
	_held.erase(account)
	return held.get("state", {})


## Stops holding [param account] at once, as when they leave on purpose.
func release(account: String) -> void:
	_held.erase(account)


## Every account whose hold ran out by [param now], no longer held.
func expired(now: float) -> Array[String]:
	var gone: Array[String] = []
	for account: String in _held.keys():
		if now - float(_held[account]["since"]) >= HOLD_SECONDS:
			gone.append(account)
	for account in gone:
		_held.erase(account)
	return gone


## How many are held now.
func held_count() -> int:
	return _held.size()


## Whether the instance is over at [param now], with [param inside] players in it.
func is_over(now: float, inside: int) -> bool:
	return not is_open(now) and inside == 0 and _held.is_empty()


## The entrances taken by parties, as places in the list.
func _taken() -> Array[int]:
	var taken: Array[int] = []
	for place: int in _party_entrance.values():
		if not taken.has(place):
			taken.append(place)
	return taken
