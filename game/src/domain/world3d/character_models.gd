class_name CharacterModels
extends RefCounted
## The cast as rigged, animated models: which characters have one, where its parts are kept,
## how its clips are named and what they note about themselves, and what a creature carries
## that its model does not.
##
## A character's model is generated from its approved concept views, rigged once for each
## clip, and brought into the game by `tools/art/build_character.gd`; see decision 0024. A
## character without one is drawn from its sheet as a card, exactly as before, so the game
## runs whichever of the cast have models.

const DIR: String = "res://assets/characters/models"

## The animation library a model's clips are kept in, on its [AnimationPlayer].
const LIBRARY: StringName = &"moves"

## The poses a model is animated in, named as [CharacterFrames] names them, and three more: the
## guard behind a shield, a creature's close blow swept with its tail, and a sleeper standing
## stone still. A weapon's parry raises the weapon, and a shield held low while the blade comes
## up reads, fairly, as the blade doing the blocking.
const POSES: Array[StringName] = [
	&"idle",
	&"walk",
	&"attack",
	&"block",
	&"guard",
	&"hit",
	&"death",
	&"sweep",
	&"dormant",
	&"draw",
	&"cast"
]

## The body each class is drawn as (decision 0072): a generated body of its own for the Knight,
## the Mystic and the Assassin, and the delver, already a ranger in leather, for the Ranger.
const BODIES: Dictionary = {
	&"knight": &"knight_delver",
	&"ranger": &"player",
	&"mystic": &"mystic_delver",
	&"assassin": &"assassin_delver",
}

## The poses that loop.
const LOOPING: Array[StringName] = [&"idle", &"walk"]

## What a clip notes about itself, as metadata: how fast its feet carry it, in metres a
## second; when its blow lands, and when its guard is fullest, in seconds into it.
const GROUND_SPEED: StringName = &"ground_speed"
const STRIKE_TIME: StringName = &"strike_time"
const HOLD_TIME: StringName = &"hold_time"

## How much bigger than life the cast are drawn. A model is generated at the height its
## character is in the game, and stands among furniture and doors built at the size of the
## real things, so it is drawn at its own size.
const SCALE: float = 1.0

## How tall each model stands, in metres: the height it was rigged at, from its silhouette in
## the game at a metre to the floor tile.
const HEIGHTS: Dictionary = {
	&"player": 1.8,
	&"knight_delver": 1.8,
	&"mystic_delver": 1.78,
	&"assassin_delver": 1.76,
	&"skeleton_rattler": 1.46,
	&"skeleton_warrior": 1.69,
	&"bone_hulk": 2.48,
	# The deeper floors' creatures, generated and rigged to these heights (decision 0068).
	&"plague_rat": 0.5,
	&"warren_thief": 1.36,
	&"plague_carrier": 1.85,
	&"cave_spider": 0.37,
	&"web_weaver": 0.54,
	&"abyss_lurker": 0.9,
	&"royal_footman": 1.8,
	&"fortress_crossbowman": 1.8,
	&"blacksteel_knight": 2.1,
	&"crypt_drakeling": 0.9,
	&"crypt_salamander": 0.17,
	&"crypt_drake": 2.7,
	&"void_assassin": 1.78,
	&"hollow_witch": 1.78,
	&"rift_horror": 1.85,
	&"ancient_sentinel": 2.12,
	&"lamplighter": 1.78,
	&"revenant_guard": 1.85,
}

## The hands a creature carries things in.
const RIGHT: StringName = &"right"
const LEFT: StringName = &"left"

## What a creature carries that its model was generated without, by hand, as [HeldModels]
## kinds. The warrior was drawn with a cleaver and a shield and lost both to the pose it was
## rigged in. The player carries whatever is equipped; see `CharacterView`.
const CARRIED: Dictionary = {
	&"skeleton_warrior": {RIGHT: &"warrior_cleaver", LEFT: &"round_shield"},
}

static var _known: Dictionary = {}


## The body a delver of class [param class_id] is drawn as: its class's own, where it has been
## made, or the delver's.
static func body_of(class_id: StringName) -> StringName:
	var body: StringName = BODIES.get(class_id, &"player")
	return body if has_model(body) else &"player"


## Whether [param id] has a model to be drawn as. Asked of every character every frame, so
## the answer for each is looked up once.
static func has_model(id: StringName) -> bool:
	if id == &"":
		return false
	if not _known.has(id):
		_known[id] = ResourceLoader.exists(scene_path(id))
	return _known[id]


## The folder [param id]'s model is kept in.
static func folder_of(id: StringName) -> String:
	return "%s/%s" % [DIR, id]


## The scene holding [param id]'s skeleton, skinned mesh and clips.
static func scene_path(id: StringName) -> String:
	return "%s/%s.scn" % [folder_of(id), id]


## The texture of [param id]'s model called [param map]: `albedo`, `normal` or `metal_rough`.
static func texture_path(id: StringName, map: String) -> String:
	return "%s/%s_%s.png" % [folder_of(id), id, map]


## How tall [param id]'s model stands as drawn, in metres, or nought for one without a model.
static func height_of(id: StringName) -> float:
	return float(HEIGHTS.get(id, 0.0)) * SCALE if has_model(id) else 0.0


## What [param id] carries in each hand that its model does not, as [HeldModels] kinds by
## hand; nothing for most.
static func carried_by(id: StringName) -> Dictionary:
	return CARRIED.get(id, {})
