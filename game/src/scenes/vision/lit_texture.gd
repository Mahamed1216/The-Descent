class_name LitTexture
extends RefCounted
## Painted art together with its normal map, as the one texture a light reads both from.
##
## A [CanvasTexture] carries a picture and the normal map that says which way each of
## its pixels faces, and every way this game draws art hands it to the renderer whole: a
## sprite, a frame of animation cut from a sheet, a tile layer, and a fixture drawn by
## hand. A mirrored sprite has its normals mirrored with it. All four, and the mirroring,
## were measured before anything here relied on them.
##
## Art whose normal map has not been made yet comes back on its own and still draws, so
## the game keeps running while the maps are made one at a time. It is lit a little
## brighter towards the edge of a light than art with a map, which is the sign that
## its map is missing; `relief_maps_test.gd` fails for any shipped art without one.

static var _flat: Texture2D = null


## Where the normal map for the art at [param path] is kept: beside it, with `_normal`
## added to its name.
static func normal_path_of(path: String) -> String:
	return "%s_normal.%s" % [path.get_basename(), path.get_extension()]


## The art at [param path], with its normal map when there is one.
static func load_from(path: String) -> Texture2D:
	var albedo: Texture2D = load(path) as Texture2D
	if albedo == null:
		return null
	var normal_path: String = normal_path_of(path)
	if not ResourceLoader.exists(normal_path):
		return albedo
	return pair(albedo, load(normal_path) as Texture2D)


## [param albedo] lit through [param normal].
static func pair(albedo: Texture2D, normal: Texture2D) -> Texture2D:
	if normal == null:
		return albedo
	var lit: CanvasTexture = CanvasTexture.new()
	lit.diffuse_texture = albedo
	lit.normal_texture = normal
	return lit


## The painted picture inside [param texture], whether or not it carries a normal map.
static func diffuse_of(texture: Texture2D) -> Texture2D:
	var lit: CanvasTexture = texture as CanvasTexture
	if lit != null:
		return lit.diffuse_texture
	return texture


## Whether [param texture] is drawn with a normal map.
static func has_normals(texture: Texture2D) -> bool:
	var lit: CanvasTexture = texture as CanvasTexture
	return lit != null and lit.normal_texture != null


## A white pixel lit through a flat normal map, for shapes drawn in code rather than
## painted: a health bar, a placeholder body, the floor of a test room.
##
## The light a torch draws with is made for art with a normal map (see
## [LightFalloff]), and a shape drawn with [method CanvasItem.draw_rect] has none, so
## it would come out brighter towards the edge of a light than the painted floor
## beside it. Drawn through this it faces straight out of the screen like level
## ground, and is lit exactly as it was before any art had a normal map.
static func flat() -> Texture2D:
	if _flat == null:
		var white: Image = Image.create(1, 1, false, Image.FORMAT_RGBA8)
		white.fill(Color.WHITE)
		var level: Image = Image.create(1, 1, false, Image.FORMAT_RGBA8)
		level.fill(Relief.FLAT)
		_flat = pair(ImageTexture.create_from_image(white), ImageTexture.create_from_image(level))
	return _flat


## [param rect] filled with [param colour] on [param canvas], lit as level ground is.
## Use it in place of [method CanvasItem.draw_rect] for anything drawn in the world.
static func draw_flat_rect(canvas: CanvasItem, rect: Rect2, colour: Color) -> void:
	canvas.draw_texture_rect(flat(), rect, false, colour)
