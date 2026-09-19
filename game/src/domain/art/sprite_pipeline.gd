class_name SpritePipeline
extends RefCounted
## Turns a generated picture of a character into a frame of this game's pixel art.
##
## Generated art arrives large, soft edged, anti aliased and painted from a few
## thousand colours. None of that is shippable here: `ART_DIRECTION.md` asks for
## one pixel scale and one palette, and the darkness system needs hard alpha,
## because a half transparent pixel over a lit floor blends into a colour the
## palette does not have.
##
## So every frame goes through the same five steps, in this order:
##
## 1. **Cut the background.** Anything matching the corners is made clear, so a
##    figure can be lifted off whatever it was generated against.
## 2. **Trim.** Crop to what is actually drawn, so the scale that follows is the
##    scale of the character rather than of the empty space around it.
## 3. **Resample.** Take the middle colour of each block, not its average. A mean
##    over a block nineteen pixels across is a blur, and at a boundary it invents
##    a colour belonging to neither side; the middle one belongs to whichever side
##    covers more of the block, which is the choice a person makes by eye.
## 4. **Quantise and reduce.** Snap every colour onto the locked [Palette], then
##    down to a few shades chosen to span the range rather than to crowd its
##    middle, because a figure's highlights and shadows are the least used parts
##    of it and cutting by use throws away exactly the contrast that reads.
## 5. **Clean up and outline.** Lone pixels go, the silhouette loses its frays, the
##    rim is lit from the upper left like everything else in the world, alpha
##    becomes all or nothing, and every clear pixel touching the body becomes the
##    palette's darkest colour, the same outline pass the tiles and props get.
##
## Pure image work: no files, no nodes, so each step is tested on its own.

## Alpha at or above this survives the hardening. Anything softer is background
## the generator left behind.
const SOLID_ALPHA: float = 0.5

## How many colours a character is drawn in, after the palette snap.
##
## Generated art carries hundreds of shades that all land on a different palette
## entry, and at thirty two pixels that reads as speckle rather than as cloth.
## Pixel art works the other way round: a few colours, used deliberately.
const SHADES: int = 12

## The range the values are stretched into before they are snapped. Not the full
## zero to one, because the darkest colour is the outline's and a body that
## reaches it loses its own edge.
const DARKEST: float = 0.10
const BRIGHTEST: float = 0.95

## How far a colour may sit from the background and still count as background.
const BACKGROUND_TOLERANCE: float = 0.12

## The fraction of a strip's width below which a run of painted columns is speckle
## the generator left behind rather than a figure.
const NARROWEST: float = 0.02

## Stands for a range nobody has given, so the picture in front of the step is
## measured for one.
const MEASURED: Vector2 = Vector2(-1.0, -1.0)

## The share of the darkest and of the brightest painting left outside the measured
## range, so a single pixel at either end cannot speak for the whole character.
const VALUE_TAIL: float = 0.02

## How far, summed across the channels, a rim may reach for a lighter or darker
## shade of the same material before it is better to leave the pixel as it is.
const SHADE_REACH: float = 0.55


## Every step, in order, for one frame on its own. [param height] is the
## character's height in pixels.
static func clean(source: Image, palette: Palette, height: int) -> Image:
	return clean_frames([source], palette, height)[0]


## Every frame of one animation, cleaned together.
##
## Together, because the scale has to be shared. Cleaned one at a time, every frame
## is scaled to the same height, and a walk cycle is a character whose legs lift:
## the frames with a raised knee are shorter, so each one would be scaled up a
## little more than the last and the character would pulse as it walked. The
## tallest frame sets the scale and the rest keep their proportions against it.
static func clean_frames(
	sources: Array[Image], palette: Palette, height: int, values: Vector2 = MEASURED
) -> Array[Image]:
	var resampled: Array[Image] = resample_frames(sources, height)
	return finish_frames(resampled, palette, values)


## The first half of the cleanup: every frame lifted off its background, cropped to
## what is drawn, and averaged down by one scale shared across the set.
static func resample_frames(sources: Array[Image], height: int) -> Array[Image]:
	var trimmed: Array[Image] = []
	var tallest: int = 1
	for source in sources:
		var lifted: Image = trim(cut_background(source))
		trimmed.append(lifted)
		tallest = maxi(tallest, lifted.get_height())

	var scale: float = float(height) / float(tallest)
	var resampled: Array[Image] = []
	for image in trimmed:
		resampled.append(_resample_by(image, scale))
	return resampled


## The second half: lit, put on the palette, cut down to a few shades, hardened and
## outlined.
##
## [param values] is the darkest and brightest the character is painted in. It is
## measured once for everything the character is drawn doing rather than per frame,
## because a frame is stretched by its own extremes: a pose where the cloak happens
## to catch a highlight is lifted less than one where it does not, and the same
## delver then comes out a different colour in every pose. Left at [constant
## MEASURED] the set measures itself, which is right when the set is the whole
## character.
static func finish_frames(
	resampled: Array[Image],
	palette: Palette,
	values: Vector2 = MEASURED,
	keep: PackedColorArray = PackedColorArray()
) -> Array[Image]:
	var span: Vector2 = values if values.x >= 0.0 else value_range(resampled)
	var lit: Array[Image] = []
	for image in resampled:
		lit.append(quantise(stretch(image, span), palette))

	# Which few colours the character is drawn in is decided once, over everything
	# they are drawn doing. Decided a frame at a time, two frames of the same stance
	# pick two different sets of eight and the delver changes colour as they breathe.
	var shades: Palette = _with_kept(_shades_in(lit, SHADES), palette, keep)
	var cleaned: Array[Image] = []
	for image in lit:
		var kept: PackedColorArray = _on_palette(palette, keep)
		var art: Image = firm(harden(despeckle(_snap(image, shades), kept)), shades, kept)
		# Room for the outline to go in. Trimming leaves the figure touching every
		# edge of its own image, and an outline pass only darkens clear pixels, so
		# without this a character is outlined everywhere except its silhouette.
		art = pad(art, 1)
		PixelCanvas.outline(art, palette.darkest())
		cleaned.append(art)
	return cleaned


## The range of light and dark a set of frames is painted in, which is what
## [method stretch] pulls out. Nothing painted gives back [constant MEASURED].
##
## The outermost [param tail] of the painting is left out at each end. Taken as the
## plain darkest and brightest, one pixel in the shadow under a hood and one spark
## off a pauldron are enough to say the character already uses the whole range, and
## the step that decides whether they read at thirty two pixels quietly does
## nothing. What is left out clips, which is what a painter would do with it.
static func value_range(sources: Array[Image], tail: float = VALUE_TAIL) -> Vector2:
	var values: PackedFloat32Array = PackedFloat32Array()
	for source in sources:
		for y in source.get_height():
			for x in source.get_width():
				var pixel: Color = source.get_pixel(x, y)
				if pixel.a > 0.0:
					values.append(Palette.luminance(pixel))

	if values.is_empty():
		return MEASURED
	values.sort()
	var edge: int = int(float(values.size()) * clampf(tail, 0.0, 0.49))
	return Vector2(values[edge], values[values.size() - 1 - edge])


## The height [method clean_frames] measures a set of frames by: the tallest of
## them once its background is cut and it is cropped to what is drawn.
static func group_height(sources: Array[Image]) -> int:
	var tallest: int = 1
	for source in sources:
		tallest = maxi(tallest, trim(cut_background(source)).get_height())
	return tallest


## How large the character is drawn in a set of frames, in the source's own pixels.
##
## Two pictures of the same character are never drawn at the same size, and the
## pose a frame holds is no guide to it: a sword raised over the head makes a frame
## taller without making the delver bigger, and a body on the floor makes one
## shorter without making them smaller. Scaling each picture by its own tallest
## frame would therefore leave a character who shrinks when they swing.
##
## What barely moves between a stand, a crouch and a fall is how much of the
## picture the character covers, so that is what is measured: the square root of
## the median painted area, which is a length again. Two sets measured this way can
## be put on one scale, and the character is the same size in every pose they have.
static func figure_measure(sources: Array[Image]) -> float:
	var areas: Array[float] = []
	for source in sources:
		areas.append(float(_painted_area(cut_background(source))))
	if areas.is_empty():
		return 0.0
	areas.sort()
	return sqrt(areas[areas.size() / 2])


static func _painted_area(image: Image) -> int:
	var painted: int = 0
	for y in image.get_height():
		for x in image.get_width():
			if image.get_pixel(x, y).a > 0.0:
				painted += 1
	return painted


## The image with [param margin] clear pixels added on every side.
static func pad(source: Image, margin: int) -> Image:
	if margin <= 0:
		return _copy(source)
	var size: Vector2i = source.get_size() + Vector2i(margin, margin) * 2
	var padded: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	padded.fill(Color(0, 0, 0, 0))
	padded.blit_rect(
		_copy(source), Rect2i(Vector2i.ZERO, source.get_size()), Vector2i(margin, margin)
	)
	return padded


## Clears every pixel close to the colour the picture's corners share.
##
## Generated art comes on a background rather than on nothing. Corners are used
## rather than one sampled pixel because a figure can touch an edge, and a
## flood fill is deliberately not used: a character holding a dark shield against
## a dark background would lose the shield.
static func cut_background(source: Image) -> Image:
	var image: Image = _copy(source)
	var background: Color = _background_colour(image)
	if background.a <= 0.0:
		return image

	for y in image.get_height():
		for x in image.get_width():
			var pixel: Color = image.get_pixel(x, y)
			if pixel.a > 0.0 and _is_near(pixel, background):
				image.set_pixel(x, y, Color(0, 0, 0, 0))
	return image


## A row of figures cut into one image each, found rather than measured.
##
## A generated strip never spaces its figures evenly: asked for four, it will put
## two close together and leave a gap before the third. Slicing into equal columns
## therefore cuts a cloak in half. This looks for the columns that hold anything
## and splits on the empty ones, which is what a person does by eye.
##
## [param narrowest] is the fraction of the strip's width below which a run of
## columns is speckle rather than a figure.
##
## [param min_fill] is how much of the deepest column a column must hold before it
## counts as part of a figure. At zero, a single pixel joins two figures into one,
## and a sword held out at full extension reaches across the gap and does exactly
## that. Raised, the blade's few pixels read as the empty space they cross and the
## figures come apart, at the cost of the last of the tip.
##
## [param closest] is the fraction of the width below which the space between two
## runs is too narrow to be the space between two figures, so they are one. A dead
## creature is the case that needs it: a skull rolled clear of the heap it came out
## of is a hand's width from the rest of the body, and it is still that body.
static func split_strip(
	source: Image, narrowest: float = NARROWEST, min_fill: float = 0.0, closest: float = 0.0
) -> Array[Image]:
	var cut: Image = cut_background(source)
	var spans: Array[Vector2i] = spans_in(column_fill(cut), narrowest, min_fill, closest)
	return cut_spans(cut, spans)


## How many pixels are painted in each column of the image.
##
## Public because finding the right cut means trying several, and everything that
## differs between the tries is decided from this one reading of the picture. Read
## once and the search over it costs nothing; read per attempt and it is the whole
## cost.
static func column_fill(image: Image) -> PackedInt32Array:
	var filled: PackedInt32Array = PackedInt32Array()
	filled.resize(image.get_width())
	for x in image.get_width():
		var count: int = 0
		for y in image.get_height():
			if image.get_pixel(x, y).a > 0.0:
				count += 1
		filled[x] = count
	return filled


## Where each figure starts and ends, from a reading of the columns.
##
## Every run of columns wide enough not to be speckle is a figure, and any two runs
## with too little between them are one figure. See [method split_strip] for what
## the three thresholds are for.
static func spans_in(
	filled: PackedInt32Array,
	narrowest: float = NARROWEST,
	min_fill: float = 0.0,
	closest: float = 0.0
) -> Array[Vector2i]:
	var width: int = filled.size()
	var minimum: int = maxi(1, int(float(width) * narrowest))
	var touching: int = int(float(width) * maxf(closest, 0.0))

	var deepest: int = 0
	for count in filled:
		deepest = maxi(deepest, count)
	var empty: int = int(float(deepest) * clampf(min_fill, 0.0, 1.0))

	var runs: Array[Vector2i] = []
	var start: int = -1
	for x in width + 1:
		var drawn: bool = x < width and filled[x] > empty
		if drawn and start == -1:
			start = x
		elif not drawn and start != -1:
			if x - start >= minimum:
				runs.append(Vector2i(start, x))
			start = -1

	var joined: Array[Vector2i] = []
	for run in runs:
		if not joined.is_empty() and run.x - joined[joined.size() - 1].y <= touching:
			joined[joined.size() - 1] = Vector2i(joined[joined.size() - 1].x, run.y)
			continue
		joined.append(run)
	return joined


## The picture cut into one image per span, each the full height of the strip.
static func cut_spans(cut: Image, spans: Array[Vector2i]) -> Array[Image]:
	var figures: Array[Image] = []
	for span in spans:
		figures.append(cut.get_region(Rect2i(span.x, 0, span.y - span.x, cut.get_height())))
	return figures


## The image cropped to what is drawn on it, or a single clear pixel if nothing is.
static func trim(source: Image) -> Image:
	var used: Rect2i = source.get_used_rect()
	if not used.has_area():
		return Image.create(1, 1, false, Image.FORMAT_RGBA8)
	return source.get_region(used)


## Averaged down until the character is [param height] pixels tall, keeping its
## proportions.
##
## Clear pixels take no part in the average, so the edge of a figure blends with
## the figure rather than with the emptiness beside it, which is what produces
## the grey halo around badly downscaled sprites.
static func resample(source: Image, height: int) -> Image:
	if height <= 0 or source.get_height() == 0:
		return _copy(source)
	return _resample_by(source, float(height) / float(source.get_height()))


## The image averaged down by [param scale], which is how frames of one animation
## keep their proportions against each other.
static func _resample_by(source: Image, scale: float) -> Image:
	if scale <= 0.0 or source.get_height() == 0:
		return _copy(source)

	var height: int = maxi(1, int(round(float(source.get_height()) * scale)))
	var width: int = maxi(1, int(round(float(source.get_width()) * scale)))
	var target: Image = Image.create(width, height, false, Image.FORMAT_RGBA8)

	for y in height:
		for x in width:
			var block: Rect2i = Rect2i(
				int(float(x) / scale),
				int(float(y) / scale),
				maxi(1, int(round(1.0 / scale))),
				maxi(1, int(round(1.0 / scale)))
			)
			target.set_pixel(x, y, _representative(source, block))
	return target


## The picture's own range of light and dark pulled out to the full range the
## palette can draw.
##
## Generated art is lit for a large picture: a dungeon character comes out of it
## sitting in the bottom third of the range, all of it within a few shades of
## brown. Downscaled and snapped, that is mud. Stretching first is what gives the
## snap something to tell apart, and it is the single step that decides whether a
## character reads at thirty two pixels.
## [param values] is the range to pull out, for a frame that belongs to a set. Left
## at [constant MEASURED] the frame's own range is used.
static func stretch(source: Image, values: Vector2 = MEASURED) -> Image:
	var image: Image = _copy(source)
	var alone: Array[Image] = [image]
	var found: Vector2 = values if values.x >= 0.0 else value_range(alone)
	if found.x < 0.0:
		return image
	var darkest: float = found.x
	var brightest: float = found.y

	var span: float = brightest - darkest
	if span <= 0.001:
		return image

	for y in image.get_height():
		for x in image.get_width():
			var pixel: Color = image.get_pixel(x, y)
			if pixel.a <= 0.0:
				continue
			var value: float = Palette.luminance(pixel)
			var wanted: float = DARKEST + (value - darkest) / span * (BRIGHTEST - DARKEST)
			# Scaled rather than added to, so a brown stays brown while it brightens.
			var gain: float = wanted / maxf(value, 0.001)
			image.set_pixel(
				x,
				y,
				Color(
					clampf(pixel.r * gain, 0.0, 1.0),
					clampf(pixel.g * gain, 0.0, 1.0),
					clampf(pixel.b * gain, 0.0, 1.0),
					pixel.a
				)
			)
	return image


## The frame redrawn in its own [param shades] most used colours.
##
## Everything else moves to the nearest colour that survived, so a cloak that
## snapped onto nine browns comes back as two or three, the way it would have been
## painted by hand.
static func reduce(source: Image, shades: int) -> Image:
	var alone: Array[Image] = [source]
	return _snap(source, _shades_in(alone, shades))


## One shade per band of light, each the most used colour in its band.
##
## The obvious rule â€” keep the [param shades] most used colours â€” is the rule that
## made characters look like mud, and it fails for a reason worth keeping in mind:
## a figure's shading extremes are by definition the least used parts of it. The lit
## top of a shoulder and the shadow under a cloak are a handful of pixels each,
## while the mid tone of the leather is hundreds. Sorting by use and cutting at
## eight therefore keeps eight mid tones and throws away exactly the contrast that
## makes a shape read, and the character comes out a single soft mass of its own
## average colour.
##
## Cutting the range into bands first and asking each band for its own most used
## colour keeps a set that spans dark to light, and still prefers colours the
## painting actually leaned on. Bands nothing falls in give their places back to
## whatever is next most used, so a character drawn in six tones gets six rather
## than six stretched into eight.
static func _spread_across_the_range(counts: Dictionary, order: Array, shades: int) -> Array[Color]:
	var darkest: float = 1.0
	var brightest: float = 0.0
	for colour: int in counts.keys():
		var value: float = Palette.luminance(Color(colour))
		darkest = minf(darkest, value)
		brightest = maxf(brightest, value)

	var span: float = brightest - darkest
	var chosen: Array[Color] = []
	var taken: Dictionary = {}
	if span > 0.001:
		for band in shades:
			var low: float = darkest + span * float(band) / float(shades)
			var high: float = darkest + span * float(band + 1) / float(shades)
			var best: int = -1
			for colour: int in order:
				var value: float = Palette.luminance(Color(colour))
				# The top band takes the brightest colour of all, which no half open
				# band would hold.
				var inside: bool = value >= low and (value < high or band == shades - 1)
				if inside and not taken.has(colour):
					best = colour
					break
			if best >= 0:
				taken[best] = true
				chosen.append(Color(best))

	# Bands nothing fell in give their places back to what is used most.
	for colour: int in order:
		if chosen.size() >= shades:
			break
		if not taken.has(colour):
			taken[colour] = true
			chosen.append(Color(colour))
	return chosen


## Whether [param pixel] is one of the colours that must survive untouched.
static func _is_kept(pixel: Color, keep: PackedColorArray) -> bool:
	for colour in keep:
		if pixel.is_equal_approx(colour):
			return true
	return false


## The kept colours as they appear once everything is on the palette, which is the
## form the later steps see them in.
static func _on_palette(palette: Palette, keep: PackedColorArray) -> PackedColorArray:
	var snapped: PackedColorArray = PackedColorArray()
	for colour in keep:
		snapped.append(palette.nearest(colour))
	return snapped


## The shade set with [param keep] added, each snapped onto the palette first so
## nothing leaves it.
##
## Shades are chosen by how often a colour is used, and some colours matter far more
## than they are used. A creature's eyes are two pixels and would never survive on
## their own, and a creature's eyes are not decoration here: the glint a player
## learns to read in the dark is drawn in exactly that colour, so the lit creature
## and the pair of lights in the dark have to be the same creature.
static func _with_kept(shades: Palette, palette: Palette, keep: PackedColorArray) -> Palette:
	if keep.is_empty() or shades == null:
		return shades

	var colours: Array[Color] = []
	for colour in shades.colors:
		colours.append(colour)
	for colour in keep:
		var snapped: Color = palette.nearest(colour)
		if not colours.has(snapped):
			colours.append(snapped)

	var kept: Palette = Palette.new()
	kept.colors = PackedColorArray(colours)
	return kept


## The [param shades] most used colours across a set of frames, or every colour in
## it when it is already drawn in that few, which leaves it alone.
static func _shades_in(sources: Array[Image], shades: int) -> Palette:
	var counts: Dictionary = {}
	for source in sources:
		for y in source.get_height():
			for x in source.get_width():
				var pixel: Color = source.get_pixel(x, y)
				if pixel.a > 0.0:
					counts[pixel.to_rgba32()] = counts.get(pixel.to_rgba32(), 0) + 1

	if counts.is_empty():
		return null

	var order: Array = counts.keys()
	order.sort_custom(func(a: int, b: int) -> bool: return counts[a] > counts[b])
	var colours: Array[Color] = _spread_across_the_range(counts, order, shades)
	colours.sort_custom(
		func(a: Color, b: Color) -> bool: return Palette.luminance(a) < Palette.luminance(b)
	)
	var kept: Palette = Palette.new()
	kept.colors = PackedColorArray(colours)
	return kept


## The silhouette firmed up, and its rim lit from the upper left.
##
## Two things a pixel artist does last, and neither survives a downscale on its own.
##
## First, a body with one pixel hanging off it has a ragged edge, and the silhouette
## is the first thing read at this size. A pixel holding on by a single neighbour is
## a fray rather than a finger, and it goes.
##
## Second, form. A generated figure reduced to eight shades is honest about its
## colours and says nothing about its shape, because the light that modelled it was
## averaged away with everything else. Lifting the rim where the body faces up and
## left, and dropping it where it faces down and right, puts that back in the one
## place it reads: the edge. It is the same light the tiles, props and fixtures are
## painted under, so a character is lit like the room it stands in.
## [param keep] names colours that are neither lifted, dropped nor trimmed away: a
## creature's eye is the colour the game reads back, and a rim light on it would be
## a different colour than the glint drawn beside it in the dark.
static func firm(
	source: Image, shades: Palette, keep: PackedColorArray = PackedColorArray()
) -> Image:
	var image: Image = _copy(source)
	if shades == null or shades.size() < 3:
		return image

	var width: int = image.get_width()
	var height: int = image.get_height()
	for y in height:
		for x in width:
			var pixel: Color = source.get_pixel(x, y)
			if pixel.a <= 0.0 or _is_kept(pixel, keep):
				continue

			var solid: int = 0
			var lit: bool = false
			var shaded: bool = false
			for step in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0)]:
				var at: Vector2i = Vector2i(x, y) + step
				var clear: bool = (
					at.x < 0
					or at.y < 0
					or at.x >= width
					or at.y >= height
					or source.get_pixel(at.x, at.y).a <= 0.0
				)
				if clear:
					lit = lit or step.y < 0 or step.x < 0
					shaded = shaded or step.y > 0 or step.x > 0
				else:
					solid += 1

			if solid <= 1:
				image.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			if lit == shaded:
				continue

			var step_by: int = 1 if lit else -1
			image.set_pixel(x, y, _shade_beside(shades, pixel, step_by))
	return image


## The nearest shade to [param pixel] that is lighter, or darker, than it is.
##
## Nearest in colour rather than next in luminance, because the shades are ordered
## by how light they are and are not a ramp: they are the character's whole range,
## so the entry above a mid brown can be the cold blue of a rim light on steel, and
## stepping to it turns the edge of a cloak into a row of blue dots. That is what
## the first attempt at this did.
##
## Staying near in colour keeps the step inside the material: brown leather lifts to
## the lighter brown the painting already used for it. Where no such shade is within
## [constant SHADE_REACH], the pixel is left alone, which is the right answer for a
## material that has only the one tone.
static func _shade_beside(shades: Palette, pixel: Color, step: int) -> Color:
	var value: float = Palette.luminance(pixel)
	var best: Color = pixel
	var closest: float = SHADE_REACH
	for index in shades.size():
		var candidate: Color = shades.colors[index]
		var lighter: float = Palette.luminance(candidate) - value
		if signf(lighter) != signf(float(step)) or is_zero_approx(lighter):
			continue
		var distance: float = (
			absf(candidate.r - pixel.r) + absf(candidate.g - pixel.g) + absf(candidate.b - pixel.b)
		)
		if distance < closest:
			closest = distance
			best = candidate
	return Color(best.r, best.g, best.b, pixel.a)


## Every pixel that agrees with none of its neighbours redrawn as the colour most of
## them are.
##
## At thirty two pixels a lone pixel of its own colour is not detail, it is dirt.
## The generated painting is full of them â€” a buckle, a rivet, a highlight on a
## fold â€” and each one survives the reduction as a single speckle that reads as
## noise on cloth rather than as the thing it came from. A pixel artist would not
## place them, and takes them out when a downscale produces them.
##
## Only the truly isolated go. Two pixels of a colour beside each other are a
## deliberate mark at this size, and are left alone.
## [param keep] names colours that are never speckle however alone they are. A
## creature's eyes are two pixels and nothing beside them agrees with them, which is
## exactly the shape this step exists to remove; without this they would be cleaned
## off the face they belong to.
static func despeckle(source: Image, keep: PackedColorArray = PackedColorArray()) -> Image:
	var image: Image = _copy(source)
	var width: int = image.get_width()
	var height: int = image.get_height()

	for y in height:
		for x in width:
			var pixel: Color = source.get_pixel(x, y)
			if pixel.a <= 0.0 or _is_kept(pixel, keep):
				continue

			var counts: Dictionary = {}
			var agrees: bool = false
			for step in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var at: Vector2i = Vector2i(x, y) + step
				if at.x < 0 or at.y < 0 or at.x >= width or at.y >= height:
					continue
				var neighbour: Color = source.get_pixel(at.x, at.y)
				if neighbour.a <= 0.0:
					continue
				if neighbour.is_equal_approx(pixel):
					agrees = true
					break
				counts[neighbour.to_rgba32()] = counts.get(neighbour.to_rgba32(), 0) + 1

			if agrees or counts.is_empty():
				continue

			var best: int = counts.keys()[0]
			for colour: int in counts.keys():
				if counts[colour] > counts[best]:
					best = colour
			image.set_pixel(x, y, Color(best))
	return image


## The frame redrawn in [param kept], which nothing does if there is no such set.
static func _snap(source: Image, kept: Palette) -> Image:
	var image: Image = _copy(source)
	if kept == null or kept.size() == 0:
		return image
	for y in image.get_height():
		for x in image.get_width():
			var pixel: Color = image.get_pixel(x, y)
			if pixel.a <= 0.0:
				continue
			var snapped: Color = kept.nearest(pixel)
			image.set_pixel(x, y, Color(snapped.r, snapped.g, snapped.b, pixel.a))
	return image


## Every colour snapped onto the palette. Clear pixels stay clear.
static func quantise(source: Image, palette: Palette) -> Image:
	var image: Image = _copy(source)
	for y in image.get_height():
		for x in image.get_width():
			var pixel: Color = image.get_pixel(x, y)
			if pixel.a <= 0.0:
				continue
			var snapped: Color = palette.nearest(pixel)
			image.set_pixel(x, y, Color(snapped.r, snapped.g, snapped.b, pixel.a))
	return image


## Alpha becomes all or nothing. Pixel art has no soft edges, and darkness cannot
## be trusted to hide what a half transparent pixel reveals.
static func harden(source: Image, threshold: float = SOLID_ALPHA) -> Image:
	var image: Image = _copy(source)
	for y in image.get_height():
		for x in image.get_width():
			var pixel: Color = image.get_pixel(x, y)
			if pixel.a >= threshold:
				image.set_pixel(x, y, Color(pixel.r, pixel.g, pixel.b, 1.0))
			else:
				image.set_pixel(x, y, Color(0, 0, 0, 0))
	return image


## The colour the four corners agree on, or nothing if they do not.
static func _background_colour(image: Image) -> Color:
	if image.get_width() < 2 or image.get_height() < 2:
		return Color(0, 0, 0, 0)

	var corners: Array[Color] = [
		image.get_pixel(0, 0),
		image.get_pixel(image.get_width() - 1, 0),
		image.get_pixel(0, image.get_height() - 1),
		image.get_pixel(image.get_width() - 1, image.get_height() - 1),
	]
	for corner in corners:
		if corner.a <= 0.0 or not _is_near(corner, corners[0]):
			return Color(0, 0, 0, 0)
	return corners[0]


static func _is_near(a: Color, b: Color) -> bool:
	return (
		absf(a.r - b.r) <= BACKGROUND_TOLERANCE
		and absf(a.g - b.g) <= BACKGROUND_TOLERANCE
		and absf(a.b - b.b) <= BACKGROUND_TOLERANCE
	)


## The colour that stands for a block: the middle one in it, not the average of it.
##
## This is the step that decides whether a character comes out defined or soft, and
## the average was the wrong answer. Reducing a six hundred pixel figure to thirty
## two means each pixel stands for a block nineteen across, and a mean over that
## block is a low pass filter: it is, literally, a blur. Worse, at a boundary it
## invents a colour that belongs to neither side, so the edge between a cloak and
## the arm in front of it comes out as a third shade that reads as fog.
##
## The middle pixel by luminance belongs to whichever side of the boundary covers
## more of the block, which is the choice a person makes by eye, and it keeps a
## colour the painting actually used. It also ignores outliers by construction: a
## spark on a pauldron and a black crease are both at the ends, and neither gets to
## speak for the block.
##
## Alpha stays a mean, because the edge of a figure genuinely is part covered and
## that coverage is what the hardening threshold reads.
static func _representative(source: Image, block: Rect2i) -> Color:
	var clipped: Rect2i = block.intersection(Rect2i(Vector2i.ZERO, source.get_size()))
	if not clipped.has_area():
		return Color(0, 0, 0, 0)

	var values: PackedFloat32Array = PackedFloat32Array()
	var alpha: float = 0.0
	for y in range(clipped.position.y, clipped.end.y):
		for x in range(clipped.position.x, clipped.end.x):
			var pixel: Color = source.get_pixel(x, y)
			alpha += pixel.a
			if pixel.a > 0.0:
				values.append(Palette.luminance(pixel))

	if values.is_empty():
		return Color(0, 0, 0, 0)
	values.sort()
	var middle: float = values[values.size() / 2]

	# The painted pixel nearest that middle, so what comes out is a colour the
	# picture held rather than one derived from it.
	var chosen: Color = Color(0, 0, 0, 0)
	var nearest: float = INF
	for y in range(clipped.position.y, clipped.end.y):
		for x in range(clipped.position.x, clipped.end.x):
			var pixel: Color = source.get_pixel(x, y)
			if pixel.a <= 0.0:
				continue
			var distance: float = absf(Palette.luminance(pixel) - middle)
			if distance < nearest:
				nearest = distance
				chosen = pixel

	return Color(chosen.r, chosen.g, chosen.b, alpha / float(clipped.get_area()))


static func _copy(source: Image) -> Image:
	var image: Image = Image.new()
	image.copy_from(source)
	image.convert(Image.FORMAT_RGBA8)
	return image
