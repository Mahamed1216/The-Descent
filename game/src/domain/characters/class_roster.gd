class_name ClassRoster
extends Resource
## Every class, in the order they are offered when a character is made. Decision 0069.

const PATH: String = "res://src/resources/classes/roster.tres"

@export var classes: Array[ClassDefinition] = []


## The class with [param id], or null.
func find(id: StringName) -> ClassDefinition:
	for definition in classes:
		if definition != null and definition.id == id:
			return definition
	return null


## The roster the game ships with.
static func shipped() -> ClassRoster:
	return load(PATH) as ClassRoster


## What is wrong with the roster as authored: each class's problems, and any id used twice.
func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	var seen: Dictionary = {}
	for definition in classes:
		if definition == null:
			problems.append("the roster has an empty entry")
			continue
		problems.append_array(definition.describe_problems())
		if seen.has(definition.id):
			problems.append("%s: listed twice" % definition.id)
		seen[definition.id] = true
	return problems
