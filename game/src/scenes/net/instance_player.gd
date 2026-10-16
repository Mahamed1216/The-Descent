class_name InstancePlayer
extends RefCounted
## One player in an instance, as its instance server keeps them (decision 0055): who they are,
## the delver they steer, what they have been shown, what they carry, and which floor they are on.
## Kept while they are connected and while they are held after dropping; let go once their run is
## settled.

## Who they are, from the ticket that let them in.
var account: String = ""
var username: String = ""
var party: String = ""
## Their connection, or nought while they are held.
var peer: int = 0
var delver: NetDelver = null
var ledger: SightLedger = SightLedger.new()
## The two things others see of them: their body, and the light they carry.
var body: SightLedger.Thing = null
var glow: SightLedger.Thing = null
var pack: DelverPack = null
var floor: InstanceFloor = null
## Whether their run is over and settled, or being settled.
var ended: bool = false
## Whether they have fallen and are about to be settled: nothing more is done for them, and a
## dropped connection holds nobody.
var falling: bool = false
## The network tick they began to fall on, or -1: the body they leave is seen to go on falling from
## where their delver was in its fall, not to fall again from its feet.
var fell_tick: int = -1
## Whether something they asked for is still being done, so they ask for one thing at a time.
var busy: bool = false
## Whether the server made them for itself, for measuring how hard it works: looked for as a
## connected player is, and told nothing (decision 0059).
var bot: bool = false
## How hurt they were when last told.
var told_vitals: Dictionary = {}
## The skulls they carry: games of red left in x, of purple in y (decision 0056). Shown beside
## their name to whoever sees them.
var skulls: Vector2i = Vector2i.ZERO
## Their party as they were last told it.
var told_party: Array = []
## What their next look is taken with, and what it found, while looks are taken on other threads.
var sight: SightLedger.Glance = null
## How many looks have been taken for them: every few, what they see is taken into memory though
## nothing moved.
var looks_taken: int = 0
var news: SightLedger.News = null


func _init(ticket: InstanceTicket = null) -> void:
	if ticket == null:
		return
	account = ticket.account_id
	username = ticket.username
	party = ticket.party_id if not ticket.party_id.is_empty() else ticket.account_id


## Whether they are connected now.
func is_connected_now() -> bool:
	return peer != 0


## Whether they can speak, aloud or in writing: connected, standing, alive, and their run not over
## (decisions 0057 and 0058).
func can_speak() -> bool:
	return peer != 0 and delver != null and not delver.dead and not ended and not falling


## Whether what is said can reach them: connected, standing, and their run not over.
func can_hear() -> bool:
	return peer != 0 and delver != null and not ended


## Whether they can act: connected, standing, alive, and their run not over.
func can_act() -> bool:
	return (
		peer != 0 and delver != null and not delver.dead and not ended and not falling and not busy
	)
