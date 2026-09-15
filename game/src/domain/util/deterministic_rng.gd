class_name DeterministicRng
extends RefCounted
## Seeded random source used by every system that must reproduce from a seed.
##
## The engineering rules require deterministic procedural generation, so no
## gameplay system may call the global [code]randi()[/code] functions. Each
## system takes a [DeterministicRng] derived from the run seed instead.
##
## Derived streams let independent systems draw numbers without disturbing one
## another. Rolling loot must never change the dungeon layout, so layout and
## loot each take their own named stream:
## [codeblock]
## var run_rng := DeterministicRng.new(run_seed)
## var layout_rng := run_rng.derive("layout")
## var loot_rng := run_rng.derive("loot")
## [/codeblock]
##
## Stream names are hashed with FNV-1a 64, which is fully specified here rather
## than relying on the engine's [method @GlobalScope.hash]. Recorded run seeds
## must keep reproducing the same dungeon across engine upgrades.

## FNV-1a 64-bit offset basis (14695981039346656037) as a signed 64-bit integer.
const FNV_OFFSET_BASIS: int = -3750763034362895579
## FNV-1a 64-bit prime.
const FNV_PRIME: int = 1099511628211

var _seed: int
var _rng: RandomNumberGenerator


func _init(rng_seed: int) -> void:
	_seed = rng_seed
	_rng = RandomNumberGenerator.new()
	_rng.seed = rng_seed


## The seed this generator was created with. Record it with every run.
func get_seed() -> int:
	return _seed


## Opaque generator state, used to resume a sequence after save and load.
func get_state() -> int:
	return _rng.state


## Restores a sequence previously captured with [method get_state].
func set_state(state: int) -> void:
	_rng.state = state


## Returns an independent generator for a named subsystem.
## The same parent seed and stream name always produce the same child stream.
func derive(stream_name: String) -> DeterministicRng:
	return DeterministicRng.new(_seed ^ fnv1a_64(stream_name))


## Returns an integer in [param from]..[param to], inclusive of both ends.
func next_int(from: int, to: int) -> int:
	assert(from <= to, "next_int requires from <= to")
	return _rng.randi_range(from, to)


## Returns a float in [param from]..[param to].
func next_float(from: float, to: float) -> float:
	assert(from <= to, "next_float requires from <= to")
	return _rng.randf_range(from, to)


## Returns [code]true[/code] with the given probability, where 0.0 never passes
## and 1.0 always passes.
func chance(probability: float) -> bool:
	if probability <= 0.0:
		return false
	if probability >= 1.0:
		return true
	return _rng.randf() < probability


## Returns a uniformly chosen element. The array must not be empty.
func pick(items: Array) -> Variant:
	assert(not items.is_empty(), "pick requires a non-empty array")
	return items[next_int(0, items.size() - 1)]


## Returns an index chosen in proportion to [param weights].
## Weights must be non-negative and must not sum to zero.
func pick_weighted_index(weights: PackedFloat32Array) -> int:
	assert(not weights.is_empty(), "pick_weighted_index requires weights")
	var total: float = 0.0
	for weight in weights:
		assert(weight >= 0.0, "weights must be non-negative")
		total += weight
	assert(total > 0.0, "weights must not sum to zero")

	var roll: float = _rng.randf() * total
	var cursor: float = 0.0
	for index in weights.size():
		cursor += weights[index]
		if roll < cursor:
			return index
	return weights.size() - 1


## Shuffles [param items] in place using Fisher-Yates driven by this generator.
## [method Array.shuffle] is not used because it draws from the global engine
## generator and would break reproducibility.
func shuffle(items: Array) -> void:
	for index in range(items.size() - 1, 0, -1):
		var swap_index: int = next_int(0, index)
		var carry: Variant = items[index]
		items[index] = items[swap_index]
		items[swap_index] = carry


## FNV-1a 64-bit hash of a UTF-8 string. Deterministic across engine versions.
static func fnv1a_64(text: String) -> int:
	var hash_value: int = FNV_OFFSET_BASIS
	for byte in text.to_utf8_buffer():
		hash_value ^= byte
		hash_value *= FNV_PRIME
	return hash_value


## Converts a human readable seed phrase into a numeric seed.
## An empty phrase produces a time based seed for casual play.
static func seed_from_text(text: String) -> int:
	var trimmed: String = text.strip_edges()
	if trimmed.is_empty():
		return Time.get_unix_time_from_system() as int
	if trimmed.is_valid_int():
		return trimmed.to_int()
	return fnv1a_64(trimmed)
