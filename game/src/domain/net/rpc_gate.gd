class_name RpcGate
extends RefCounted
## How often each player's machine may ask the instance server for each thing (decision 0059).
##
## Each kind of request has an allowance: so many a second, and so many at once. A request past
## it is refused unread, before anything is done for it. A machine refused
## [constant FLOOD_REFUSALS] times within [constant FLOOD_SECONDS] is flooding, and the server lets
## its connection go; its player is then held, as for any dropped connection.
##
## The allowances are far past what a player at the keys can ask for, so only a machine not playing
## fair ever meets them. Chat and voice keep rules of their own beneath these ([ChatRoom],
## [VoiceTraffic]): a line a second, sixty frames a second.

## Each kind: how many a second, and how many at once.
const ALLOWANCES: Dictionary = {
	&"use": [4.0, 8.0],
	&"arrange": [2.0, 4.0],
	&"drop": [4.0, 8.0],
	&"drink": [2.0, 4.0],
	&"leave": [1.0, 3.0],
	&"warp": [2.0, 4.0],
	&"invite": [1.0, 3.0],
	&"answer": [2.0, 4.0],
	&"party_left": [1.0, 3.0],
	&"say": [3.0, 5.0],
	&"act": [2.0, 5.0],
	&"voice": [80.0, 120.0],
}
## Refused this many times within this many seconds, a machine is flooding.
const FLOOD_REFUSALS: int = 100
const FLOOD_SECONDS: float = 5.0

## What is left of each allowance, by peer and then kind, and when it was last filled.
var _left: Dictionary = {}
var _filled_at: Dictionary = {}
## When each peer's count of refusals began, and the count.
var _refusals_since: Dictionary = {}
var _refusals: Dictionary = {}


## Whether [param peer] may ask for [param kind] at [param at]. Allowed, it is counted; refused,
## the refusal is.
func allow(peer: int, kind: StringName, at: float) -> bool:
	var allowance: Array = ALLOWANCES.get(kind, [1.0, 1.0])
	var left: Dictionary = _left.get(peer, {})
	var filled: Dictionary = _filled_at.get(peer, {})
	var since: float = float(filled.get(kind, at))
	var now_left: float = minf(
		float(allowance[1]),
		float(left.get(kind, allowance[1])) + float(allowance[0]) * (at - since)
	)
	filled[kind] = at
	_filled_at[peer] = filled
	if now_left < 1.0:
		left[kind] = now_left
		_left[peer] = left
		_refuse(peer, at)
		return false
	left[kind] = now_left - 1.0
	_left[peer] = left
	return true


## Whether [param peer] is flooding: refused too often of late.
func is_flooding(peer: int) -> bool:
	return int(_refusals.get(peer, 0)) >= FLOOD_REFUSALS


## Lets go of [param peer], gone.
func forget(peer: int) -> void:
	for kept: Dictionary in [_left, _filled_at, _refusals_since, _refusals]:
		kept.erase(peer)


func _refuse(peer: int, at: float) -> void:
	if not _refusals_since.has(peer) or at - float(_refusals_since[peer]) > FLOOD_SECONDS:
		_refusals_since[peer] = at
		_refusals[peer] = 0
	_refusals[peer] = int(_refusals[peer]) + 1
