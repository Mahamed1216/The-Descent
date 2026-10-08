class_name TelemetryQueue
extends RefCounted
## The play statistics waiting to be sent, and the rules for keeping them (decision 0063).
##
## Nothing is kept unless the player said yes: [member consented] is checked as each event is
## added, so an event from before they answered, or after they said no, is never even held. The
## same error said many times is one event with a count, and only so many errors are kept, so a
## broken frame cannot fill the queue.

## The most events held at once; the oldest make room.
const HELD_MOST: int = 200
## The most different errors kept from one session.
const ERRORS_MOST: int = 20
## The most events one batch carries, as the service takes them.
const BATCH_MOST: int = 50

## Whether the player said yes. Nothing is kept while this is false.
var consented: bool = false

var _events: Array[Dictionary] = []
## The error events still held, by what was said and where, to count repeats.
var _errors: Dictionary = {}
## Every error seen this session, by the same key. Each is one event, once: a repeat after its event
## was sent is not sent again.
var _seen: Dictionary = {}


## Keeps an event of [param kind] with [param data], stamped [param at] (now, unless a test says),
## if the player said yes. Whether it was kept.
func add(kind: String, data: Dictionary, at: String = "") -> bool:
	if not consented:
		return false
	(
		_events
		. append(
			{
				"kind": kind,
				"at": at if not at.is_empty() else Time.get_datetime_string_from_system(true) + "Z",
				"data": data.duplicate(true),
			}
		)
	)
	while _events.size() > HELD_MOST:
		var dropped: Dictionary = _events.pop_front()
		_forget_error(dropped)
	return true


## Keeps an error the game logged, [param message] at [param where], as one event however often it
## is said, if the player said yes and there is room for another.
func add_error(message: String, where: String) -> bool:
	if not consented:
		return false
	var said: String = TelemetryScrub.printable(TelemetryScrub.scrub(message), 300)
	var place: String = TelemetryScrub.printable(TelemetryScrub.scrub(where), 120)
	var key: String = "%s|%s" % [said, place]
	if _errors.has(key):
		var event: Dictionary = _errors[key]
		event["data"]["count"] = mini(int(event["data"]["count"]) + 1, 1000)
		return true
	if _seen.has(key) or _seen.size() >= ERRORS_MOST:
		return false
	if not add("error", {"message": said, "where": place, "count": 1}):
		return false
	_errors[key] = _events.back()
	_seen[key] = true
	return true


## How many events are held.
func size() -> int:
	return _events.size()


## The next batch to send, at most [constant BATCH_MOST], oldest first. Still held until
## [method sent] says they arrived.
func next_batch() -> Array[Dictionary]:
	return _events.slice(0, BATCH_MOST)


## The first [param count] events arrived: they are let go.
func sent(count: int) -> void:
	for _index in mini(count, _events.size()):
		_forget_error(_events.pop_front())


## Lets everything go, as when the player says no.
func clear() -> void:
	_events.clear()
	_errors.clear()
	_seen.clear()


func _forget_error(event: Dictionary) -> void:
	if str(event.get("kind", "")) != "error":
		return
	for key: String in _errors.keys():
		if is_same(_errors[key], event):
			_errors.erase(key)
			return
