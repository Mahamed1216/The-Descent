class_name TalkFeed
extends Node
## What passes between players through an instance server, besides what they see (decision 0056,
## and 0057 for chat): invitations to a party, the party itself, and what is said.
##
## The same node stands at the same place on the server and on each player's machine, as RPCs
## need, beside the [SightFeed]. A player asks; the server decides, and tells only those it should:
## an invitation goes to the one invited, and the party to its members, never where any of them is;
## a line goes to those who hear it, and names the speaker only to those who see them or share
## their party ([InstanceChat]).

## On the server: a player asks to invite the player they were shown as [param thing_id] to their
## party; answers invitation [param number]; or leaves their party.
signal invite_asked(peer: int, thing_id: int)
signal invite_answered(peer: int, number: int, accepted: bool)
signal party_left(peer: int)
## On the server: a player says [param text], to those near, or to their party anywhere.
signal said(peer: int, text: String, party: bool)
## On the server: a player mutes, unmutes, blocks or reports the player they were shown as
## [param thing_id], or whoever said line [param line_id] to them.
signal acted(peer: int, action: String, thing_id: int, line_id: int)

## On a player's machine: somebody invites them to their party, with their name, their skulls and
## the invitation's number.
signal invited(invitation: Dictionary)
## The player's party: each other member's name, skulls and health, never where they are.
signal party_shown(members: Array)
## Something said that reached the player: {"id", "text", "ch"}, and "name", "rs", "ps" when they
## know who said it, "who" when they see them, "own" for their own.
signal heard(line: Dictionary)
## The milder words the player may choose to hide as well: hidden anywhere in a word, and only
## standing whole.
signal words_given(strong: Array, whole: Array)

## What a player may do about another: mute or unmute them for the instance, block them for good,
## or report what they said.
const ACTIONS: Array[String] = ["mute", "unmute", "block", "report"]

## A player asks to invite the player they were shown as [param thing_id] to their party.
@rpc("any_peer", "call_remote", "reliable")
func invite(thing_id: int) -> void:
	if multiplayer.is_server():
		invite_asked.emit(multiplayer.get_remote_sender_id(), thing_id)


## A player answers invitation [param number].
@rpc("any_peer", "call_remote", "reliable")
func answer_invite(number: int, accepted: bool) -> void:
	if multiplayer.is_server():
		invite_answered.emit(multiplayer.get_remote_sender_id(), number, accepted)


## A player leaves their party.
@rpc("any_peer", "call_remote", "reliable")
func leave_party() -> void:
	if multiplayer.is_server():
		party_left.emit(multiplayer.get_remote_sender_id())


@rpc("authority", "call_remote", "reliable")
func show_invitation(invitation: Dictionary) -> void:
	invited.emit(invitation)


@rpc("authority", "call_remote", "reliable")
func show_party(members: Array) -> void:
	party_shown.emit(members)


## A player says [param text]: to those near enough to hear, or to their party wherever they are.
@rpc("any_peer", "call_remote", "reliable")
func say(text: String, party: bool) -> void:
	# Far past any line, from a machine not playing fair: not worth tidying.
	if multiplayer.is_server() and text.length() <= ChatRules.LINE_LENGTH * 4:
		said.emit(multiplayer.get_remote_sender_id(), text, party)


## A player mutes, unmutes, blocks or reports another: the one shown as [param thing_id], or
## whoever said line [param line_id] to them.
@rpc("any_peer", "call_remote", "reliable")
func act(action: String, thing_id: int, line_id: int) -> void:
	if multiplayer.is_server() and ACTIONS.has(action):
		acted.emit(multiplayer.get_remote_sender_id(), action, thing_id, line_id)


@rpc("authority", "call_remote", "reliable")
func hear(line: Dictionary) -> void:
	heard.emit(line)


@rpc("authority", "call_remote", "reliable")
func give_words(strong: Array, whole: Array) -> void:
	words_given.emit(strong, whole)
