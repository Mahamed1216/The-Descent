class_name ItemLooks
extends RefCounted
## Which picture and model an item is drawn with when it has none of its own: the item named in
## its [member ItemDefinition.look], in its [member ItemDefinition.look_tint]. Lets the forge
## add a blade that looks like a blade, in its own colour, before anyone paints it.

const CATALOGUE_PATH: String = "res://src/resources/items/catalogue.tres"

static var _looks: Dictionary = {}
static var _tints: Dictionary = {}
static var _read: bool = false


## The id [param id] is drawn as: its own, or its look's when it has one.
static func resolve(id: StringName) -> StringName:
	_read_catalogue()
	return _looks.get(id, id)


## The colour [param id] is drawn in over its look; white for an item drawn as itself.
static func tint_of(id: StringName) -> Color:
	_read_catalogue()
	return _tints.get(id, Color.WHITE)


static func _read_catalogue() -> void:
	if _read:
		return
	_read = true
	var catalogue: ItemCatalogue = load(CATALOGUE_PATH) as ItemCatalogue
	if catalogue == null:
		return
	for definition in catalogue.all_definitions():
		if definition == null or definition.look == &"":
			continue
		_looks[definition.id] = definition.look
		_tints[definition.id] = definition.look_tint
