class_name ChatRules
extends RefCounted
## What a line may be, and how far it carries (decision 0057).
##
## A line is said aloud. It carries twelve tiles through open air, as far as a player can be asked
## to join a party. A wall or a shut door between takes most of that, so a line is heard through a
## door only from just beyond it. It is the same rule every other noise keeps ([Hearing]), so a
## player can reason about who heard them.

## The longest a line may be, in letters.
const LINE_LENGTH: int = 120
## How far a line carries through open air, in pixels: twelve tiles.
const RANGE: float = 384.0
## How much of that a wall or a shut door between takes.
const WALL_PENALTY: float = 256.0
## The least time between two lines from one player, in seconds.
const SECONDS_BETWEEN: float = 1.0
## How long a line stays over the speaker's head, in seconds.
const SHOWN_SECONDS: float = 5.0

## The ears a line is heard by: the same for everybody.
static var _ears: PerceptionProfile = null


## [param text] as a line may be said: nothing in it that is not seen as writing, every run of
## spaces one space, trimmed, and no longer than [constant LINE_LENGTH].
static func tidy(text: String) -> String:
	var kept: PackedStringArray = PackedStringArray()
	for index in text.length():
		var code: int = text.unicode_at(index)
		if code == 9 or code == 10 or code == 13 or code == 0xA0 or code == 0x3000:
			kept.append(" ")
		elif not _is_unseen(code):
			kept.append(text[index])
	var words: PackedStringArray = "".join(kept).split(" ", false)
	return " ".join(words).left(LINE_LENGTH).strip_edges()


## Whether [param code] is never seen as writing, or is only there to change how what follows is
## drawn: control characters, joiners and the marks that turn text round, which could make a line
## seem to say what it does not, and the accents stacked on letters.
static func _is_unseen(code: int) -> bool:
	return (
		code < 32
		or (code >= 0x7F and code < 0xA0)
		or (code >= 0x0300 and code <= 0x036F)
		or code == 0x061C
		or code == 0x180E
		or (code >= 0x200B and code <= 0x200F)
		or (code >= 0x202A and code <= 0x202E)
		or (code >= 0x2060 and code <= 0x206F)
		or code == 0xFEFF
		or (code >= 0xFFF9 and code <= 0xFFFB)
	)


## Whether a line said at [param from] is heard at [param to], with [param segments] the walls and
## shut doors between.
static func carries(from: Vector2, to: Vector2, segments: PackedVector2Array) -> bool:
	if _ears == null:
		_ears = PerceptionProfile.new()
		_ears.hearing_sensitivity = 1.0
		_ears.hearing_wall_penalty = WALL_PENALTY
	return Hearing.is_audible(to, NoiseEvent.new(from, RANGE, &"speech"), _ears, segments)
