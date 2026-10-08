class_name InstanceInvites
extends Node
## Parties made in the dark (decision 0056), on the instance server: a player invites another they
## see within speaking range, who answers within thirty seconds; and a player leaves their party.
## The parties themselves are [InstanceParties]'; whether a killing was a betrayal, [KillJudge]'s.

var _server: InstanceServer = null


## Takes invitations, answers and leavings in [param server]'s instance.
func setup(server: InstanceServer) -> void:
	_server = server
	server.talk.invite_asked.connect(_on_invite_asked)
	server.talk.invite_answered.connect(_on_invite_answered)
	server.talk.party_left.connect(_on_party_left)


## A player invites the player they were shown as [param thing_id], if they see them now, within
## speaking range: the invited player is told who asks, and has thirty seconds to answer.
func _on_invite_asked(peer: int, thing_id: int) -> void:
	var player: InstancePlayer = _server.player_of(peer)
	if player == null or not _server.admit(peer, &"invite") or not player.can_act():
		return
	var invited: InstancePlayer = _shown_player(player, thing_id)
	if invited == null:
		return
	if _server.chat.blocked_between(player, invited):
		_server.tell(player, "They cannot be asked.")
		return
	var apart: float = invited.delver.global_position.distance_to(player.delver.global_position)
	if apart > InstanceParties.SPEAKING_RANGE:
		_server.tell(player, "Too far to be heard.")
		return
	var number: Variant = _server.parties.invite(player.account, invited.account, _server.clock())
	if number is String:
		_server.tell(player, _why_not_invited(str(number)))
		return
	_server.tell(player, "You invite %s." % invited.username)
	(
		_server
		. talk
		. show_invitation
		. rpc_id(
			invited.peer,
			{
				"number": number,
				"name": player.username,
				"rs": player.skulls.x,
				"ps": player.skulls.y,
				"seconds": InstanceParties.INVITE_SECONDS,
			}
		)
	)


## The player [param player] is shown as [param thing_id] now, on their floor, standing and in, or
## null.
func _shown_player(player: InstancePlayer, thing_id: int) -> InstancePlayer:
	if not player.ledger.knows(thing_id):
		return null
	for other: InstancePlayer in _server.players.values():
		if other.body == null or other.body.id != thing_id:
			continue
		var standing: bool = other.delver != null and other.floor == player.floor
		if standing and other.is_connected_now() and not other.ended and not other.falling:
			return other
	return null


static func _why_not_invited(refusal: String) -> String:
	match refusal:
		InstanceParties.TOGETHER:
			return "You are in a party together already."
		InstanceParties.FULL:
			return "Your party is full."
		InstanceParties.INVITED:
			return "They have been asked already."
	return "They cannot be asked."


## A player answers an invitation: accepted, they leave their party for the inviter's.
func _on_invite_answered(peer: int, number: int, accepted: bool) -> void:
	var player: InstancePlayer = _server.player_of(peer)
	if player == null or not _server.admit(peer, &"answer") or player.ended:
		return
	var inviter: InstancePlayer = _server.players.get(_server.parties.inviter_of(number), null)
	var answered: Dictionary = _server.parties.answer(
		number, player.account, accepted, _server.clock()
	)
	if answered.has("refusal"):
		_server.tell(player, "The invitation has lapsed.")
		return
	if not accepted:
		if inviter != null:
			_server.tell(inviter, "%s declines." % player.username)
		return
	if answered.has("left") and str(answered["left"]) != str(answered["joined"]):
		_server.judge.left(player.account, str(answered["left"]), _server.clock())
	_server.tell(player, "You join the party.")
	if inviter != null:
		_server.tell(inviter, "%s joins your party." % player.username)


## A player leaves their party, a party of their own again.
func _on_party_left(peer: int) -> void:
	var player: InstancePlayer = _server.player_of(peer)
	if player == null or not _server.admit(peer, &"party_left"):
		return
	var old: String = _server.parties.leave(player.account)
	if old.is_empty():
		return
	_server.judge.left(player.account, old, _server.clock())
	_server.tell(player, "You leave the party.")
