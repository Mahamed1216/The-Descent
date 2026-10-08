class_name VoiceFeed
extends Node
## Voices between players, through an instance server (decision 0058): a player's machine sends
## what its microphone heard, an Opus frame at a time; the server passes each frame on to whoever is
## near enough to hear it, and to nobody else.
##
## The same node stands at the same place on the server and on each player's machine, as RPCs need,
## beside the [SightFeed] and the [TalkFeed]. Frames go unreliably, in order, on a channel of their
## own: a frame late is a frame lost, and lost or late it holds up nothing else.

## On the server: a player's machine sent frame [param frame] of what they are saying.
signal spoken(peer: int, frame: int, packet: PackedByteArray)
## On a player's machine: a voice the server passes on, as [param stream] (the id of the speaker
## they see, or below nought for one they do not), heard [param how] ([constant VoiceRules.SEEN],
## [constant VoiceRules.CLEAR] or [constant VoiceRules.MUFFLED]).
signal relayed(stream: int, how: int, frame: int, packet: PackedByteArray)

## The channel voices go on.
const CHANNEL: int = 2

## A player's machine sends frame [param frame] of what its player is saying.
@rpc("any_peer", "call_remote", "unreliable_ordered", CHANNEL)
func speak(frame: int, packet: PackedByteArray) -> void:
	if multiplayer.is_server() and packet.size() <= VoiceRules.MOST_BYTES:
		spoken.emit(multiplayer.get_remote_sender_id(), frame, packet)


@rpc("authority", "call_remote", "unreliable_ordered", CHANNEL)
func relay(stream: int, how: int, frame: int, packet: PackedByteArray) -> void:
	relayed.emit(stream, how, frame, packet)
