class_name KillJudge
extends RefCounted
## Whether a player's killing of another was unprovoked, and whether it was a betrayal, as the
## owner chose on 7 October 2026 (decision 0056). The instance server keeps one, notes every blow
## between players and every leaving of a party, and asks it when one player kills another; the
## service marks the killer with the skull the answer earns.
##
## - **Unprovoked:** the victim had not struck the killer in the last minute, and carried no
##   skull. Killing in self-defence, or killing a skulled player, earns nothing.
## - **Betrayal:** the victim was in the killer's own party, or in a party the killer had left in
##   the last minute, so leaving first does not dodge it.

## How long a blow provokes, and how long after leaving a party a killing is still a betrayal, in
## seconds.
const PROVOKED_FOR: float = 60.0
const LEFT_FOR: float = 60.0

## When each striker last struck each victim: victim, then striker, then the time.
var _struck: Dictionary = {}
## The parties each player left, and when: account, then [party, time] pairs.
var _left: Dictionary = {}


## Notes that [param striker] struck [param victim] at [param at] seconds.
func struck(victim: String, striker: String, at: float) -> void:
	if victim == striker or victim.is_empty() or striker.is_empty():
		return
	var by: Dictionary = _struck.get(victim, {})
	by[striker] = at
	_struck[victim] = by


## Notes that [param account] left [param party] at [param at] seconds.
func left(account: String, party: String, at: float) -> void:
	var gone: Array = _left.get(account, [])
	gone.append([party, at])
	_left[account] = gone


## Whether [param killer]'s killing of [param victim] at [param at] was unprovoked:
## [param victim_skulled] when the victim carried a skull of either colour.
func unprovoked(killer: String, victim: String, victim_skulled: bool, at: float) -> bool:
	if victim_skulled or killer == victim:
		return false
	var struck_killer: Dictionary = _struck.get(killer, {})
	if not struck_killer.has(victim):
		return true
	return at - float(struck_killer[victim]) > PROVOKED_FOR


## Whether [param killer]'s killing of [param victim] at [param at] was a betrayal: the victim was
## in the killer's party ([param killer_party] and [param victim_party] the same), or in one the
## killer left within the last minute.
func betrayal(
	killer: String, victim: String, killer_party: String, victim_party: String, at: float
) -> bool:
	if killer == victim:
		return false
	if killer_party == victim_party:
		return true
	for entry: Array in _left.get(killer, []):
		if str(entry[0]) == victim_party and at - float(entry[1]) <= LEFT_FOR:
			return true
	return false
