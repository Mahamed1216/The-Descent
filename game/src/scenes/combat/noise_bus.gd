class_name NoiseBus
extends Node
## Where noises are announced, so anything that listens can hear them.
##
## A level node rather than an autoload, because sound belongs to a dungeon
## instance. Emitters do not know who is listening and listeners do not know who
## emitted, which is what lets a door, a trap, a footstep and a sword all be
## heard by the same rule.
##
## The bus carries only the noise. It never carries a reference the listener
## could use to follow whatever made the sound, because a noise is a snapshot of
## a place and a moment.

## Emitted for every noise made anywhere on the floor.
signal noise_emitted(event: NoiseEvent)

## Group used by emitters and listeners to find the bus without a hard path.
const GROUP: String = "noise_bus"

## The meta a node names the bus of everything beneath it by, where a scene holds more than one
## floor: each floor of an instance hears only itself (decision 0055).
const SCOPE: StringName = &"noise_bus"


## Returns the bus for [param node], or [code]null[/code]: the one something above it names
## ([constant SCOPE]), as the floor it is on does in an instance, or else the scene's.
static func find(node: Node) -> NoiseBus:
	var scope: Node = node
	while scope != null:
		if scope.has_meta(SCOPE):
			var named: Variant = scope.get_meta(SCOPE)
			if is_instance_valid(named):
				return named as NoiseBus
		scope = scope.get_parent()
	return node.get_tree().get_first_node_in_group(GROUP) as NoiseBus


## Announces a noise at [param position]. Convenience for the common case.
static func announce(
	node: Node, position: Vector2, loudness: float, kind: StringName = &"generic"
) -> void:
	var bus: NoiseBus = find(node)
	if bus == null:
		return
	var event: NoiseEvent = NoiseEvent.new(position, loudness, kind)
	event.source = node
	bus.emit_noise(event)


func _ready() -> void:
	add_to_group(GROUP)


## Announces [param event] to every listener.
func emit_noise(event: NoiseEvent) -> void:
	if event.loudness <= 0.0:
		return
	noise_emitted.emit(event)
