class_name SpellDefinition
extends Resource
## One spell a focus carries: what it costs, how long it takes to cast, and what it does.
## Decision 0071.
##
## A resource, as a swing is, so spells differ by data. Four kinds of thing a spell can do:
##
## - **A bolt** looses its [member blow] as a [Bolt], as a bow looses an arrow: Spark and Ember
##   Bolt. A bolt that carries light lights what it passes, as a torch would.
## - **A light** throws a wisp ahead, as far as [member throw_reach] and no further than stone,
##   that burns for [member light_seconds]: Wisp Light. It is a light by the darkness rule and
##   nothing more, showing what is in it and nothing beyond.
## - **A ward** turns the next blow within [member ward_seconds], up to [member ward_amount]:
##   Ward.
## - **A nova** strikes everything within its [member blow]'s reach and in sight of the caster
##   with that blow, which slows them: Frost Nova.
##
## A spell's tier says how dear it is; the plan's table sets each one's mana and cast time.

enum Kind { BOLT, LIGHT, WARD, NOVA }

@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""

## How dear: one, two or three.
@export_range(1, 3, 1) var tier: int = 1

## What it costs, paid as the cast begins.
@export_range(0.0, 200.0, 0.5) var mana: float = 8.0

## How long it takes to cast, in seconds: the caster is slowed, and a stagger breaks it.
@export_range(0.0, 3.0, 0.01) var cast_time: float = 0.3

## How long before it can be cast again, in seconds; nought for at once.
@export_range(0.0, 60.0, 0.5) var cooldown: float = 0.0

@export var kind: Kind = Kind.BOLT

## What a bolt looses, or what a nova strikes everything near with; its reach is the nova's.
@export var blow: AttackDefinition = null

## How far a wisp is thrown, how far its light reaches, how long it burns and in what colour.
@export_range(0.0, 900.0, 1.0) var throw_reach: float = 240.0
@export_range(0.0, 900.0, 1.0) var light_radius: float = 200.0
@export_range(0.0, 120.0, 0.5) var light_seconds: float = 30.0
@export var light_colour: Color = Color(0.7, 0.85, 1.0)

## How much of the next blow a ward turns, and for how long it waits for one.
@export_range(0.0, 500.0, 1.0) var ward_amount: float = 30.0
@export_range(0.0, 60.0, 0.5) var ward_seconds: float = 10.0


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if id == &"":
		problems.append("a spell has no id")
	if (kind == Kind.BOLT or kind == Kind.NOVA) and blow == null:
		problems.append("%s: a bolt or a nova needs a blow" % id)
	if kind == Kind.BOLT and blow != null and not blow.is_loosed():
		problems.append("%s: a bolt's blow must be loosed" % id)
	if kind == Kind.LIGHT and (light_radius <= 0.0 or light_seconds <= 0.0):
		problems.append("%s: a light that lights nothing" % id)
	if kind == Kind.WARD and ward_amount <= 0.0:
		problems.append("%s: a ward that turns nothing" % id)
	return problems
