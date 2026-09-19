class_name LightItem
extends ItemDefinition
## Something that burns.
##
## The design bible: "A carried torch occupies a hand unless attached equipment
## permits otherwise." That sentence is the whole feature. A torch sits in
## [constant ItemSlot.Slot.OFFHAND] and costs you the hand it is in; a lantern
## sits in [constant ItemSlot.Slot.LIGHT], straps to the body, and gives the hand
## back.
##
## Light is an item rather than a property of the player because it has to be
## findable, losable, upgradable and worth spending money on. A torch that could
## not be dropped would not be a decision, and the bible is explicit that torches
## "can be placed, extinguished, thrown, or destroyed".
##
## The light itself is still a [Torch] node in the world. This only describes
## which one to carry and how far it reaches.

## How far this reaches, in pixels.
##
## A lantern is usually dimmer than a torch. It buys a free hand rather than more
## light, which keeps the upgrade a tradeoff rather than a straight improvement.
@export_range(8.0, 800.0, 1.0) var light_radius: float = 296.0

## Colour of the light. Magical sources use distinct colours with their own
## gameplay meanings, per the art direction.
@export var light_colour: Color = Color(1.0, 0.72, 0.48)

## Brightness multiplier.
@export_range(0.0, 4.0, 0.05) var light_energy: float = 1.15

## Whether this can be put down and left burning.
##
## True for a torch, which is how a player lights a room they intend to come back
## through. False for a lantern, which is strapped on: the price of never having
## to hold it is never being able to leave it somewhere useful.
@export var can_be_placed: bool = true

## What this becomes when upgraded, by definition id. Empty means it is already
## as good as it gets.
##
## Declared on the item rather than decided in the shop, so a later biome's
## brighter torch upgrades into its own lantern without anyone editing a screen.
@export var upgrades_to: StringName = &""

## What that upgrade costs in local currency.
@export_range(0, 100000, 1) var upgrade_cost: int = 0


## Whether carrying this costs a hand.
func occupies_a_hand() -> bool:
	return slot == ItemSlot.Slot.OFFHAND


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = super.describe_problems()

	if slot != ItemSlot.Slot.OFFHAND and slot != ItemSlot.Slot.LIGHT:
		problems.append("%s: a light belongs in a hand or in the light slot" % id)
	if slot == ItemSlot.Slot.LIGHT and can_be_placed:
		problems.append("%s: a light strapped to the body cannot be put down" % id)

	return problems
