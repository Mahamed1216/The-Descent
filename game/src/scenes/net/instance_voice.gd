class_name InstanceVoice
extends Node
## Voices in an instance (decision 0058), passed on by its instance server and never kept.
##
## Each frame a player's machine sends is checked, then passed to every player near enough to hear
## it. The check: the speaker can speak; the frame is one the game's own encoder would make; and
## they are within their allowance of sixty frames a second. A wall or a shut door between muffles
## a voice, and past four tiles silences it ([VoiceRules]). Mutes and blocks are chat's
## ([InstanceChat]): whoever may not read a player may not hear them either.
##
## Whoever sees the speaker is told whose voice it is, by the id of what they see, so it comes from
## where they stand. Whoever does not is given it under a number of its own, new for each thing
## said, and from nowhere in particular. A voice in the dark gives away that somebody is near, as a
## footstep does, but not who or where. The server never decodes what it passes on, and keeps none
## of it.

## What each player is saying: their allowance, and the numbers of what they say.
var traffic: VoiceTraffic = VoiceTraffic.new()

var _server: InstanceServer = null


## Passes on what is said aloud in [param server]'s instance.
func setup(server: InstanceServer) -> void:
	_server = server
	server.voice.spoken.connect(_on_spoken)


## Lets go of [param player], gone from the instance.
func forget(player: InstancePlayer) -> void:
	traffic.forget(player.account)


func _on_spoken(peer: int, frame: int, packet: PackedByteArray) -> void:
	var speaker: InstancePlayer = _server.player_of(peer)
	if speaker == null or not _server.admit(peer, &"voice") or not speaker.can_speak():
		return
	if frame < 0 or frame >= VoiceRules.FRAME_WRAP or not VoiceRules.is_voice(packet):
		return
	var at: float = _server.clock()
	if not traffic.allow(speaker.account, at):
		return
	var unseen: int = traffic.utterance(speaker.account, frame, at)
	var from: Vector2 = speaker.delver.global_position
	var walls: PackedVector2Array = speaker.floor.visibility.get_segments()
	for listener: InstancePlayer in _server.players.values():
		if listener == speaker or listener.floor != speaker.floor or not listener.can_hear():
			continue
		if not _server.chat.room.may_hear(listener.account, speaker.account):
			continue
		var reach: int = VoiceRules.reach(from, listener.delver.global_position, walls)
		if reach == VoiceRules.NONE:
			continue
		if listener.ledger.knows(speaker.body.id):
			_server.voice.relay.rpc_id(
				listener.peer, speaker.body.id, VoiceRules.SEEN, frame, packet
			)
		else:
			_server.voice.relay.rpc_id(listener.peer, unseen, reach, frame, packet)
