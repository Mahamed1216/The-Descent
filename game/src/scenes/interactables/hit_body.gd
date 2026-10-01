class_name HitBody
extends StaticBody2D
## Something solid that can be struck, passing each blow to whatever it belongs to.
##
## A swing finds what it hits by the bodies under its sensor and asks each one to
## [method receive_attack]. Creatures answer through their [Combatant]; a crate or a
## barrel is furniture with no health or guard to speak of, so its body forwards the
## blow to the container, which decides what a blow does to it.

## Collision layer for things that break when struck. The player's swing looks on
## it as well as at creatures.
const BREAKABLE_LAYER: int = 32

## What the blows go to. Answers [code]take_blow(packet)[/code].
var receiver: Object = null


## Passes [param packet] on, and answers as a plain hit when nothing takes it.
func receive_attack(packet: DamagePacket) -> DefenceOutcome:
	if receiver != null and receiver.has_method("take_blow"):
		return receiver.call("take_blow", packet)
	return DefenceOutcome.new()
