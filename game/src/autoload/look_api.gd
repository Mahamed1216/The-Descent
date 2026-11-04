class_name LookApi
extends RefCounted
## What the camp asks of the authoritative server about looks: the ones the account keeps by name,
## kept and forgotten there and mirrored into the profile. Split out of [Online] as [CampApi] is;
## every call is a static one over [GameApi], and nothing here keeps state. Decision 0072.


## Reads the account's saved looks into [param profile]. Whether the server answered.
static func pull(profile: PlayerProfile) -> bool:
	if not Online.is_online():
		return false
	var answer: GameApi.Response = await GameApi.get_json("/v1/looks")
	if not answer.is_ok():
		return false
	profile.looks = LookBook.from_array(answer.body.get("looks", []))
	return true


## Keeps [param look] as [param name] on the server, and in [param profile] once it is kept.
## Empty when kept; otherwise why not: bad_name, bad_look, too_many_looks, unreachable or offline.
static func save(name: String, look: CharacterLook, profile: PlayerProfile) -> String:
	if not Online.is_online():
		return "offline"
	var answer: GameApi.Response = await GameApi.put(
		"/v1/looks/%s" % name.uri_encode(), {"look": look.to_dictionary()}
	)
	if answer.status == 0:
		return "unreachable"
	if not answer.is_ok():
		return str(answer.body.get("error", "unavailable"))
	var kept: Variant = answer.body.get("look", {})
	var named: String = str((kept as Dictionary).get("name", name)) if kept is Dictionary else name
	profile.looks.save(named, look)
	return ""


## Forgets the look kept as [param name], on the server and in [param profile]. Empty when it is
## gone, as it is when the server had already forgotten it; otherwise unreachable or offline.
static func forget(name: String, profile: PlayerProfile) -> String:
	if not Online.is_online():
		return "offline"
	var answer: GameApi.Response = await GameApi.request(
		HTTPClient.METHOD_DELETE, "/v1/looks/%s" % name.uri_encode()
	)
	if answer.status == 0:
		return "unreachable"
	if not answer.is_ok() and answer.error_code() != "no_such_look":
		return str(answer.body.get("error", "unavailable"))
	profile.looks.forget(name)
	return ""
