class_name ItemProvenance
extends RefCounted
## Where an item came from and what it has done.
##
## The design bible: "Major items retain provenance such as finder, dungeon
## depth, prior owners, player kills, and boss kills. Famous weapons can earn
## permanent names through play."
##
## The fields are recorded now because they cannot be retrofitted onto items
## that have already been saved. The ceremony that turns a history into a
## permanent name is Phase 12; what matters here is that the history exists and
## survives a save.

## Who first pulled it out of the dark.
var finder: StringName = &""

## Which floor it was found on.
var found_on_depth: int = 0

## The run seed it was rolled from, so any item can be regenerated exactly.
var found_in_seed: int = 0

## Everyone who has owned it since.
var prior_owners: Array[StringName] = []

## Creatures killed with it.
var kills: int = 0

## Bosses killed with it.
var boss_kills: int = 0

## A name earned through play, once it has one.
var earned_name: String = ""

## The recipe it was made from at the crucible, or empty for a thing found. Decision 0039.
var crafted_from: StringName = &""


## Records a kill.
func record_kill(was_boss: bool = false) -> void:
	kills += 1
	if was_boss:
		boss_kills += 1


## Records a change of hands.
func record_owner(owner_id: StringName) -> void:
	if owner_id == &"" or prior_owners.has(owner_id):
		return
	prior_owners.append(owner_id)


## Whether this item has done enough to be worth naming.
func is_storied() -> bool:
	return boss_kills > 0 or kills >= 50 or prior_owners.size() >= 3


func to_dictionary() -> Dictionary:
	return {
		"finder": String(finder),
		"found_on_depth": found_on_depth,
		"found_in_seed": found_in_seed,
		"prior_owners": prior_owners.map(func(owner: StringName) -> String: return String(owner)),
		"kills": kills,
		"boss_kills": boss_kills,
		"earned_name": earned_name,
		"crafted_from": String(crafted_from),
	}


static func from_dictionary(data: Dictionary) -> ItemProvenance:
	var provenance: ItemProvenance = ItemProvenance.new()
	provenance.finder = StringName(str(data.get("finder", "")))
	provenance.found_on_depth = int(data.get("found_on_depth", 0))
	provenance.found_in_seed = int(data.get("found_in_seed", 0))
	provenance.kills = int(data.get("kills", 0))
	provenance.boss_kills = int(data.get("boss_kills", 0))
	provenance.earned_name = str(data.get("earned_name", ""))
	# Absent from everything saved before the crucible, when nothing had been made.
	provenance.crafted_from = StringName(str(data.get("crafted_from", "")))

	for owner: Variant in data.get("prior_owners", []):
		provenance.prior_owners.append(StringName(str(owner)))
	return provenance
