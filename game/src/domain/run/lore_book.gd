class_name LoreBook
extends Resource
## The Ancient City's hidden history, in pieces: every inscription there is to find. Which one
## an inscription on a floor bears is drawn from the floor's seed, so the same floor tells the
## same story, and a delver who has read them all has the whole of it.

const DEFAULT_PATH: String = "res://src/resources/lore/ancient_city.tres"

@export var entries: Array[LoreEntry] = []


## The book every floor reads from.
static func load_default() -> LoreBook:
	return load(DEFAULT_PATH) as LoreBook


## The entry called [param id], or null.
func entry(id: StringName) -> LoreEntry:
	for found in entries:
		if found != null and found.id == id:
			return found
	return null


## Problems that would leave an inscription with nothing to say.
func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	var seen: Dictionary = {}
	for found in entries:
		if found == null:
			problems.append("null lore entry")
			continue
		if found.id == &"" or found.title.is_empty() or found.text.is_empty():
			problems.append("lore entry %s is incomplete" % found.id)
		if seen.has(found.id):
			problems.append("two lore entries called %s" % found.id)
		seen[found.id] = true
	return problems
