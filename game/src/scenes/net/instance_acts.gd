class_name InstanceActs
extends Node
## What players do on an instance's floors besides walking and fighting, and how their runs end
## (decision 0055). The instance server decides every one of them, by the offline rules:
##
## - **Using what they were shown**, from within reach: a door opens, or a locked one opens for the
##   player carrying its key; an urn, a chest, a body or a fallen delver's remains is searched and
##   what it held laid on the floor round it; an item, gold or a key on the floor is picked up,
##   an item only if the bag has room; the gate takes them out; the stairs take them down.
## - **What they carry**: laid out as they ask, if it fits; put down at their feet; a draught
##   drunk.
## - **Arrows** (decision 0070): one taken from the bag for every shot a bow looses, told to the
##   service a second at a time and at the end of the run; and about a third of those loosed laid
##   whole where they stopped, with arrows already lying close by if they have room. Picked up,
##   arrows go into a bundle carried with room for all of them, or take a cell of their own.
## - **How a run ends**: through the gate, home with everything carried; by dying, struck down by
##   a player, a creature or a trap, everything at risk left lying where they fell; by walking away,
##   which is a death too. Every death is reported with what caused it.
##
## What a source holds, and who owns what, is the service's ([InstanceService]). With no service,
## as for a test, the instance rolls loot by the offline rules from its own seed and keeps nothing.

## How much further than offline a delver reaches: the server's delver is where its player was a
## moment ago.
const REACH_SLACK: float = 32.0
## How long a fallen delver lies before only its remains do, in seconds.
const FALL_SECONDS: float = 1.5
## How loud searching something is, as offline.
const SEARCH_LOUDNESS: float = 384.0
## The most entries an arrangement may hold: more than any pack has cells.
const MOST_ARRANGED: int = 96
## How often the arrows spent are told to the service, and the pack shown again, in seconds.
const AMMO_TOLD_EVERY: float = 1.0
## How near a fallen arrow must land to arrows already lying to be laid with them, as offline.
const ARROWS_GATHER: float = 40.0

## The instance this acts for.
var server: InstanceServer = null

## Arrows spent and not yet told: for each player, how many each bundle spent from holds now.
var _ammo_owed: Dictionary = {}
var _ammo_told_in: float = AMMO_TOLD_EVERY
## Which loosed arrows fall whole: the instance's own stream, made when first asked.
var _arrow_rng: DeterministicRng = null


func _process(delta: float) -> void:
	_ammo_told_in -= delta
	if _ammo_told_in > 0.0:
		return
	_ammo_told_in = AMMO_TOLD_EVERY
	for player: Variant in _ammo_owed.keys():
		_tell_ammo(player as InstancePlayer)


## Takes one arrow for [param player]'s bow out of their bag, and says of what kind; null, and
## told so, when there is none. What is left is told to the service soon after.
func spend_arrow(player: InstancePlayer) -> AmmoItem:
	var weapon: WeaponItem = null if player.delver == null else player.delver.effects.weapon
	if not Archery.is_bow(weapon):
		return null
	var bundle: ItemInstance = Quiver.spend(player.pack.carried.bag, weapon.ammo)
	if bundle == null:
		server.tell(player, "You have no arrows.")
		return null
	var owed: Dictionary = _ammo_owed.get(player, {})
	owed[bundle.item_id] = maxi(0, bundle.charges_remaining)
	_ammo_owed[player] = owed
	return bundle.definition as AmmoItem


## An arrow of [param kind] that [param player] loosed on [param here] stopped at [param at]: laid
## there if it fell whole, with arrows already lying close by if they have room for it.
func arrow_fell(kind: AmmoItem, at: Vector2, player: InstancePlayer, here: InstanceFloor) -> void:
	if _arrow_rng == null:
		_arrow_rng = DeterministicRng.new(server.run_seed).derive("arrows")
	if kind == null or here == null or not Quiver.falls_whole(_arrow_rng, kind):
		return
	var lying_id: int = _arrows_lying_near(here, kind, at)
	var lying: ItemInstance = here.items.get(lying_id, null)
	if not server.service.is_enabled():
		if lying != null and Quiver.merge(lying, Quiver.fallen(kind, 1)):
			here.recount(lying_id)
		else:
			here.lay_item(Quiver.fallen(kind, 1), at)
		return
	# Told what was spent first: the service lays no more arrows than were loosed.
	await _tell_ammo(player)
	var answer: InstanceService.Answer = await server.service.fallen_arrows(
		player.account, String(kind.id), 1, "" if lying == null else lying.item_id
	)
	if not answer.ok:
		return
	var row: Dictionary = answer.body.get("item", {}) as Dictionary
	var made: ItemInstance = Online.item_from_server(row, Profile.get_catalogue())
	if made == null:
		return
	if lying != null and made.item_id == lying.item_id and here.items.get(lying_id) == lying:
		lying.charges_remaining = made.charges_remaining
		here.recount(lying_id)
	else:
		here.lay_item(made, at)


## The thing of arrows like [param kind] lying within reach of [param at] on [param here] with room
## for one more, or nought.
func _arrows_lying_near(here: InstanceFloor, kind: AmmoItem, at: Vector2) -> int:
	for id: int in here.items.keys():
		var item: ItemInstance = here.items[id]
		var thing: SightLedger.Thing = here.things.thing(id)
		if item == null or thing == null or item.definition != kind or not item.kit_of.is_empty():
			continue
		var where: Vector2 = Vector2(
			float(thing.state.get("x", 0.0)), float(thing.state.get("y", 0.0))
		)
		if where.distance_to(at) <= ARROWS_GATHER and Quiver.count_of(item) < kind.stack:
			return id
	return 0


## Tells the service how many arrows each bundle [param player] spent from holds now, and shows
## them their pack again.
func _tell_ammo(player: InstancePlayer) -> void:
	var owed: Dictionary = _ammo_owed.get(player, {})
	_ammo_owed.erase(player)
	if owed.is_empty():
		return
	if server.service.is_enabled():
		for item_id: String in owed.keys():
			await server.service.spend_ammo(player.account, item_id, int(owed[item_id]))
	if not player.ended:
		server.repack(player)


## Tells the service what [param built] holds, so its sources can be opened. Without a service,
## they can be at once.
func declare(built: InstanceFloor) -> void:
	if not server.service.is_enabled():
		built.declared = true
		return
	var answer: InstanceService.Answer = await server.service.declare_floor(
		built.depth, built.declaration()
	)
	built.declared = answer.ok
	if not answer.ok:
		Log.error(
			"Instance", "the service would not keep floor %d: %s" % [built.depth, answer.error()]
		)


## What [param player] brought, as the service says; or the run's issued supplies alone, with no
## service. Null when the service knows of no run of theirs here.
func pack_for(player: InstancePlayer) -> DelverPack:
	if not server.service.is_enabled():
		var issued: DelverPack = DelverPack.new()
		issued.issue(true)
		return issued
	var answer: InstanceService.Answer = await server.service.loadout(player.account)
	if not answer.ok:
		return null
	var skulls: Dictionary = answer.body.get("skulls", {}) as Dictionary
	player.skulls = Vector2i(int(skulls.get("red", 0)), int(skulls.get("purple", 0)))
	var blocked: Variant = answer.body.get("blocked", [])
	server.chat.know_blocks(player, blocked if blocked is Array else [])
	return DelverPack.from_service(answer.body, Profile.get_catalogue())


## [param player] uses the thing they were shown as [param id].
func use(player: InstancePlayer, id: int) -> void:
	var here: InstanceFloor = player.floor
	var thing: SightLedger.Thing = here.things.thing(id)
	# A thing never shown is, to the player, no thing at all.
	if thing == null or not player.ledger.knows(id) or thing.state.get("gone", false):
		return
	var door: Door = here.things.doors.get(id, null)
	if door != null:
		_use_door(player, door)
		return
	if not _within_reach(player, thing):
		server.tell(player, "Too far away.")
		return
	match thing.kind:
		SightLedger.CONTAINER, SightLedger.CREATURE:
			_search(player, thing)
		SightLedger.REMAINS:
			_search_remains(player, thing)
		SightLedger.ITEM:
			_take_item(player, thing)
		SightLedger.GOLD:
			_take_gold(player, thing)
		SightLedger.KEY:
			_take_key(player, thing)
		SightLedger.EXIT:
			extract(player)
		SightLedger.STAIRS:
			_go_down(player)


## Lays out what [param player] carries as [param proposal] says, if it holds what they carry and
## fits; otherwise they are shown how it really lies.
func arrange(player: InstancePlayer, proposal: Dictionary) -> void:
	var entries: int = 0
	for part: String in ["bag", "box", "worn"]:
		var listed: Variant = proposal.get(part, [])
		entries += (listed as Array).size() if listed is Array else MOST_ARRANGED
	var refusal: String = "too_much" if entries > MOST_ARRANGED else player.pack.arrange(proposal)
	if not refusal.is_empty():
		Log.info("Instance", "%s's arrangement refused: %s" % [player.username, refusal])
	server.repack(player)


## [param player] puts [param item_id] down at their feet.
func drop(player: InstancePlayer, item_id: String) -> void:
	var item: ItemInstance = player.pack.find(item_id)
	if item == null:
		server.repack(player)
		return
	if item.bound:
		server.tell(player, "It is bound to you.")
		server.repack(player)
		return
	player.busy = true
	# A bundle put down is put down as it is: what was spent from it is told first.
	await _tell_ammo(player)
	if not item.issued and server.service.is_enabled():
		var answer: InstanceService.Answer = await server.service.drop(player.account, [item_id])
		if not answer.ok:
			player.busy = false
			server.repack(player)
			return
	player.busy = false
	player.pack.remove(item_id)
	if player.delver != null:
		player.floor.lay_item(item, player.delver.global_position + Vector2(0.0, 14.0))
	server.repack(player)


## [param player] drinks a draught of [param kind] from their bag, as a belt key asks: a healing
## draught as the drink key would, or a mana draught, half their mana back, if any is missing.
## Decision 0071.
func drink_kind(player: InstancePlayer, kind: StringName) -> void:
	var chosen: ItemInstance = null
	for item in player.pack.items():
		if item != null and item.definition != null and item.definition.id == kind:
			if chosen == null or (item.issued and not chosen.issued):
				chosen = item
	if chosen == null:
		server.tell(player, "You have none of those.")
		return
	if chosen.definition is DraughtItem:
		drink(player, chosen)
		return
	var draught: ManaDraughtItem = chosen.definition as ManaDraughtItem
	if draught == null or player.delver == null:
		return
	var mana: ManaPool = player.delver.mana
	var missing: float = mana.get_capacity() - mana.get_current()
	if missing <= 0.0:
		server.tell(player, "Your mana is full.")
		return
	player.pack.remove(chosen.item_id)
	player.delver.grant_mana(draught.mana_for(mana.get_capacity(), missing))
	server.tell(player, "You drink a %s." % chosen.get_display_name().to_lower())
	server.repack(player)
	if not chosen.issued and server.service.is_enabled():
		server.service.use(player.account, chosen.item_id)


## [param player] drinks a draught from their bag, if they are hurt and have one: [param chosen]
## when a belt key named it, or the one the pack offers first.
func drink(player: InstancePlayer, chosen: ItemInstance = null) -> void:
	var combat: Combatant = player.delver.get_combatant()
	var health: HealthPool = combat.get_health()
	var missing: float = health.get_capacity() - health.get_current()
	if missing <= 0.0 and not combat.get_poison().is_poisoned() and not combat.curse.is_cursed():
		server.tell(player, "You are not hurt.")
		return
	var draught: ItemInstance = chosen if chosen != null else player.pack.draught()
	if draught == null:
		server.tell(player, "You have nothing to drink.")
		return
	player.pack.remove(draught.item_id)
	var kind: DraughtItem = draught.definition as DraughtItem
	health.heal(kind.heal_for(health.get_capacity(), missing))
	combat.get_poison().cure()
	if kind.lifts_curse:
		combat.curse.lift()
	server.tell(player, "You drink a %s." % draught.get_display_name().to_lower())
	server.repack(player)
	if not draught.issued and server.service.is_enabled():
		server.service.use(player.account, draught.item_id)


## [param player]'s delver fell, struck last by [param source]. Bound to each delver's
## [signal NetDelver.fell].
func fall(source: String, player: InstancePlayer) -> void:
	if player.ended or player.falling:
		return
	player.falling = true
	player.fell_tick = NetworkTime.tick
	var ending: Dictionary = {"outcome": "died"}
	if source.begins_with("player:"):
		ending["killer"] = source.trim_prefix("player:")
		ending["cause"] = "player"
	elif source.begins_with("creature:"):
		ending["creature"] = source.trim_prefix("creature:")
		ending["cause"] = "creature"
	elif source == "trap":
		ending["cause"] = "trap"
	else:
		ending["cause"] = "other"
	# A killer who is themselves is no killer: a trap of their own making, or a bolt reflected.
	if ending.get("killer", "") == player.account:
		ending.erase("killer")
		ending["cause"] = "other"
	if ending.has("killer"):
		_judge(player, str(ending["killer"]), ending)
	await get_tree().create_timer(FALL_SECONDS).timeout
	await _end(player, ending)


## [param player] walks away from their run, by leaving or by being held too long: a death,
## caused by nothing.
func abandon(player: InstancePlayer) -> void:
	if player.ended or player.falling:
		return
	await _end(player, {"outcome": "abandoned", "cause": "abandoned"})


## [param player] goes out through the gate, home with everything they carry.
func extract(player: InstancePlayer) -> void:
	if player.ended or player.falling:
		return
	NoiseBus.announce(player.delver, player.delver.global_position, 300.0, &"extract")
	await _end(player, {"outcome": "extracted"})


## Settles [param player]'s run as [param ending] says, tells them what it came to, and lets them
## go. A loss leaves what they carried at risk lying where they fell.
func _end(player: InstancePlayer, ending: Dictionary) -> void:
	player.ended = true
	var at: Vector2 = (
		player.delver.global_position if player.delver != null else player.floor.offset()
	)
	ending["safe_box"] = player.pack.safe_box_ids()
	# What each bundle spent from holds as the run ends, settled with it.
	ending["ammo"] = _ammo_owed.get(player, {}).duplicate()
	_ammo_owed.erase(player)
	var lost: bool = ending["outcome"] != "extracted"
	var left: Array[ItemInstance] = []
	var summary: Dictionary = {"outcome": ending["outcome"]}
	if server.service.is_enabled():
		var answer: InstanceService.Answer = await server.service.settle(player.account, ending)
		summary = answer.body if answer != null else {}
		summary["outcome"] = ending["outcome"]
		var catalogue: ItemCatalogue = Profile.get_catalogue()
		for row: Variant in summary.get("dropped", []):
			var item: ItemInstance = Online.item_from_server(row as Dictionary, catalogue)
			if item != null:
				left.append(item)
	for item in _at_risk(player.pack):
		# What is issued goes nowhere the service knows of, but lies with the rest all the same;
		# and with no service, everything at risk does, bar what is bound to its owner.
		if lost and (item.issued or (not server.service.is_enabled() and not item.bound)):
			left.append(item)
	Log.info(
		"Instance", "%s's run ended: %s%s" % [player.username, ending["outcome"], _cause_of(ending)]
	)
	if player.is_connected_now():
		server.feed.end_run.rpc_id(player.peer, str(ending["outcome"]), summary)
	if lost:
		# Lying the way they fell, and as far through falling as their delver was; one who walked
		# away falls now.
		var facing: int = (
			int(player.delver.facing) if player.delver != null else Facing.Direction.SOUTH
		)
		var fell: int = player.fell_tick if player.fell_tick >= 0 else NetworkTime.tick
		player.floor.lay_remains(player.username, left, at, facing, fell)
	server.fell_from_floor(player)
	if not player.is_connected_now():
		server.let_go(player)


## Whether [param killer]'s killing of [param player] was unprovoked or a betrayal, judged as it
## happens; the killer carries the skull it earns from now, as others see them (decision 0056).
func _judge(player: InstancePlayer, killer: String, ending: Dictionary) -> void:
	var at: float = server.clock()
	var skulled: bool = player.skulls.x > 0 or player.skulls.y > 0
	var unprovoked: bool = server.judge.unprovoked(killer, player.account, skulled, at)
	var betrayal: bool = server.judge.betrayal(
		killer,
		player.account,
		server.parties.party_of(killer),
		server.parties.party_of(player.account),
		at
	)
	ending["unprovoked"] = unprovoked
	ending["betrayal"] = betrayal
	var marked: InstancePlayer = server.players.get(killer, null)
	if marked == null:
		return
	if unprovoked:
		marked.skulls.x = 3
	if betrayal:
		marked.skulls.y = 10


static func _cause_of(ending: Dictionary) -> String:
	if ending.get("betrayal", false):
		return ", killed by a player, betrayal"
	if ending.get("unprovoked", false):
		return ", killed by a player, unprovoked"
	if ending.has("killer"):
		return ", killed by a player"
	if ending.has("creature"):
		return ", killed by %s" % ending["creature"]
	return ""


## Everything a death forfeits: the bag and the body, never the safe box.
static func _at_risk(pack: DelverPack) -> Array[ItemInstance]:
	return pack.carried.items_at_risk()


func _within_reach(player: InstancePlayer, thing: SightLedger.Thing) -> bool:
	var from: Vector2 = player.delver.global_position
	var at: Vector2 = Vector2(float(thing.state.get("x", 0.0)), float(thing.state.get("y", 0.0)))
	var source: InstanceThings.Source = player.floor.things.source_of.get(thing.id, null)
	if source != null and source.node is Interactable:
		at = (source.node as Interactable).interaction_point(from)
	return at.distance_to(from) <= NetDelver.REACH + REACH_SLACK


func _use_door(player: InstancePlayer, door: Door) -> void:
	var from: Vector2 = player.delver.global_position
	if door.interaction_point(from).distance_to(from) > NetDelver.REACH + REACH_SLACK:
		server.tell(player, "Too far away.")
		return
	if door.closed and door.locked:
		if not player.pack.keys.has(door.key_id):
			server.tell(player, door.refusal())
			return
		door.locked = false
		server.tell(player, "The key turns.")
	door.closed = not door.closed


## Searches an urn, a chest or a body: what it held, decided by the service, is laid round it.
func _search(player: InstancePlayer, thing: SightLedger.Thing) -> void:
	var here: InstanceFloor = player.floor
	var source: InstanceThings.Source = here.things.source_of.get(thing.id, null)
	if source == null or source.opened:
		return
	if source.kind == "creature" and not thing.state.get("dead", false):
		return
	source.opened = true
	player.busy = true
	var opened: Dictionary = await _open(player, here, source)
	player.busy = false
	if opened.is_empty():
		source.opened = false
		server.tell(player, "The vault did not answer. Try again.")
		return
	var at: Vector2 = Vector2(float(thing.state.get("x", 0.0)), float(thing.state.get("y", 0.0)))
	NoiseBus.announce(source.node, at, SEARCH_LOUDNESS, &"search")
	thing.state["searched"] = true
	var searched: LootSource = source.node as LootSource
	if searched != null:
		searched.mark_searched()
	var found: Array = opened.get("items", [])
	var gold: int = int(opened.get("gold", 0))
	var spots: Array[Vector2] = here.scatter(at, found.size() + (1 if gold > 0 else 0))
	for index in found.size():
		here.lay_item(found[index] as ItemInstance, spots[index])
	if gold > 0:
		here.lay_gold(str(opened.get("pile", "")), gold, spots[found.size()])
	if found.is_empty() and gold <= 0:
		server.tell(player, "Nothing of use.")


## What [param source] held: {"items": Array[ItemInstance], "gold", "pile"}, or nothing when the
## service did not answer.
func _open(
	player: InstancePlayer, here: InstanceFloor, source: InstanceThings.Source
) -> Dictionary:
	if not server.service.is_enabled():
		return _roll_here(here, source)
	while not here.declared:
		await get_tree().create_timer(0.25).timeout
	var answer: InstanceService.Answer = await server.service.claim(
		player.account, here.depth, source.index
	)
	if not answer.ok:
		return {}
	var catalogue: ItemCatalogue = Profile.get_catalogue()
	var items: Array = []
	for row: Variant in answer.body.get("items", []):
		var item: ItemInstance = Online.item_from_server(row as Dictionary, catalogue)
		if item != null:
			items.append(item)
	return {
		"items": items,
		"gold": int(answer.body.get("gold", 0)),
		"pile": str(answer.body.get("pile", "")),
	}


## What [param source] holds by the offline rules, from the instance's own seed: for an instance
## no service keeps, as a test's is.
func _roll_here(here: InstanceFloor, source: InstanceThings.Source) -> Dictionary:
	var stream: DeterministicRng = DeterministicRng.new(server.run_seed).derive(
		"loot:%d" % here.depth
	)
	var table: LootTable = null
	if source.node is LootSource:
		table = (source.node as LootSource).loot_table
	elif source.node is Enemy:
		table = (source.node as Enemy).definition.loot_table
	var items: Array = LootRoller.roll_for_source(table, here.depth, source.index, stream)
	var gold: int = LootRoller.gold_for_source(table, here.depth, source.index, stream)
	return {"items": items, "gold": gold, "pile": ""}


## Searches what a fallen delver left: everything they lost is laid round it.
func _search_remains(player: InstancePlayer, thing: SightLedger.Thing) -> void:
	var here: InstanceFloor = player.floor
	if thing.state.get("searched", false):
		return
	thing.state["searched"] = true
	var left: Array = here.remains.get(thing.id, [])
	here.remains.erase(thing.id)
	var at: Vector2 = Vector2(float(thing.state.get("x", 0.0)), float(thing.state.get("y", 0.0)))
	NoiseBus.announce(player.delver, at, SEARCH_LOUDNESS, &"search")
	var spots: Array[Vector2] = here.scatter(at, left.size())
	for index in left.size():
		here.lay_item(left[index] as ItemInstance, spots[index])
	if left.is_empty():
		server.tell(player, "Nothing of use.")


## Picks up an item lying on the floor, if the bag has room: the one way an item comes into it.
func _take_item(player: InstancePlayer, thing: SightLedger.Thing) -> void:
	var here: InstanceFloor = player.floor
	var item: ItemInstance = here.items.get(thing.id, null)
	if item == null:
		return
	if item.definition is ReagentItem:
		# Counted into the satchel, never into a cell; the service counted it when it was found.
		here.take(thing.id)
		player.pack.carried.satchel.add(item.definition.id, 1)
		server.repack(player)
		return
	# Arrows go into a bundle carried with room for all of them, or take a cell of their own.
	var into: ItemInstance = Quiver.room_for(player.pack.carried.bag, item)
	if into == null and not player.pack.carried.bag.find_fit(item).found:
		server.tell(player, "No room in the pack.")
		return
	here.items.erase(thing.id)
	player.busy = true
	if into != null:
		# Told first, so the service adds to the count the bundle really holds.
		await _tell_ammo(player)
	if not item.issued and server.service.is_enabled():
		var answer: InstanceService.Answer = await server.service.pick_up(
			player.account, item.item_id, "" if into == null else into.item_id
		)
		if not answer.ok:
			player.busy = false
			if answer.status != 404:
				here.items[thing.id] = item
			else:
				here.take(thing.id)
			return
	player.busy = false
	here.take(thing.id)
	if into != null and Quiver.merge(into, item):
		server.repack(player)
		return
	if not player.pack.take(item):
		# The bag filled while the service answered: it lies at their feet instead.
		here.lay_item(item, player.delver.global_position + Vector2(0.0, 14.0))
	server.repack(player)


## Picks up gold: a pile of the floor's own, opened by whoever reaches it first, or gold tipped out
## of something.
func _take_gold(player: InstancePlayer, thing: SightLedger.Thing) -> void:
	var here: InstanceFloor = player.floor
	var source: InstanceThings.Source = here.things.source_of.get(thing.id, null)
	var amount: int = 0
	player.busy = true
	if source != null:
		if source.opened:
			player.busy = false
			return
		source.opened = true
		var opened: Dictionary = await _open_pile(player, here, source)
		amount = int(opened.get("gold", 0))
		if opened.is_empty():
			source.opened = false
	elif here.piles.has(thing.id):
		var pile: String = here.piles[thing.id]
		var held: int = int(here.pile_gold.get(thing.id, 0))
		here.piles.erase(thing.id)
		amount = held
		if not pile.is_empty() and server.service.is_enabled():
			var answer: InstanceService.Answer = await server.service.pick_up_gold(
				player.account, pile
			)
			amount = int(answer.body.get("gold", 0)) if answer.ok else 0
	player.busy = false
	if amount <= 0:
		return
	here.take(thing.id)
	player.pack.purse += amount
	server.tell(player, "Took %d gold." % amount)
	server.repack(player)


func _open_pile(
	player: InstancePlayer, here: InstanceFloor, source: InstanceThings.Source
) -> Dictionary:
	if not server.service.is_enabled():
		var pile: GoldPile = source.node as GoldPile
		return {"gold": 0 if pile == null else pile.amount}
	return await _open(player, here, source)


## Picks up a key for a locked door on this floor.
func _take_key(player: InstancePlayer, thing: SightLedger.Thing) -> void:
	var key: DungeonKey = player.floor.things.keys.get(thing.id, null)
	if key == null:
		return
	player.floor.take(thing.id)
	player.pack.keys[key.key_id] = true
	server.tell(player, "Took a key for a locked door.")


## Goes down the stairs to the next floor: the service is told first, so the run is as deep as
## the delver.
func _go_down(player: InstancePlayer) -> void:
	player.busy = true
	if server.service.is_enabled():
		var answer: InstanceService.Answer = await server.service.descend(player.account)
		if not answer.ok:
			player.busy = false
			server.tell(player, "The way down will not open.")
			return
	player.busy = false
	if player.ended or player.delver == null:
		return
	# Keys open this floor's locks only.
	player.pack.keys.clear()
	server.move_to_floor(player, player.floor.depth + 1)
