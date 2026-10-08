class_name InstanceChat
extends Node
## What is said in an instance (decision 0057), carried by its instance server.
##
## - **Near:** a line reaches every player near enough to hear it, through a wall or a shut door
##   only from close by ([ChatRules]).
## - **Party:** a line for the party reaches its members wherever they are in the instance.
## - **Seen or heard:** whoever sees the speaker is told who spoke, and is shown the line over their
##   head; whoever only hears them in the dark is told what was said, never by whom or from where,
##   since the dark hides that. Party members always know each other.
## - **Filtered:** slurs are hidden before a line goes anywhere, from the service's list, and each
##   player's machine is given the milder words to hide as well if its player chooses.
##
## Mutes last the instance. Blocks and reports are the service's to keep ([InstanceService]), and
## a block works at once here. Until the words to hide are known, nothing said is carried.

## The two ways a line goes.
const NEAR: String = "near"
const PARTY: String = "party"
## How long to wait before asking the service for the words again, in seconds.
const ASK_AGAIN_SECONDS: float = 3.0

## Mutes, blocks, the pace of speaking, and what each player was said.
var room: ChatRoom = ChatRoom.new()
## The slurs every line is cleaned of.
var filter: ChatFilter = ChatFilter.new()
## The milder words, given to each player's machine: {"anywhere", "whole"}.
var strong: Dictionary = {"anywhere": [], "whole": []}
## Whether the words to hide are known: until they are, nothing said is carried.
var words_known: bool = false

var _server: InstanceServer = null


## Carries what is said in [param server]'s instance, once it knows the words to hide.
func setup(server: InstanceServer) -> void:
	_server = server
	server.talk.said.connect(_on_said)
	server.talk.acted.connect(_on_acted)
	if server.service.is_enabled():
		_ask_for_words()
		return
	var beside: Dictionary = _words_beside_the_game()
	if beside.is_empty():
		Log.warn("Instance", "chat hides no words: no service, and no word lists beside the game")
	_take_words(beside)


## Gives [param player]'s machine the milder words to hide, if its player chooses, once they are
## known.
func welcome(player: InstancePlayer) -> void:
	if words_known and player.is_connected_now():
		_server.talk.give_words.rpc_id(player.peer, strong["anywhere"], strong["whole"])


## Takes the blocks [param player] made before they came in, as the service keeps them.
func know_blocks(player: InstancePlayer, blocked: Array) -> void:
	room.set_blocks(player.account, blocked)


## Whether either of two players has blocked the other: nor do they party together.
func blocked_between(one: InstancePlayer, other: InstancePlayer) -> bool:
	return room.is_blocked_between(one.account, other.account)


## Lets go of [param player], gone from the instance: what they were said, and whom they muted.
func forget(player: InstancePlayer) -> void:
	room.forget(player.account)


func _ask_for_words() -> void:
	while is_inside_tree():
		var answer: InstanceService.Answer = await _server.service.chat_filter()
		if answer.ok:
			_take_words(answer.body)
			return
		await get_tree().create_timer(ASK_AGAIN_SECONDS).timeout


func _take_words(lists: Dictionary) -> void:
	filter = ChatFilter.new(_words(lists, "offensive"), _words(lists, "offensive_whole"))
	strong = {"anywhere": _words(lists, "strong"), "whole": _words(lists, "strong_whole")}
	words_known = true
	for player: InstancePlayer in _server.players.values():
		welcome(player)


static func _words(lists: Dictionary, key: String) -> Array:
	var words: Variant = lists.get(key, [])
	if not words is Array:
		return []
	return (words as Array).filter(func(word: Variant) -> bool: return word is String)


## The word lists from the service's own folder beside the game, as in a checkout of the whole
## project, for an instance with no service behind it; or nothing.
static func _words_beside_the_game() -> Dictionary:
	var content: String = (
		ProjectSettings
		. globalize_path("res://")
		. path_join("../services/game-api/content")
		. simplify_path()
	)
	var names: Variant = _read_json(content.path_join("names.json"))
	var chat: Variant = _read_json(content.path_join("chat_words.json"))
	if not names is Dictionary or not chat is Dictionary:
		return {}
	return {
		"offensive": names.get("offensive", []),
		"offensive_whole": names.get("offensive_whole", []),
		"strong": chat.get("strong", []),
		"strong_whole": chat.get("strong_whole", []),
	}


static func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


## A player says [param text]: it goes to whoever hears it, or to their party.
func _on_said(peer: int, text: String, party: bool) -> void:
	var speaker: InstancePlayer = _server.player_of(peer)
	if speaker == null or not _server.admit(peer, &"say") or not speaker.can_speak():
		return
	if not words_known:
		_server.tell(speaker, "Your voice does not carry yet.")
		return
	var line: String = ChatRules.tidy(text)
	if line.is_empty():
		return
	var listeners: Array[InstancePlayer] = _party_of(speaker) if party else _near(speaker)
	if party and _server.parties.members(_server.parties.party_of(speaker.account)).size() < 2:
		_server.tell(speaker, "You have no party to speak to.")
		return
	if not room.speak(speaker.account, _server.clock()).is_empty():
		_server.tell(speaker, "You speak too fast. Wait a moment.")
		return
	var shown: String = filter.clean(line)
	var id: int = room.next_line()
	var channel: String = PARTY if party else NEAR
	for listener in listeners:
		if room.may_hear(listener.account, speaker.account):
			_deliver(listener, speaker, id, line, shown, channel)
	(
		_server
		. talk
		. hear
		. rpc_id(
			speaker.peer,
			{
				"id": id,
				"text": shown,
				"ch": channel,
				"own": true,
				"name": speaker.username,
				"rs": speaker.skulls.x,
				"ps": speaker.skulls.y,
			}
		)
	)


## Everybody who hears [param speaker] from where they stand: on the same floor, near enough, and
## through no more wall than a line carries through.
func _near(speaker: InstancePlayer) -> Array[InstancePlayer]:
	var near: Array[InstancePlayer] = []
	var from: Vector2 = speaker.delver.global_position
	var walls: PackedVector2Array = speaker.floor.visibility.get_segments()
	for other: InstancePlayer in _server.players.values():
		if other == speaker or other.floor != speaker.floor or not other.can_hear():
			continue
		if ChatRules.carries(from, other.delver.global_position, walls):
			near.append(other)
	return near


## Every other member of [param speaker]'s party who is in the instance to hear it.
func _party_of(speaker: InstancePlayer) -> Array[InstancePlayer]:
	var members: Array[InstancePlayer] = []
	for account in _server.parties.members(_server.parties.party_of(speaker.account)):
		var other: InstancePlayer = _server.players.get(account, null)
		if other != null and other != speaker and other.can_hear():
			members.append(other)
	return members


## Tells [param listener] the line [param speaker] said: named only if the listener sees the
## speaker or shares their party, and placed over their head only if seen.
func _deliver(
	listener: InstancePlayer,
	speaker: InstancePlayer,
	id: int,
	said: String,
	shown: String,
	channel: String
) -> void:
	var seen: bool = listener.floor == speaker.floor and listener.ledger.knows(speaker.body.id)
	var named: bool = seen or channel == PARTY
	var told: Dictionary = {"id": id, "text": shown, "ch": channel}
	if named:
		told["name"] = speaker.username
		told["rs"] = speaker.skulls.x
		told["ps"] = speaker.skulls.y
	if seen:
		told["who"] = speaker.body.id
	(
		room
		. heard(
			listener.account,
			{
				"id": id,
				"from": speaker.account,
				"name": speaker.username,
				"text": said,
				"at": snappedf(_server.clock(), 0.01),
				"channel": channel,
				"named": named,
			}
		)
	)
	_server.talk.hear.rpc_id(listener.peer, told)


## A player mutes, unmutes, blocks or reports another: one they see, or whoever said a line to
## them. Whoever they could not see stays unnamed, and cannot be blocked, only muted and reported.
func _on_acted(peer: int, action: String, thing_id: int, line_id: int) -> void:
	var player: InstancePlayer = _server.player_of(peer)
	if player == null or not _server.admit(peer, &"act") or player.ended:
		return
	var about: Dictionary = _whom(player, thing_id, line_id)
	if about.is_empty():
		return
	var account: String = about["account"]
	var named: bool = about["named"]
	var called: String = str(about["name"]) if named else "whoever said that"
	match action:
		"mute", "unmute":
			room.mute(player.account, account, action == "mute")
			_server.tell(player, "You %s %s." % [action, called])
		"block":
			if not named:
				_server.tell(player, "You cannot block somebody you never saw. Mute them instead.")
				return
			room.block(player.account, account)
			_server.tell(player, "You block %s. Neither of you will hear the other again." % called)
			if _server.service.is_enabled():
				await _server.service.block(player.account, account)
		"report":
			_report(player, account, called)


## Who [param player] means: the player they are shown as [param thing_id], or whoever said line
## [param line_id] to them. {"account", "name", "named"}, or nothing.
func _whom(player: InstancePlayer, thing_id: int, line_id: int) -> Dictionary:
	if thing_id > 0:
		if not player.ledger.knows(thing_id):
			return {}
		for other: InstancePlayer in _server.players.values():
			if other != player and other.body != null and other.body.id == thing_id:
				return {"account": other.account, "name": other.username, "named": true}
		return {}
	var line: Dictionary = room.line_heard(player.account, line_id)
	if line.is_empty():
		return {}
	return {"account": line["from"], "name": line["name"], "named": line["named"]}


## Reports what [param account] said to [param player], once, for somebody to read.
func _report(player: InstancePlayer, account: String, called: String) -> void:
	if not room.report(player.account, account):
		_server.tell(player, "That has been reported already.")
		return
	var lines: Array = room.lines_from(player.account, account)
	_server.tell(player, "You report %s. Someone will read what was said." % called)
	if not _server.service.is_enabled():
		Log.info("Instance", "a report, with %d lines, kept nowhere with no service" % lines.size())
		return
	var answer: InstanceService.Answer = await _server.service.report(
		player.account, account, lines
	)
	if not answer.ok:
		Log.warn("Instance", "a report was not kept (%d)" % answer.status)
