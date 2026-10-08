class_name InstanceParties
extends RefCounted
## Who is in which party in an instance, and the invitations between players who meet there
## (decision 0056).
##
## Everybody comes in with the party they queued with, or alone, as a party of their own. Two who
## meet in the dark can make a party: one invites the other, who has thirty seconds to answer, and
## accepting leaves whatever party they were in. A party is three at most. Anybody may leave at any
## time, and is a party of their own again. Which party somebody is in is all others ever learn of
## it here: never where its members are.

## How many go down together.
const SIZE: int = 3
## How long an invitation stands, in seconds.
const INVITE_SECONDS: float = 30.0
## How near another player must be to be asked: within speaking range, twelve tiles, as a word
## carries ([ChatRules]).
const SPEAKING_RANGE: float = ChatRules.RANGE

## Why an invitation was refused.
const TOGETHER: String = "already_together"
const FULL: String = "party_full"
const INVITED: String = "already_invited"
const GONE: String = "invitation_gone"

## Which party each player is in, by account.
var _party_of: Dictionary = {}
## Each open invitation, by its number: [from, to, party, time].
var _invites: Dictionary = {}
var _next_invite: int = 1


## [param account] is in the instance, with [param party]: their own account when alone.
func join(account: String, party: String) -> void:
	_party_of[account] = party if not party.is_empty() else account


## [param account] is gone from the instance: out of every party and every invitation.
func remove(account: String) -> void:
	_party_of.erase(account)
	for number: int in _invites.keys():
		var invite: Array = _invites[number]
		if invite[0] == account or invite[1] == account:
			_invites.erase(number)


## The party [param account] is in.
func party_of(account: String) -> String:
	return _party_of.get(account, account)


## Everybody in the instance in [param party].
func members(party: String) -> Array[String]:
	var found: Array[String] = []
	for account: String in _party_of.keys():
		if _party_of[account] == party:
			found.append(account)
	return found


## Whether [param account] shares a party with anybody.
func is_in_a_party(account: String) -> bool:
	return members(party_of(account)).size() > 1


## [param from] invites [param to] to their party at [param at] seconds. The invitation's number,
## or a refusal.
func invite(from: String, to: String, at: float) -> Variant:
	var party: String = party_of(from)
	if party_of(to) == party:
		return TOGETHER
	if members(party).size() >= SIZE:
		return FULL
	for number: int in _invites.keys():
		var open: Array = _invites[number]
		if open[0] == from and open[1] == to and at - float(open[3]) <= INVITE_SECONDS:
			return INVITED
	var number: int = _next_invite
	_next_invite += 1
	_invites[number] = [from, to, party, at]
	return number


## The player invitation [param number] is from, or nothing for none.
func inviter_of(number: int) -> String:
	return str((_invites.get(number, ["", "", "", 0.0]) as Array)[0])


## [param to] answers invitation [param number] at [param at] seconds. Accepted, they leave their
## party for the inviter's. The party they left, or a refusal; nothing for a decline.
func answer(number: int, to: String, accepted: bool, at: float) -> Dictionary:
	var invite: Array = _invites.get(number, [])
	_invites.erase(number)
	if invite.is_empty() or invite[1] != to or at - float(invite[3]) > INVITE_SECONDS:
		return {"refusal": GONE}
	if not accepted:
		return {}
	var inviter: String = invite[0]
	if not _party_of.has(inviter):
		return {"refusal": GONE}
	var party: String = party_of(inviter)
	if members(party).size() >= SIZE:
		return {"refusal": FULL}
	var old: String = party_of(to)
	_party_of[to] = party
	return {"left": old, "joined": party}


## [param account] leaves their party, a party of their own again. The party they left, or nothing
## when they were already alone.
func leave(account: String) -> String:
	var old: String = party_of(account)
	if members(old).size() <= 1:
		return ""
	# A party of their own, named afresh: the one they left may be named for them, as a party
	# begun by somebody who came alone is.
	_party_of[account] = "%s#%d" % [account, _next_invite]
	_next_invite += 1
	return old


## Lets go of invitations past their time, at [param at] seconds.
func expire(at: float) -> void:
	for number: int in _invites.keys():
		if at - float((_invites[number] as Array)[3]) > INVITE_SECONDS:
			_invites.erase(number)
