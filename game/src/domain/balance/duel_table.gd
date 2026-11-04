class_name DuelTable
extends RefCounted
## Every class against every other, many times over (decision 0073): who wins each pairing, how
## long it takes, and whether any class beats all the rest. Each pairing is fought from both
## ends of the room, at skills drawn alike for both sides, so the only difference between them is
## their class.

## A class winning more than this share against every other class is dominant: the test the
## Phase 13 plan sets is that none is.
const DOMINANT_SHARE: float = 0.55
## A pairing one side wins more than this share of is lopsided: allowed, as one class answering
## another is, but put to the owner.
const LOPSIDED_SHARE: float = 0.7

var classes: Array[ClassDefinition] = []
var duels_per_pairing: int = 0

## By "first|second": duels fought, the first's wins, draws, and seconds in all.
var _played: Dictionary = {}
var _wins: Dictionary = {}
var _draws: Dictionary = {}
var _seconds: Dictionary = {}


## Fights [param duels] duels for every pairing of [param roster]'s playable classes, a class
## against itself among them, drawn from [param rng_seed].
static func play(roster: ClassRoster, duels: int, rng_seed: int) -> DuelTable:
	var table: DuelTable = DuelTable.new()
	table.duels_per_pairing = duels
	for definition in roster.classes:
		if definition != null and definition.playable:
			table.classes.append(definition)
	for first in table.classes.size():
		for second in range(first, table.classes.size()):
			table._fight(table.classes[first], table.classes[second], duels, rng_seed)
	return table


## The share of their duels [param first] won against [param second], a draw counting half.
func share(first: StringName, second: StringName) -> float:
	var played: int = int(_played.get(_key(first, second), 0))
	if played == 0:
		return 0.5
	var won: float = float(_wins.get(_key(first, second), 0))
	return (won + float(_draws.get(_key(first, second), 0)) * 0.5) / float(played)


## How long their duels took, on average, in seconds.
func mean_seconds(first: StringName, second: StringName) -> float:
	var played: int = int(_played.get(_key(first, second), 0))
	return 0.0 if played == 0 else float(_seconds.get(_key(first, second), 0.0)) / float(played)


## The share of their duels nobody won inside the time allowed.
func draw_share(first: StringName, second: StringName) -> float:
	var played: int = int(_played.get(_key(first, second), 0))
	return 0.0 if played == 0 else float(_draws.get(_key(first, second), 0)) / float(played)


## The share of all its duels against other classes [param id] won.
func overall(id: StringName) -> float:
	var total: float = 0.0
	var counted: int = 0
	for other in classes:
		if other.id != id:
			total += share(id, other.id)
			counted += 1
	return 0.5 if counted == 0 else total / float(counted)


## The classes that win more than [constant DOMINANT_SHARE] against every other class.
func dominant() -> Array[StringName]:
	var found: Array[StringName] = []
	for definition in classes:
		var beats_all: bool = true
		for other in classes:
			if other.id != definition.id and share(definition.id, other.id) <= DOMINANT_SHARE:
				beats_all = false
		if beats_all and classes.size() > 1:
			found.append(definition.id)
	return found


## The pairings one side wins more than [constant LOPSIDED_SHARE] of: [winner, loser, share].
func lopsided() -> Array[Array]:
	var found: Array[Array] = []
	for first in classes:
		for second in classes:
			if first.id != second.id and share(first.id, second.id) > LOPSIDED_SHARE:
				found.append([first.id, second.id, share(first.id, second.id)])
	return found


## The table as the report shows it: each row's share of wins against each column.
func to_markdown() -> String:
	var lines: PackedStringArray = PackedStringArray()
	var head: String = "| wins against | "
	var rule: String = "|---|"
	for column in classes:
		head += "%s | " % column.display_name
		rule += "---|"
	lines.append(head + "overall |")
	lines.append(rule + "---|")
	for row in classes:
		var line: String = "| **%s** | " % row.display_name
		for column in classes:
			line += "%d%% | " % roundi(share(row.id, column.id) * 100.0)
		lines.append(line + "%d%% |" % roundi(overall(row.id) * 100.0))
	return "\n".join(lines)


func to_dictionary() -> Dictionary:
	var rows: Dictionary = {}
	for row in classes:
		var columns: Dictionary = {}
		for column in classes:
			columns[String(column.id)] = {
				"share": share(row.id, column.id),
				"seconds": mean_seconds(row.id, column.id),
				"draws": draw_share(row.id, column.id),
			}
		rows[String(row.id)] = columns
	return {"duels_per_pairing": duels_per_pairing, "pairings": rows}


func _fight(first: ClassDefinition, second: ClassDefinition, duels: int, rng_seed: int) -> void:
	var stream: DeterministicRng = DeterministicRng.new(rng_seed).derive(
		"%s|%s" % [first.id, second.id]
	)
	for index in duels:
		# Half from each end of the room.
		var swapped: bool = index % 2 == 1
		var duel: Duel = Duel.between(
			second if swapped else first,
			first if swapped else second,
			stream.next_int(0, 2_000_000_000)
		)
		var outcome: Dictionary = duel.run()
		var winner: int = int(outcome["winner"])
		if swapped and winner >= 0:
			winner = 1 - winner
		_count(first.id, second.id, winner, float(outcome["seconds"]))
		if first.id != second.id:
			_count(second.id, first.id, -1 if winner < 0 else 1 - winner, float(outcome["seconds"]))


func _count(first: StringName, second: StringName, winner: int, seconds: float) -> void:
	var key: String = _key(first, second)
	_played[key] = int(_played.get(key, 0)) + 1
	_seconds[key] = float(_seconds.get(key, 0.0)) + seconds
	if winner == 0:
		_wins[key] = int(_wins.get(key, 0)) + 1
	elif winner < 0:
		_draws[key] = int(_draws.get(key, 0)) + 1


static func _key(first: StringName, second: StringName) -> String:
	return "%s|%s" % [first, second]
