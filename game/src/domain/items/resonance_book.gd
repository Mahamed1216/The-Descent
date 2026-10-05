class_name ResonanceBook
extends Resource
## Every resonance there is: what each tag does once enough worn pieces share it. See
## [Resonance].

const DEFAULT_PATH: String = "res://src/resources/items/resonances/resonances.tres"

static var _default: ResonanceBook = null

@export var resonances: Array[Resonance] = []


## The book every loadout counts against.
static func load_default() -> ResonanceBook:
	if _default == null:
		_default = load(DEFAULT_PATH) as ResonanceBook
	return _default


## The resonances woken by [param counts], a dictionary of tag to worn pieces carrying it.
func woken(counts: Dictionary) -> Array[Resonance]:
	var awake: Array[Resonance] = []
	for each in resonances:
		if each != null and int(counts.get(each.tag, 0)) >= each.pieces_required:
			awake.append(each)
	return awake


## The resonances counted on [param tag], fewest pieces first.
func for_tag(tag: StringName) -> Array[Resonance]:
	var found: Array[Resonance] = []
	for each in resonances:
		if each != null and each.tag == tag:
			found.append(each)
	found.sort_custom(
		func(a: Resonance, b: Resonance) -> bool: return a.pieces_required < b.pieces_required
	)
	return found


## Every tag a resonance counts.
func tags() -> Array[StringName]:
	var found: Array[StringName] = []
	for each in resonances:
		if each != null and not found.has(each.tag):
			found.append(each.tag)
	return found


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	for each in resonances:
		if each == null:
			problems.append("a resonance is missing")
			continue
		problems.append_array(each.describe_problems())
	return problems
