class_name ChatRoom
extends RefCounted
## Who may hear whom in an instance, and what each was said (decision 0057), as its instance
## server keeps it. It holds:
## - when each player last spoke, so nobody speaks more than a line a second;
## - whom each has muted, for this instance, and blocked, for good;
## - the last lines said to each, for a report;
## - the reports each has made.
##
## Bookkeeping by account alone. Where anybody stands, and so who is near enough to hear, is the
## server's to judge ([ChatRules]).

## How many of the lines said to a player are kept, for a report: the last fifty.
const KEPT_LINES: int = 50
## How many reports one player may make in an instance.
const REPORTS_EACH: int = 5

## A line from a player who spoke again too soon.
const TOO_FAST: String = "too_fast"

## When each player last spoke, by account.
var _last_said: Dictionary = {}
## Whom each player has muted, by account: a set of accounts.
var _muted: Dictionary = {}
## Whom each player has blocked, by account: a set of accounts.
var _blocked: Dictionary = {}
## The last lines said to each player, oldest first.
var _heard: Dictionary = {}
## Whom each player has reported, by account: a set of accounts.
var _reported: Dictionary = {}
var _next_line: int = 1


## Whether [param account] may speak at [param at]: nothing, or why not. Spoken, the time is kept.
func speak(account: String, at: float) -> String:
	if _last_said.has(account) and at - float(_last_said[account]) < ChatRules.SECONDS_BETWEEN:
		return TOO_FAST
	_last_said[account] = at
	return ""


## A number for the next line said, never used before in the instance.
func next_line() -> int:
	_next_line += 1
	return _next_line - 1


## [param listener] mutes [param speaker], or lets them be heard again.
func mute(listener: String, speaker: String, muted: bool) -> void:
	var others: Dictionary = _muted.get(listener, {})
	if muted:
		others[speaker] = true
	else:
		others.erase(speaker)
	_muted[listener] = others


## [param blocker] blocks [param blocked]: neither hears the other.
func block(blocker: String, blocked: String) -> void:
	var others: Dictionary = _blocked.get(blocker, {})
	others[blocked] = true
	_blocked[blocker] = others


## Everyone [param account] blocked before they came in, as the service keeps it.
func set_blocks(account: String, blocked: Array) -> void:
	var others: Dictionary = {}
	for other: Variant in blocked:
		others[str(other)] = true
	_blocked[account] = others


## Whether either of [param one] and [param other] has blocked the other.
func is_blocked_between(one: String, other: String) -> bool:
	return (
		(_blocked.get(one, {}) as Dictionary).has(other)
		or (_blocked.get(other, {}) as Dictionary).has(one)
	)


## Whether what [param speaker] says may reach [param listener]: not when either has blocked the
## other, nor when the listener has muted them.
func may_hear(listener: String, speaker: String) -> bool:
	if listener == speaker or (_muted.get(listener, {}) as Dictionary).has(speaker):
		return false
	return not is_blocked_between(listener, speaker)


## Keeps [param line] as said to [param listener]: {"id", "from", "name", "text", "at", "channel",
## "named"}, its text as it was said, before any word was hidden.
func heard(listener: String, line: Dictionary) -> void:
	var kept: Array = _heard.get(listener, [])
	kept.append(line)
	if kept.size() > KEPT_LINES:
		kept = kept.slice(kept.size() - KEPT_LINES)
	_heard[listener] = kept


## Line [param id] as it was said to [param listener], or empty if it never was or is forgotten.
func line_heard(listener: String, id: int) -> Dictionary:
	for line: Dictionary in _heard.get(listener, []):
		if int(line["id"]) == id:
			return line
	return {}


## The lines [param speaker] said to [param listener] that are still kept, as a report keeps them:
## {"text", "at", "channel"}.
func lines_from(listener: String, speaker: String) -> Array:
	var lines: Array = []
	for line: Dictionary in _heard.get(listener, []):
		if str(line["from"]) == speaker:
			lines.append({"text": line["text"], "at": line["at"], "channel": line["channel"]})
	return lines


## Whether [param reporter] may report [param reported]: once each in an instance, and
## [constant REPORTS_EACH] at most. Allowed, the report is counted.
func report(reporter: String, reported: String) -> bool:
	var others: Dictionary = _reported.get(reporter, {})
	if reporter == reported or others.has(reported) or others.size() >= REPORTS_EACH:
		return false
	others[reported] = true
	_reported[reporter] = others
	return true


## Lets go of [param account] as a listener and a speaker, once they have left the instance: what
## they were said, whom they muted, and when they last spoke. Their blocks stand, and so do the
## lines they said to others, which may still be reported.
func forget(account: String) -> void:
	_last_said.erase(account)
	_muted.erase(account)
	_heard.erase(account)
