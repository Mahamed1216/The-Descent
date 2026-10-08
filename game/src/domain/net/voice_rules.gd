class_name VoiceRules
extends RefCounted
## How far a voice carries, and what a voice packet may be (decision 0058).
##
## A voice carries as a line of chat does ([ChatRules]): twelve tiles through open air. Through a
## wall or a shut door it carries only four, and is heard muffled. A packet is one Opus frame of
## twenty milliseconds, mono, no larger than [constant MOST_BYTES]: anything else a machine sends
## is never passed on, so nobody's decoder is handed what the game's own encoder would not make.

## How a voice reaches a listener: not at all, clearly, or muffled by a wall or a shut door.
const NONE: int = -1
const CLEAR: int = 1
const MUFFLED: int = 2
## How a listener is told they hear a voice: from a speaker they see, whose voice comes from
## where they stand; or, from one they do not, clear or muffled, from nowhere in particular.
const SEEN: int = 0

## The largest a packet may be, in bytes: far past what speech at the game's rate makes.
const MOST_BYTES: int = 400
## How many packets one player may send in a second: fifty a second of speech, and some to spare.
const PACKETS_A_SECOND: int = 60
## How long a pause ends what is being said, in seconds.
const PAUSE_SECONDS: float = 0.5
## Frame numbers wrap here.
const FRAME_WRAP: int = 65536

## The Opus configurations that are one frame of twenty milliseconds (RFC 6716, 3.1): of SILK,
## hybrid and CELT, at every bandwidth.
const TWENTY_MS_CONFIGS: Array[int] = [1, 5, 9, 13, 15, 19, 23, 27, 31]


## How a voice at [param from] reaches [param to], with [param segments] the walls and shut doors
## between: [constant CLEAR], [constant MUFFLED] or [constant NONE].
static func reach(from: Vector2, to: Vector2, segments: PackedVector2Array) -> int:
	var apart: float = from.distance_to(to)
	if apart > ChatRules.RANGE:
		return NONE
	if Occlusion.has_line_of_sight(from, to, segments):
		return CLEAR
	return MUFFLED if apart <= ChatRules.RANGE - ChatRules.WALL_PENALTY else NONE


## Whether [param packet] is what the game's own encoder makes: one Opus frame of twenty
## milliseconds, mono, no larger than [constant MOST_BYTES].
static func is_voice(packet: PackedByteArray) -> bool:
	if packet.is_empty() or packet.size() > MOST_BYTES:
		return false
	var toc: int = packet[0]
	var stereo: bool = (toc & 0x04) != 0
	var frames_code: int = toc & 0x03
	return not stereo and frames_code == 0 and TWENTY_MS_CONFIGS.has(toc >> 3)
