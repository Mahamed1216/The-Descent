class_name InstanceLink
extends Node
## A player's machine joining an instance (decision 0053).
##
## Connects over ENet and shows the instance server its ticket before anything else: until the
## server has checked it, the connection carries nothing, Netfox's traffic included. Leaving puts
## the game back offline, which stops Netfox's clock.

## Let in, as [param peer_id].
signal joined(peer_id: int)
## Not let in, or never reached.
signal refused(reason: String)
## Let in once, and the connection since lost.
signal lost

var _ticket: String = ""
var _joined: bool = false


## "host:port" as a host and a port, or a port of zero when it is not one.
static func parse_address(text: String) -> Dictionary:
	var colon: int = text.rfind(":")
	if colon <= 0:
		return {"host": "", "port": 0}
	var port: int = text.substr(colon + 1).to_int()
	return {"host": text.substr(0, colon), "port": port if port > 0 and port < 65536 else 0}


## Joins the instance at [param host] and [param port] with [param ticket]. An error when the
## attempt cannot even begin; otherwise [signal joined] or [signal refused] follows.
func join(host: String, port: int, ticket: String) -> int:
	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var error: int = peer.create_client(host, port)
	if error != OK:
		return error
	_ticket = ticket
	var api: SceneMultiplayer = multiplayer as SceneMultiplayer
	api.auth_callback = _on_auth
	_connect(api.peer_authenticating, _on_authenticating)
	_connect(api.peer_authentication_failed, _on_authentication_failed)
	_connect(api.connected_to_server, _on_connected)
	_connect(api.connection_failed, _on_connection_failed)
	_connect(api.server_disconnected, _on_server_disconnected)
	multiplayer.multiplayer_peer = peer
	return OK


## Keeps ENet from dropping what goes unreliably between this machine and [param peer] when the
## line is busy, as it is while a floor is first shown. Left to itself, ENet drops more of it the
## busier the line. What goes that way is small, and worse lost than late: voices (decision 0058),
## and Netfox's inputs and states.
static func keep_unreliable(multiplayer_peer: MultiplayerPeer, peer: int) -> void:
	var enet: ENetMultiplayerPeer = multiplayer_peer as ENetMultiplayerPeer
	if enet == null:
		return
	var line: ENetPacketPeer = enet.get_peer(peer)
	if line != null:
		line.throttle_configure(5000, ENetPacketPeer.PACKET_THROTTLE_SCALE, 0)


## Leaves the instance, if in one, and goes back offline.
func leave() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_joined = false


func _exit_tree() -> void:
	leave()


func _on_authenticating(peer: int) -> void:
	if peer == MultiplayerPeer.TARGET_PEER_SERVER:
		keep_unreliable(multiplayer.multiplayer_peer, peer)
		(multiplayer as SceneMultiplayer).send_auth(peer, _ticket.to_utf8_buffer())


## The server's answer to the ticket.
func _on_auth(peer: int, data: PackedByteArray) -> void:
	if peer == MultiplayerPeer.TARGET_PEER_SERVER and data.get_string_from_utf8() == "ok":
		(multiplayer as SceneMultiplayer).complete_auth(peer)


func _on_authentication_failed(_peer: int) -> void:
	refused.emit("refused")


func _on_connected() -> void:
	_joined = true
	joined.emit(multiplayer.get_unique_id())


func _on_connection_failed() -> void:
	refused.emit("unreachable")


func _on_server_disconnected() -> void:
	if _joined:
		_joined = false
		lost.emit()
	else:
		refused.emit("refused")


static func _connect(source: Signal, handler: Callable) -> void:
	if not source.is_connected(handler):
		source.connect(handler)
