class_name BiomeLadder
extends Resource
## Which biome each floor is: the bands of floors the design bible gives the descent, the
## Forgotten Catacombs first, then the Plague Warrens and on down.
##
## Each biome is a [FloorConfig], found from its first floor down to the first floor of the
## next. Below the deepest biome on the ladder that biome goes on, harder every floor, until
## a deeper one is added: adding a biome is adding a rung, not code.

const DEFAULT_PATH: String = "res://src/resources/dungeon/biome_ladder.tres"

## The biomes, shallowest first.
@export var biomes: Array[FloorConfig] = []


## The ladder the game descends.
static func load_default() -> BiomeLadder:
	return load(DEFAULT_PATH) as BiomeLadder


## The biome floor [param depth] is: the deepest whose first floor is not below it, or the
## shallowest for a floor above them all.
func config_for(depth: int) -> FloorConfig:
	var found: FloorConfig = null
	for biome in biomes:
		if biome == null:
			continue
		if found == null or biome.first_floor <= depth:
			found = biome
	return found


## Problems that would leave a floor without a biome or with two.
func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if biomes.is_empty():
		problems.append("no biomes")
		return problems
	var previous: int = 0
	for biome in biomes:
		if biome == null:
			problems.append("null biome")
			continue
		if biome.first_floor <= previous:
			problems.append(
				(
					"%s starts on floor %d, not below the biome before it"
					% [biome.biome_name, biome.first_floor]
				)
			)
		previous = biome.first_floor
		if biome.creatures.is_empty():
			problems.append("%s has nobody living in it" % biome.biome_name)
		problems.append_array(biome.describe_problems())
	if biomes[0] != null and biomes[0].first_floor != 1:
		problems.append("the first biome does not start on floor 1")
	return problems
