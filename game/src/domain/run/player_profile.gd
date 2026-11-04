class_name PlayerProfile
extends RefCounted
## Everything that survives a run.
##
## The stash, the balance and the policies in force. This is the only state in
## the game that outlives the dungeon, which makes it the only state a bug can
## destroy permanently, so every method here is either additive or explicitly
## guarded.
##
## It decides nothing about what a run was worth. [RunSettlement] works that out
## as pure data and hands the answer here to be applied, so the rules can be
## tested without a stash and the stash cannot quietly disagree with them.
##
## Once the authoritative server exists this object mirrors what the server
## confirmed rather than owning it, exactly as [RunState] does.

## Emitted whenever the stash or the balance changes, for the hub screen.
signal changed

## Emitted when a run is settled and something came home.
signal settled(run_id: String, gained: Array)

## Why a character could not be made; see [method make_character].
enum MakeRefusal { NONE, ALREADY_LIVING, NO_CLASS, NOT_PLAYABLE, NO_ROOM }

## How many fallen characters are remembered, newest last.
const FALLEN_KEPT: int = 20

## The stash is generous compared to a bag, because deciding what to leave
## behind belongs in the dungeon and not at home.
const STASH_WIDTH: int = 12
const STASH_HEIGHT: int = 10

var stash: InventoryGrid = InventoryGrid.new(STASH_WIDTH, STASH_HEIGHT)

## Local mock currency. Never a token, never a balance the client may invent
## once the authoritative server exists.
var balance: int = 0

## Gold, banked from runs and spent in the store. A soft currency of the game's own
## and never the token: nothing converts one into the other in either direction,
## so gold earned by playing can never become a claim on the hard capped supply.
## See decision 0019.
var gold: int = 0

## Reagents at home, beside the stash: what the crucible draws on, with the trophies in the
## stash. See [Satchel] and decision 0039.
var satchel: Satchel = Satchel.new()

## What the balance was before the ledger's first entry.
##
## Zero for a new player and for every profile created since Phase 8. It exists
## for the one case that would otherwise fail the audit forever: a save written
## before there was a ledger, whose balance is real but whose history is not
## recorded anywhere. Migration sets this to that balance, so the entries after
## it still add up.
var opening_balance: int = 0

## Every movement of currency, in order. Append only; see [Ledger].
var ledger: Ledger = Ledger.new()

var policies: Array[InsurancePolicy] = []

## The organ currently installed, or [code]null[/code]. One at a time.
##
## Lives on the profile rather than in a run, because surgery outlasts a death:
## losing everything you carried does not undo an operation, and it would be a
## strange game where it did.
var installed_organ: ItemInstance = null

## Everything ever learned and brought out alive: the inscriptions of the Ancient City, by id.
## The chronicle of the world beneath; see [LoreBook].
var discoveries: Array[StringName] = []

## The living character, or null when the next one is still to be made. Decision 0069.
var character: Character = null

## The characters who died, newest last, as {class_id, made_at, died_at}: what the camp says
## when it opens on making the next one. Only the last [constant FALLEN_KEPT] are kept.
var fallen: Array[Dictionary] = []

## The looks saved by name, to wear again on the next character (decision 0072).
var looks: LookBook = LookBook.new()

## Run ids already settled. A second settlement of the same run is refused, so
## a duplicate extraction cannot duplicate items however it is triggered.
var _settled_runs: Dictionary = {}


## Whether [param run_id] has already been paid out.
func is_settled(run_id: String) -> bool:
	return _settled_runs.has(run_id)


## Applies a finished run. Returns what actually reached the stash.
##
## Refuses a run it has already settled and returns nothing, which is the
## roadmap's "duplicate extraction cannot duplicate items" enforced at the only
## place that can actually create items out of nothing.
func settle(run_id: String, result: RunSettlement.Result) -> Array[ItemInstance]:
	var gained: Array[ItemInstance] = []
	if run_id.is_empty() or is_settled(run_id) or result == null:
		return gained

	_settled_runs[run_id] = true

	# What binding saved from a death comes home broken; see [Binding].
	for item in result.returned_by_binding:
		item.set_condition(0.0)
	for item in result.to_stash:
		if stash.place_auto(item) != InventoryGrid.NONE:
			gained.append(item)
	gold += maxi(0, result.gold_to_stash)
	if result.reagents_to_stash != null:
		satchel.absorb(Satchel.from_dictionary(result.reagents_to_stash.to_dictionary()))
	for discovery in result.discoveries:
		if not discoveries.has(discovery):
			discoveries.append(discovery)

	# A settled run moves no currency. Extraction used to pay out here, and
	# decision 0013 took that away: the token is hard capped, and at a thousand
	# concurrent players a reward on every extraction issues about eight million
	# a day, which empties a hundred million treasury inside a fortnight. A fixed
	# supply cannot fund a faucet, so a run pays in loot and currency reaches a
	# player through a contract, a bounty, or somebody buying what they found.
	_consume_policies(result.policies_used)

	# The character dies with its delver, after what came home is in the stash: a kit piece kept
	# in the safe box crumbles with the rest of the kit.
	if result.died:
		end_character()

	changed.emit()
	settled.emit(run_id, gained)
	return gained


## Whether there is a living character to go down with.
func has_character() -> bool:
	return character != null


## Makes a character of [param definition], made at [param now], worn in [param look], and puts its
## kit in the stash. Returns a [enum MakeRefusal]: [constant MakeRefusal.NONE] when it was made.
func make_character(definition: ClassDefinition, now: int, look: CharacterLook = null) -> int:
	if character != null:
		return MakeRefusal.ALREADY_LIVING
	if definition == null:
		return MakeRefusal.NO_CLASS
	if not definition.playable:
		return MakeRefusal.NOT_PLAYABLE
	var made: Character = Character.new(definition.id, now)
	if look != null:
		made.look = look.to_dictionary()
	if not ClassKit.place_all(ClassKit.make(definition, made), stash):
		return MakeRefusal.NO_ROOM
	character = made
	changed.emit()
	return MakeRefusal.NONE


## Ends the living character, at [param now] or the clock's time when it is negative: it is
## remembered among the fallen and what is left of its kit in the stash crumbles. Everything
## else stays: the stash, gold, coin and an organ fitted by surgery, which passes to the next
## character (the owner's decision).
func end_character(now: int = -1) -> void:
	if character == null:
		return
	var died_at: int = now if now >= 0 else int(Time.get_unix_time_from_system())
	fallen.append(
		{"class_id": String(character.class_id), "made_at": character.made_at, "died_at": died_at}
	)
	while fallen.size() > FALLEN_KEPT:
		fallen.pop_front()
	ClassKit.crumble(character.character_id, stash)
	character = null
	changed.emit()


## Adds an item to the stash. Returns false when there is no room.
func deposit(item: ItemInstance) -> bool:
	if item == null or stash.place_auto(item) == InventoryGrid.NONE:
		return false
	changed.emit()
	return true


## Takes the item at [param cell] out of the stash.
func withdraw(cell: Vector2i) -> ItemInstance:
	var index: int = stash.index_at(cell)
	if index == InventoryGrid.NONE:
		return null
	var item: ItemInstance = stash.take(index)
	changed.emit()
	return item


## Spends [param amount] if it is there. Returns false without spending if not.
func try_spend(amount: int) -> bool:
	if amount < 0 or amount > balance:
		return false
	balance -= amount
	changed.emit()
	return true


func credit(amount: int) -> void:
	if amount <= 0:
		return
	balance += amount
	changed.emit()


## Spends [param amount] gold if it is there. Returns false without spending if not.
func try_spend_gold(amount: int) -> bool:
	if amount < 0 or amount > gold:
		return false
	gold -= amount
	changed.emit()
	return true


## Adds [param amount] gold, from selling something in the store.
func credit_gold(amount: int) -> void:
	if amount <= 0:
		return
	gold += amount
	changed.emit()


## Insures [param item] for [param premium], taking the money now.
func insure(item: ItemInstance, premium: int) -> bool:
	# A kit is never insured: a policy would pay out for a free kit lost on purpose.
	if item == null or item.is_kit() or policy_for(item) != null or not try_spend(premium):
		return false
	policies.append(InsurancePolicy.new(item, premium))
	changed.emit()
	return true


## The policy covering [param item], or [code]null[/code].
func policy_for(item: ItemInstance) -> InsurancePolicy:
	if item == null:
		return null
	for policy in policies:
		if policy.covers(item):
			return policy
	return null


func to_dictionary() -> Dictionary:
	var saved_policies: Array = []
	for policy in policies:
		saved_policies.append(policy.to_dictionary())

	return {
		"stash": stash.to_dictionary(),
		"balance": balance,
		"gold": gold,
		"satchel": satchel.to_dictionary(),
		"opening_balance": opening_balance,
		"ledger": ledger.to_array(),
		"policies": saved_policies,
		"settled_runs": _settled_runs.keys(),
		"installed_organ": {} if installed_organ == null else installed_organ.to_dictionary(),
		"discoveries": discoveries.map(func(id: StringName) -> String: return String(id)),
		"character": {} if character == null else character.to_dictionary(),
		"fallen": fallen.duplicate(true),
		"looks": looks.to_array(),
	}


func from_dictionary(data: Dictionary, catalogue: ItemCatalogue) -> void:
	stash = InventoryGrid.from_dictionary(data.get("stash", {}), catalogue)
	balance = maxi(0, int(data.get("balance", 0)))
	# Absent from every save written before gold existed, when there was none.
	gold = maxi(0, int(data.get("gold", 0)))
	# Absent from every save written before the crucible, when there were no reagents.
	satchel = Satchel.from_dictionary(data.get("satchel", {}))
	opening_balance = maxi(0, int(data.get("opening_balance", 0)))
	ledger = Ledger.from_array(data.get("ledger", []))

	policies = []
	for entry: Variant in data.get("policies", []):
		policies.append(InsurancePolicy.from_dictionary(entry as Dictionary))

	# Rebuilt as a set. Without this a save reload would forget which runs had
	# already paid out, and every settled run could be settled a second time.
	_settled_runs = {}
	for run_id: Variant in data.get("settled_runs", []):
		_settled_runs[str(run_id)] = true

	# An organ whose definition is gone comes back as null rather than as a half
	# item, which is what "removed without corrupting saves" has to mean when the
	# removal is a content change rather than a player action.
	var organ: Dictionary = data.get("installed_organ", {})
	installed_organ = null if organ.is_empty() else ItemInstance.from_dictionary(organ, catalogue)

	# Absent from every save written before the Ancient City, when nothing had been learned.
	discoveries = []
	for discovery: Variant in data.get("discoveries", []):
		var id: StringName = StringName(str(discovery))
		if not discoveries.has(id):
			discoveries.append(id)

	# Absent from every save written before characters: the camp asks for one at the next visit.
	var saved_character: Variant = data.get("character", {})
	character = null
	if saved_character is Dictionary and not (saved_character as Dictionary).is_empty():
		character = Character.from_dictionary(saved_character, ClassRoster.shipped())
	fallen = []
	for entry: Variant in data.get("fallen", []):
		if entry is Dictionary:
			fallen.append((entry as Dictionary).duplicate(true))
	# Absent from every save written before looks: none saved yet.
	looks = LookBook.from_array(data.get("looks", []))

	changed.emit()


## Removes the policies a settlement consumed, whether or not they paid out.
func _consume_policies(used: Array[InsurancePolicy]) -> void:
	for policy in used:
		policies.erase(policy)
