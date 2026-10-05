class_name ContractEntry
extends RefCounted
## One contract on the board, as the server describes it. Decision 0037.
##
## Shown and never decided: what is on the board, how far the player has come and what it
## pays are all the server's, counted from runs it settled. Routine contracts pay gold; hard
## ones pay coin from the treasury.

var id: String = ""
var title: String = ""
var text: String = ""
## "daily" or "weekly".
var cadence: String = ""
## The board it belongs to: "2026-10-04" or "2026-W40". Collecting names it.
var period: String = ""
var hard: bool = false
var progress: int = 0
var target: int = 1
var completed: bool = false
var collected: bool = false
var reward_gold: int = 0
var reward_coin: int = 0


## An entry from one row of the server's board.
static func from_dictionary(row: Dictionary) -> ContractEntry:
	var entry: ContractEntry = ContractEntry.new()
	entry.id = str(row.get("id", ""))
	entry.title = str(row.get("title", ""))
	entry.text = str(row.get("text", ""))
	entry.cadence = str(row.get("cadence", "daily"))
	entry.period = str(row.get("period", ""))
	entry.hard = str(row.get("tier", "routine")) == "hard"
	entry.target = maxi(1, int(row.get("target", 1)))
	entry.progress = clampi(int(row.get("progress", 0)), 0, entry.target)
	entry.completed = bool(row.get("completed", false))
	entry.collected = bool(row.get("collected", false))
	var reward: Dictionary = row.get("reward", {}) as Dictionary
	entry.reward_gold = int(reward.get("gold", 0))
	entry.reward_coin = int(str(reward.get("token", "0")))
	return entry


## Every entry on one of the board's columns, in the order the server listed them.
static func list_from(board: Dictionary) -> Array[ContractEntry]:
	var entries: Array[ContractEntry] = []
	for row: Variant in board.get("contracts", []):
		if row is Dictionary:
			entries.append(from_dictionary(row as Dictionary))
	return entries


## Whether collecting it now would be asked of the server.
func is_collectable() -> bool:
	return completed and not collected


## "3/10", or what is left to do with it once it is finished.
func progress_text() -> String:
	if collected:
		return "paid"
	if completed:
		return "collect"
	return "%d/%d" % [progress, target]


## What it pays, in the currency it pays in.
func reward_text() -> String:
	return "%d coin" % reward_coin if reward_coin > 0 else "%d gold" % reward_gold


## How long until a board turns over, from the server's ISO time: "7h", "2d 4h", "12m".
static func time_until(iso: String, now_unix: float) -> String:
	if iso.length() < 19:
		return ""
	var seconds: int = int(Time.get_unix_time_from_datetime_string(iso.substr(0, 19)) - now_unix)
	if seconds <= 0:
		return "now"
	var hours: int = seconds / 3600
	if hours >= 24:
		return "%dd %dh" % [hours / 24, hours % 24]
	if hours >= 1:
		return "%dh" % hours
	return "%dm" % maxi(1, seconds / 60)
