class_name InstanceReporter
extends Node
## What an instance server tells the service about its players (decision 0054): who came in, who
## dropped, who came back, who is gone, and when the instance is over. The service keeps each
## player's seat by it, so a player who drops is sent back to the delver still standing for them.
##
## Under the instance's own credential, a bearer token the service started it with, from
## [constant TOKEN_VARIABLE]; the service's address comes from [constant URL_VARIABLE]. With
## either missing, as for an instance started by hand, nothing is sent.

const URL_VARIABLE: String = "DESCENT_API_URL"
const TOKEN_VARIABLE: String = "DESCENT_INSTANCE_TOKEN"
## How often what has happened is sent, in seconds.
const EVERY: float = 1.0
## The most kept unsent, should the service be unreachable a while.
const MOST_KEPT: int = 512

var _url: String = ""
var _token: String = ""
var _instance_id: String = ""
var _queue: Array[Dictionary] = []
var _since: float = 0.0
var _sending: bool = false
var _http: HTTPRequest = null


## Reports for the instance [param instance_id], if the service and the credential are known.
func setup(instance_id: String) -> void:
	_instance_id = instance_id
	_url = OS.get_environment(URL_VARIABLE).strip_edges().trim_suffix("/")
	_token = OS.get_environment(TOKEN_VARIABLE).strip_edges()
	_http = HTTPRequest.new()
	_http.timeout = 10.0
	add_child(_http)


## Whether anything is sent at all.
func is_enabled() -> bool:
	return not _url.is_empty() and not _token.is_empty() and not _instance_id.is_empty()


## Notes that [param kind] happened, to [param account_id] if it happened to somebody.
func report(kind: String, account_id: String = "") -> void:
	if not is_enabled():
		return
	var event: Dictionary = {"kind": kind}
	if not account_id.is_empty():
		event["account_id"] = account_id
	_queue.append(event)
	while _queue.size() > MOST_KEPT:
		_queue.pop_front()


## Sends what is waiting now, and waits for the answer.
func flush() -> void:
	while _sending:
		await get_tree().process_frame
	await _send()


func _process(delta: float) -> void:
	_since += delta
	if _since >= EVERY and not _sending and not _queue.is_empty():
		_since = 0.0
		_send()


func _send() -> void:
	if not is_enabled() or _queue.is_empty():
		return
	_sending = true
	var batch: Array[Dictionary] = _queue.slice(0, 64)
	_queue = _queue.slice(batch.size())
	var url: String = "%s/v1/instances/%s/events" % [_url, _instance_id]
	var headers: PackedStringArray = [
		"Content-Type: application/json", "Authorization: Bearer %s" % _token
	]
	var error: int = _http.request(
		url, headers, HTTPClient.METHOD_POST, JSON.stringify({"events": batch})
	)
	var ok: bool = false
	if error == OK:
		var answer: Array = await _http.request_completed
		ok = int(answer[0]) == HTTPRequest.RESULT_SUCCESS and int(answer[1]) == 204
	if not ok:
		# Kept, to be sent again: the service follows players by these.
		batch.append_array(_queue)
		_queue = batch
		Log.warn("Instance", "the service did not take what happened; it will be told again")
	_sending = false
