class_name LightFalloff
extends RefCounted
## How brightly a light draws on screen, as the texture its engine light is given.
##
## The shape is [method LightSource.level_at] drawn out: level to the core, then
## straight down to nothing at the radius. That is on purpose, so what a room looks like
## and what the game admits a player can see are the same circle.
##
## Normal maps changed what the texture has to hold. A 2D light that meets a normal map
## lights each pixel by how squarely it faces the light, as well as by the texture, and
## for that a light stands at a height above the floor. Flat floor then faces a light
## less and less squarely the further it is from it, so left alone the lit circle on
## screen would shrink while the rule deciding what is revealed stayed the size it was.
## The texture is therefore divided by how squarely flat floor faces the light at each
## distance. Flat floor lights exactly as the rule says, and only what is not flat, the
## side of a stone or the edge of a body, is lit more or less than it.
##
## Art without a normal map is lit by the texture alone, so it takes that division as
## extra light towards the edge. Everything in the world that is painted has a normal
## map for exactly this reason; see [ReliefMaps].

## Pixels across the texture.
const SIZE: int = 256

## How bright a light draws at full intensity, where it is level.
##
## Carried over from the gradient this replaces, with its reason: at full brightness one
## light put the stone under a brazier above its own albedo, and 2D light adds, so a
## carried torch crossing a brazier measured rgb(255,247,176), a white floor with the red
## channel clipped and no shading left for anything to stand against. Held here the same
## overlap stays short of clipping and the brightest thing in a room is the fire itself.
const EXPOSURE: float = 0.62

## How high a light stands above the floor, as a share of its radius.
##
## Lower lights rake across the stone and show more of its relief; higher ones light it
## more evenly and flatten it. A third of the radius puts a torch about a body's height
## above the floor, and a creature a few strides from it is lit from the side, bright
## where it faces the fire and dark where it turns away: the look of a figure walking
## out of the dark towards a torch.
const HEIGHT_RATIO: float = 0.35

## How much brighter than the texture can hold a light is allowed to draw.
##
## A lower light needs more room: flat floor at the edge of its reach faces it only
## glancingly, so the texture has to hold several times what it draws there. It holds
## everything divided by this, and a light's energy is multiplied back by it, so what
## reaches the screen is unchanged and nothing is clipped at eight bits.
const HEADROOM: float = 2.0

## The core the torchlight has always been drawn with.
const TORCH_CORE: float = 0.42

static var _made: Dictionary = {}


## How high above the floor a light of [param radius] stands.
static func height_for(radius: float) -> float:
	return radius * HEIGHT_RATIO


## The energy to give an engine light that should draw at [param energy], allowing for
## the [constant HEADROOM] its texture was divided by.
static func energy_for(energy: float) -> float:
	return energy * HEADROOM


## How squarely flat floor faces a light [param reach] of its radius away: the cosine the
## renderer lights a flat pixel by.
static func facing(reach: float) -> float:
	return HEIGHT_RATIO / sqrt(reach * reach + HEIGHT_RATIO * HEIGHT_RATIO)


## What the texture holds [param reach] of the way out, zero at the centre and one at the
## radius, for a light whose core is [param core_ratio] of its radius.
##
## Multiplied by [method facing] it is [constant EXPOSURE] times the shape
## [method LightSource.level_at] gives, which is the whole point.
static func level(reach: float, core_ratio: float) -> float:
	if reach >= 1.0:
		return 0.0
	var core: float = clampf(core_ratio, 0.0, 1.0)
	var shape: float = 1.0
	if reach > core and core < 1.0:
		shape = 1.0 - (reach - core) / (1.0 - core)
	return EXPOSURE * shape / facing(reach)


## The texture for a light whose core is [param core_ratio] of its radius, made once and
## shared.
static func texture(core_ratio: float = TORCH_CORE) -> Texture2D:
	var key: int = roundi(core_ratio * 1000.0)
	if _made.has(key):
		return _made[key]

	var image: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var half: float = float(SIZE) * 0.5
	for y in SIZE:
		for x in SIZE:
			var reach: float = Vector2(float(x) + 0.5 - half, float(y) + 0.5 - half).length() / half
			var value: float = clampf(level(reach, core_ratio) / HEADROOM, 0.0, 1.0)
			image.set_pixel(x, y, Color(value, value, value, 1.0))

	var made: ImageTexture = ImageTexture.create_from_image(image)
	_made[key] = made
	return made
