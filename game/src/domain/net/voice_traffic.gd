class_name VoiceTraffic
extends RefCounted
## What each player is saying aloud, as an instance server keeps it (decision 0058):
## - how many packets each sent this second, so nobody sends more than
##   [constant VoiceRules.PACKETS_A_SECOND];
## - which utterance each is in, so a listener who cannot see them hears each as a voice of its own,
##   under a number that says nothing of who it is.
##
## Counts and numbers only: no voice is ever kept.

## When each player's second began, and how many packets they sent in it, by account.
var _second_began: Dictionary = {}
var _sent: Dictionary = {}
## When each player last sent a packet, the frame it was, and the number of what they are saying.
var _last_at: Dictionary = {}
var _last_frame: Dictionary = {}
var _utterance: Dictionary = {}
var _next_utterance: int = 1


## Whether a packet from [param account] at [param at] may pass: within the second's allowance.
## Allowed, it is counted.
func allow(account: String, at: float) -> bool:
	if not _second_began.has(account) or at - float(_second_began[account]) >= 1.0:
		_second_began[account] = at
		_sent[account] = 0
	if int(_sent[account]) >= VoiceRules.PACKETS_A_SECOND:
		return false
	_sent[account] = int(_sent[account]) + 1
	return true


## The number of what [param account] is saying now, as those who cannot see them are told it:
## below nought, so it is never the number of anything seen, and a new one when they begin again,
## after a pause or from frame nought.
func utterance(account: String, frame: int, at: float) -> int:
	var fresh: bool = (
		not _utterance.has(account)
		or at - float(_last_at[account]) > VoiceRules.PAUSE_SECONDS
		or (frame < int(_last_frame[account]) and frame < 8)
	)
	if fresh:
		_utterance[account] = -_next_utterance
		_next_utterance += 1
	_last_at[account] = at
	_last_frame[account] = frame
	return int(_utterance[account])


## Lets go of [param account], gone from the instance.
func forget(account: String) -> void:
	for kept: Dictionary in [_second_began, _sent, _last_at, _last_frame, _utterance]:
		kept.erase(account)
